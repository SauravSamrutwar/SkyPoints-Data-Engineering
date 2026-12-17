
import os
import re
import json
import hashlib
from pathlib import Path
from datetime import datetime

import pandas as pd
import snowflake.connector
from dotenv import load_dotenv


# ==========================================
# 1. CONFIGURATION
# ==========================================

load_dotenv()

BASE_DIR = Path(__file__).resolve().parent.parent
DATA_DIR = BASE_DIR / "data"

# Matches both sample names (USA.csv) and dated names (USA_20261217_103000.csv).
SOURCE_PATTERNS = {
    "USA": ["USA*.csv"],
    "IND": ["IND*.csv"],
    "AUS": ["AUS*.xlsx"]
}

HD_PATTERNS = ["member_profile*.txt", "SKYPOINTS_MEMBERS_*.dat"]


def find_files(patterns):

    files = sorted(
        path for pattern in patterns for path in DATA_DIR.glob(pattern)
    )

    if not files:
        raise FileNotFoundError(f"No file matching {patterns} in {DATA_DIR}")

    return files


TABLE_NAME = "SKYPOINTS_DB.RAW.MEMBER_PROFILE_RAW"

BATCH_SIZE = 500


# ==========================================
# 2. SNOWFLAKE CONNECTION
# ==========================================

def get_connection():

    required_vars = [
        "SNOWFLAKE_ACCOUNT",
        "SNOWFLAKE_USER",
        "SNOWFLAKE_PASSWORD"
    ]

    for variable in required_vars:
        if not os.getenv(variable):
            raise ValueError(
                f"Missing environment variable: {variable}"
            )

    return snowflake.connector.connect(
        account=os.getenv("SNOWFLAKE_ACCOUNT"),
        user=os.getenv("SNOWFLAKE_USER"),
        password=os.getenv("SNOWFLAKE_PASSWORD"),
        role=os.getenv("SNOWFLAKE_ROLE", "ACCOUNTADMIN"),
        warehouse=os.getenv("SNOWFLAKE_WAREHOUSE", "SKYPOINTS_WH"),
        database=os.getenv("SNOWFLAKE_DATABASE", "SKYPOINTS_DB"),
        schema=os.getenv("SNOWFLAKE_SCHEMA", "RAW")
    )


# ==========================================
# 3. SOURCE FILE TIMESTAMP
# ==========================================

def get_source_timestamp(file_path):

    # Preferred: timestamp embedded in filename.
    # Example: MEMBER_PROFILE_20261217_103000.csv

    pattern = r"(\d{8})_(\d{6})"

    match = re.search(pattern, file_path.stem)

    if match:
        timestamp_text = match.group(1) + match.group(2)

        return datetime.strptime(
            timestamp_text,
            "%Y%m%d%H%M%S"
        )

    # Sample files do not contain source timestamps.
    # Use the explicitly configured sample snapshot timestamp.

    configured_timestamp = os.getenv("MEMBER_SOURCE_FILE_TS")

    if not configured_timestamp:
        raise ValueError(
            "Source timestamp missing. "
            "Add MEMBER_SOURCE_FILE_TS to .env "
            "or use a timestamped source filename."
        )

    return datetime.strptime(
        configured_timestamp,
        "%Y-%m-%d %H:%M:%S"
    )


# ==========================================
# 4. READ SOURCE FILE
# ==========================================

def read_source_file(country, file_path):

    if not file_path.exists():
        raise FileNotFoundError(
            f"Source file not found: {file_path}"
        )

    if file_path.suffix.lower() == ".csv":

        df = pd.read_csv(
            file_path,
            dtype=str,
            keep_default_na=False
        )

    elif file_path.suffix.lower() == ".xlsx":

        df = pd.read_excel(
            file_path,
            dtype=str,
            keep_default_na=False
        )

    else:
        raise ValueError(
            f"Unsupported file format: {file_path.suffix}"
        )

    return df


def read_hd_source_file(file_path):

    if not file_path.exists():
        raise FileNotFoundError(
            f"H/D source file not found: {file_path}"
        )

    lines = file_path.read_text(
        encoding="utf-8-sig"
    ).splitlines()

    headers = None
    records = []

    for line_number, line in enumerate(lines, start=1):

        if not line.strip():
            continue

        parts = line.strip().split("|")

        # Remove only the leading/trailing pipe delimiters.
        if parts[0] == "":
            parts = parts[1:]

        if parts[-1] == "":
            parts = parts[:-1]

        record_type = parts[0].strip()

        if record_type == "H":

            headers = [
                value.strip()
                for value in parts[1:]
            ]

        elif record_type == "D":

            if headers is None:
                raise ValueError(
                    "Detail record found before header."
                )

            values = [
                value.strip()
                for value in parts[1:]
            ]

            if len(values) != len(headers):
                raise ValueError(
                    f"Column count mismatch at line {line_number}"
                )

            row = dict(zip(headers, values))

            country = row.get("Country", "").strip().upper()

            if not country:
                raise ValueError(
                    f"Country missing at line {line_number}"
                )

            records.append({
                "country": country,
                "source_row_id": None,
                "raw_line": line,
                "raw_record": row,
                "row_number": line_number
            })

    if not records:
        raise ValueError(
            "No detail records found in H/D file."
        )

    return records


# ==========================================
# 5. COLUMN MAPPING
# ==========================================

def normalize_column(column):

    return re.sub(
        r"[^a-z0-9]",
        "",
        str(column).strip().lower()
    )


COLUMN_ALIASES = {

    "SOURCE_ROW_ID": [
        "id",
        "uniqueid"
    ],

    "member_name": [
        "name",
        "membername"
    ],

    "dob": [
        "dob",
        "dateofbirth"
    ],

    "tier_code": [
        "tiercode",
        "tiertype"
    ],

    "enrollment_date": [
        "enrollmentdate",
        "dateofenrollment"
    ],

    "flight_date": [
        "flightdate",
        "dateofflight"
    ],

    "individual_or_corporate": [
        "individualorcorporate"
    ]
}


def get_SOURCE_ROW_ID(row):

    normalized = {
        normalize_column(key): value
        for key, value in row.items()
    }

    for alias in COLUMN_ALIASES["SOURCE_ROW_ID"]:

        if alias in normalized:
            value = normalized[alias]

            if value is None or str(value).strip() == "":
                return None

            return str(value).strip()

    return None


# ==========================================
# 6. GENERATE BATCH ID
# ==========================================

def generate_batch_id(file_path, source_timestamp):

    file_hash = hashlib.sha256(
        file_path.read_bytes()
    ).hexdigest()

    batch_input = (
        f"{file_path.name}|"
        f"{source_timestamp.isoformat()}|"
        f"{file_hash}"
    )

    return hashlib.sha256(
        batch_input.encode("utf-8")
    ).hexdigest()[:32]


# ==========================================
# 7. CHECK EXISTING BATCH
# ==========================================

def batch_already_loaded(
    connection,
    source_file,
    batch_id
):

    sql = f"""
        SELECT COUNT(*)
        FROM {TABLE_NAME}
        WHERE SOURCE_FILE = %s
          AND BATCH_ID = %s
    """

    cursor = connection.cursor()

    try:
        cursor.execute(
            sql,
            (source_file, batch_id)
        )

        return cursor.fetchone()[0] > 0

    finally:
        cursor.close()


# ==========================================
# 8. LOAD RAW RECORDS
# ==========================================


def load_raw_records(
    connection,
    country,
    file_path,
    df
):

    source_file = file_path.name

    source_timestamp = get_source_timestamp(file_path)

    batch_id = generate_batch_id(
        file_path,
        source_timestamp
    )

    if batch_already_loaded(
        connection,
        source_file,
        batch_id
    ):

        print(
            f"SKIPPED: {source_file} already loaded."
        )

        return 0

    records = []

    for row_number, row in enumerate(
        df.to_dict(orient="records"),
        start=1
    ):

        SOURCE_ROW_ID = get_SOURCE_ROW_ID(row)

        raw_json = json.dumps(
            row,
            ensure_ascii=False,
            default=str
        )

        records.append((
            country,
            SOURCE_ROW_ID,
            raw_json,
            raw_json,
            source_file,
            source_timestamp,
            row_number,
            batch_id
        ))

    insert_sql = """
        INSERT INTO SKYPOINTS_DB.RAW.MEMBER_PROFILE_RAW (
            SOURCE_COUNTRY,
            SOURCE_ROW_ID,
            RAW_LINE,
            RAW_RECORD,
            SOURCE_FILE,
            SOURCE_FILE_TS,
            SOURCE_ROW_NUMBER,
            BATCH_ID
        )
        SELECT
            %s,
            %s,
            %s,
            PARSE_JSON(%s),
            %s,
            %s,
            %s,
            %s
    """

    cursor = connection.cursor()

    loaded_count = 0

    try:

        for record in records:

            cursor.execute(
                insert_sql,
                record
            )

            loaded_count += 1

        connection.commit()

        print(
            f"LOADED: {source_file} | "
            f"Country: {country} | "
            f"Records: {loaded_count} | "
            f"Batch: {batch_id}"
        )

        return loaded_count

    except Exception:

        connection.rollback()
        raise

    finally:

        cursor.close()

def load_hd_raw_records(connection, file_path):

    source_file = file_path.name
    source_timestamp = get_source_timestamp(file_path)

    batch_id = generate_batch_id(
        file_path,
        source_timestamp
    )

    if batch_already_loaded(
        connection,
        source_file,
        batch_id
    ):
        print(f"SKIPPED: {source_file} already loaded.")
        return 0

    records = read_hd_source_file(file_path)

    insert_sql = """
        INSERT INTO SKYPOINTS_DB.RAW.MEMBER_PROFILE_RAW (
            SOURCE_COUNTRY,
            SOURCE_ROW_ID,
            RAW_LINE,
            RAW_RECORD,
            SOURCE_FILE,
            SOURCE_FILE_TS,
            SOURCE_ROW_NUMBER,
            BATCH_ID
        )
        SELECT %s, %s, %s, PARSE_JSON(%s), %s, %s, %s, %s
    """

    cursor = connection.cursor()
    loaded_count = 0

    try:
        for record in records:

            raw_json = json.dumps(
                record["raw_record"],
                ensure_ascii=False
            )

            cursor.execute(
                insert_sql,
                (
                    record["country"],
                    None,
                    record["raw_line"],
                    raw_json,
                    source_file,
                    source_timestamp,
                    record["row_number"],
                    batch_id
                )
            )

            loaded_count += 1

        connection.commit()

        print(
            f"LOADED: {source_file} | "
            f"Records: {loaded_count} | "
            f"Batch: {batch_id}"
        )

        return loaded_count

    except Exception:
        connection.rollback()
        raise

    finally:
        cursor.close()


# ==========================================
# 9. MAIN EXECUTION
# ==========================================

def main():

    connection = None

    total_loaded = 0

    try:

        print("Starting member ingestion...")

        connection = get_connection()

        for country, patterns in SOURCE_PATTERNS.items():

            for file_path in find_files(patterns):

                print(f"\nProcessing {file_path.name}...")

                df = read_source_file(country, file_path)

                print(f"Source records found: {len(df)}")

                total_loaded += load_raw_records(
                    connection,
                    country,
                    file_path,
                    df
                )

        # The H/D feed is loaded once, outside the country loop.
        for hd_file in find_files(HD_PATTERNS):

            print(f"\nProcessing {hd_file.name}...")

            total_loaded += load_hd_raw_records(connection, hd_file)

        print("\n================================")
        print("MEMBER INGESTION COMPLETED")
        print(f"Total records loaded: {total_loaded}")
        print("================================")

    except Exception as error:

        print(f"INGESTION FAILED: {error}")
        raise

    finally:

        if connection:
            connection.close()


if __name__ == "__main__":
    main()

