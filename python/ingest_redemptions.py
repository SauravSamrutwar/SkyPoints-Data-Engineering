
import os
import json
import hashlib
from pathlib import Path

import snowflake.connector
from dotenv import load_dotenv

load_dotenv()

BASE_DIR = Path(__file__).resolve().parent.parent
DATA_DIR = BASE_DIR / "data"
PATTERNS = ["redemption*.json", "SKYPOINTS_REDEMPTIONS_*.json"]


def get_connection():
    return snowflake.connector.connect(
        account=os.getenv("SNOWFLAKE_ACCOUNT"),
        user=os.getenv("SNOWFLAKE_USER"),
        password=os.getenv("SNOWFLAKE_PASSWORD"),
        role=os.getenv("SNOWFLAKE_ROLE"),
        warehouse=os.getenv("SNOWFLAKE_WAREHOUSE"),
        database=os.getenv("SNOWFLAKE_DATABASE"),
        schema="RAW"
    )


def ingest_redemptions(JSON_FILE):
    if not JSON_FILE.exists():
        raise FileNotFoundError(f"File not found: {JSON_FILE}")

    with open(JSON_FILE, "r", encoding="utf-8") as file:
        payload = json.load(file)

    file_content = JSON_FILE.read_bytes()
    batch_id = hashlib.sha256(file_content).hexdigest()

    connection = get_connection()

    try:
        cursor = connection.cursor()

        cursor.execute("""
            SELECT COUNT(*)
            FROM SKYPOINTS_DB.RAW.REDEMPTION_RAW
            WHERE SOURCE_FILE = %s
              AND BATCH_ID = %s
        """, (JSON_FILE.name, batch_id))

        existing_count = cursor.fetchone()[0]

        if existing_count > 0:
            print("This redemption batch is already loaded.")
            return

        cursor.execute("""
            INSERT INTO SKYPOINTS_DB.RAW.REDEMPTION_RAW
                (RAW_PAYLOAD, SOURCE_FILE, BATCH_ID)
            SELECT PARSE_JSON(%s), %s, %s
        """, (
            json.dumps(payload),
            JSON_FILE.name,
            batch_id
        ))

        connection.commit()
        print("Redemption JSON successfully loaded into RAW.")
        print(f"Batch ID: {batch_id}")

    except Exception:
        connection.rollback()
        raise

    finally:
        connection.close()


if __name__ == "__main__":
    files = sorted(path for pattern in PATTERNS for path in DATA_DIR.glob(pattern))
    if not files:
        raise FileNotFoundError(f"No redemption file in {DATA_DIR}")
    for json_file in files:
        ingest_redemptions(json_file)
