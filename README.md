# SkyPoints – Data Engineering Assessment

## 1. Project Overview

This project implements a data ingestion and transformation pipeline using Snowflake and Python for SkyPoints member profiles and redemption transactions.

The solution processes:
- Country-specific member profile files (USA CSV, India CSV and Australia Excel).
- H/D pipe-delimited member profile feed.
- JSON redemption transaction feed.

The pipeline follows a layered architecture:

**RAW → STG → CURATED**

It includes data standardization, validation, derived attributes, identity handling and redemption transaction transformation.

## 2. Technology Stack

- Snowflake SQL
- Python
- Pandas
- Snowflake Connector for Python
- CSV, XLSX, TXT and JSON file formats

## 3. Project Structure

```text
SkyPoints-Data-Engineering/
│
├── sql/
│   ├── 00_environment_setup.sql
│   ├── 01_create_tables.sql
│   ├── 02_load_staging.sql
│   ├── 03_transform_members.sql
│   ├── 04_redemption_transform.sql
│   └── 05_data_validations.sql
│
├── python/
│   ├── ingest_members.py
│   └── ingest_redemptions.py
│
├── tests/
│   └── test_data_quality.sql
│
├── requirements.txt
├── .gitignore
└── README.md
```

**Note:** `data/` holds the two samples from the assessment PDF. Place `USA.csv`, `IND.csv` and `AUS.xlsx` there too; they are not committed.

---

## 4. Data Architecture

### RAW Layer

Stores source data with minimal transformation.

Tables:
- `RAW.MEMBER_PROFILE_RAW`
- `RAW.REDEMPTION_RAW`

Important metadata includes source filename, source timestamp, source row number, batch ID and ingestion timestamp.

### STG Layer

Standardizes source records into a common structure.

Tables:
- `STG.MEMBER_PROFILE`
- `STG.REDEMPTION_TRANSACTIONS`

Transformations include:
- Source-specific column mapping.
- Date parsing and standardization.
- Age calculation.
- Stale-member calculation.
- Mandatory field validation.
- Duplicate and invalid-record checks.

### CURATED Layer

Contains transformed member and redemption data.

Member tables:
- `CURATED.MEMBER_CURRENT`
- `CURATED.MEMBER_IDENTITY_XREF`
- `CURATED.TABLE_INDIA`
- `CURATED.TABLE_USA`
- `CURATED.TABLE_AUSTRALIA`
- `CURATED.TABLE_PHILIPPINES`
- `CURATED.TABLE_CANADA`

Query the `CURATED.V_TABLE_*` views for up-to-date Age and Stale Member values.

## 5. Identity Management – Assumptions

The source files contain different types of identifiers.

### Country-specific files

The IDs in USA, India and Australia files are treated as source-level serial identifiers.

They are not assumed to be globally unique because the same serial numbers can occur in different countries.

Therefore:
- Country-file IDs are stored in `SOURCE_ROW_ID`.
- They are not treated as the actual global `MEMBER_ID`.
- No identity mapping is inferred using names or serial numbers.

### H/D member feed

The H/D feed contains `Member_Id`, which is treated as the canonical member identifier based on the clarification received from Incubyte.

The canonical identity key is therefore based on the H/D `Member_Id`.

`GLOBAL_MEMBER_KEY` is derived from this identifier.

Country-file records without a reliable cross-reference are retained as source-level records rather than being assigned an invented global identity.

## 6. Latest Record and Country Movement – Design Assumptions

The source does not provide a row-level update timestamp.

The following approach is adopted:

1. Use `SOURCE_FILE_TS` as the source-record ordering timestamp.
2. For multiple records of the same member in one file, use the higher source row number as the later record.
3. When comparing records across files, use the source file timestamp.
4. If two records have the same timestamp, use source row number as a deterministic tie-breaker where applicable.
5. A late-arriving file with an older source timestamp should not overwrite a newer member record.

The curated `MEMBER_CURRENT` table uses MERGE logic to maintain the latest valid record for members with canonical `MEMBER_ID`.

Country-specific tables are maintained based on the member's current source country. Older country records for canonical members are removed from the current-country tables when a newer country record is processed.

**Limitation:** The supplied country files do not contain a reliable cross-reference to the H/D `Member_Id`. Therefore, identity-based country movement cannot safely be inferred for those records without an approved mapping. The country movement logic is implemented for records with canonical member identifiers, but the supplied sample data does not provide an end-to-end country-movement scenario to demonstrate it.

---

## 7. Age and Stale Member Calculation

### Age

Age is calculated from DOB using the current date.

If DOB is NULL, Age is also NULL.

DOB is optional, so missing DOB does not automatically make a member record invalid.

### Stale Member

A member is considered stale when:

`DATEDIFF(DAY, FLIGHT_DATE, CURRENT_DATE()) > 90`

If Flight Date is NULL, Stale Member is NULL.

The assessment uses the current date as the reference date. In production, this calculation should be refreshed periodically so that members who do not appear in later source files can still become stale.

## 8. Redemption Transformation

The JSON redemption feed is ingested into the RAW layer and flattened into individual transaction records in the staging layer.

The transformation extracts:
- Member ID
- Transaction ID
- Transaction date
- Partner
- Miles redeemed
- Transaction status
- Feed date

The member profile is joined using the canonical `MEMBER_ID`.

The supplied sample contains two transactions for member `223457`.

## 9. Data Quality and Validation

The solution includes validation checks for:

- Missing member names.
- Missing or invalid enrollment dates.
- Invalid DOB and flight dates.
- Duplicate source identifiers.
- Duplicate redemption transaction IDs.
- Missing redemption fields.
- Negative redemption miles.
- Age calculation and NULL DOB handling.
- Stale-member calculation.
- Redemption-to-member profile matching.

Invalid records are identified using `DQ_STATUS` and `DQ_ERRORS`.

## 10. Incremental Ingestion and Idempotency

Python ingestion scripts generate batch identifiers using source metadata and file content.

Previously loaded batches are skipped to avoid unnecessary duplicate ingestion.

Staging and transformation steps also use source metadata and business keys to identify previously processed records.

The member transformation uses MERGE logic for canonical member records and source metadata for country-file records.

---


## 11. Scalability Considerations

For high-volume data processing:

- Use Snowflake warehouses sized according to workload.
- Use batch-based ingestion.
- Prefer incremental processing over full reloads.
- Use appropriate clustering or data organization strategies based on query patterns.
- Monitor warehouse consumption and query performance.
- Use efficient deduplication and MERGE operations.
- Separate invalid records for investigation and reprocessing.

## 12. Execution Order

1. Execute `00_environment_setup.sql`.
2. Execute `01_create_tables.sql`.
3. Run `pip install -r requirements.txt`, then copy `.env.example` to `.env` and fill it in.
4. Place the input files in the local `data/` directory.
5. Run `python/ingest_members.py`.
6. Run `python/ingest_redemptions.py`.
7. Execute `02_load_staging.sql`.
8. Execute `03_transform_members.sql`.
9. Execute `04_redemption_transform.sql`.
10. Execute `05_data_validations.sql`.
11. Execute `tests/test_data_quality.sql` and review the test results.

Do not commit `.env`, credentials or restricted source data to GitHub.

---


## 13. Assumptions and Limitations

- H/D `Member_Id` is the canonical member identifier, based on clarification received from Incubyte.
- Country-file serial IDs are not globally unique.
- DOB is optional.
- `SOURCE_FILE_TS` is used for source-record ordering.
- Sample files without embedded timestamps use a configured sample timestamp.
- Stale-member reference date is the current date.
- Country movement requires a reliable canonical member identifier.
- No identity is inferred solely from matching member names or country-local serial IDs.
- Historical country records can be retained separately from current member records.
- The supplied sample data does not demonstrate an actual country movement or newer-versus-older file scenario end to end.

---

## 14. Automated Testing and Future Improvements

The automated SQL test suite in `tests/test_data_quality.sql` includes 10 checks covering:

- Duplicate canonical member IDs.
- Missing member names.
- Age calculation and NULL DOB handling.
- Country-specific table correctness.
- Duplicate redemption transaction IDs.
- Missing redemption transaction IDs.
- Negative redemption miles.

The suite also checks the expected sample counts: India 4, USA 4, Australia 3, Philippines 1, Canada 1, and 2 redemptions totalling 17,000 miles.

Potential future improvements:

- Add dedicated test scenarios for country movement.
- Add test cases for late-arriving and out-of-order source files.
- Improve ingestion monitoring and failure recovery.
- Add CI/CD for SQL and Python changes.