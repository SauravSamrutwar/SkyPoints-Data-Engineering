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
├── data/
│   ├── USA.csv
│   ├── IND.csv
│   ├── AUS.xlsx
│   ├── member_profile_sample.txt
│   └── redemption_feed.json
│
├── requirements.txt
├── .gitignore
└── README.md
```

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

1. Use the timestamp embedded in the source filename as the source-record ordering timestamp.
2. For multiple records of the same member in one file, use the higher source row number as the later record.
3. When comparing records across files, use the source file timestamp.
4. If two records have the same timestamp, use source row number as a deterministic tie-breaker where applicable.
5. A late-arriving file with an older source timestamp should not overwrite a newer member record.

The current-country table should contain only the latest valid record for a member.

When a member changes country, the latest country becomes the member's current country. The member should appear in only that country's current table. Historical records may be retained separately.

**Limitation:** The supplied country files do not contain a reliable cross-reference to the H/D `Member_Id`. Therefore, identity-based country movement cannot safely be inferred for those records without an approved mapping.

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

Python ingestion scripts generate a batch ID using the source filename, source timestamp and file content hash.

Previously loaded batches are skipped to avoid unnecessary duplicate ingestion.

Staging and transformation steps also use source metadata to identify previously processed records.

For production use, incremental processing should be combined with appropriate source identity keys and latest-record merge logic.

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
3. Configure Python environment and Snowflake credentials in `.env`.
4. Run `python/ingest_members.py`.
5. Run `python/ingest_redemptions.py`.
6. Execute `02_load_staging.sql`.
7. Execute `03_transform_members.sql`.
8. Execute `04_redemption_transform.sql`.
9. Execute `05_data_validations.sql`.
10. Review validation results and curated tables.

Do not commit `.env` or credentials to GitHub.

## 13. Assumptions and Limitations

- H/D `Member_Id` is the canonical member identifier.
- Country-file serial IDs are not globally unique.
- DOB is optional.
- Filename timestamps are used for source ordering.
- The sample files without embedded timestamps use a configured sample timestamp.
- Stale-member reference date is the current date.
- Country movement requires a reliable canonical member identifier.
- No identity is inferred solely from matching member names or country-local serial IDs.
- Historical country records can be retained separately from current member records.

## 14. Future Improvements

- Implement and test latest-record-wins processing using Snowflake MERGE.
- Implement automated country movement handling for members with canonical IDs.
- Add automated test cases for duplicate, late-arriving and out-of-order records.
- Add scheduled stale-member refresh.
- Improve ingestion monitoring and failure recovery.
- Add CI/CD for SQL and Python changes.
