USE ROLE ACCOUNTADMIN;
USE WAREHOUSE SKYPOINTS_WH;
USE DATABASE SKYPOINTS_DB;

-- =========================================
-- RAW MEMBER LANDING TABLE
-- =========================================

CREATE TABLE IF NOT EXISTS RAW.MEMBER_PROFILE_RAW (
    RAW_ID              NUMBER AUTOINCREMENT,
    SOURCE_COUNTRY      VARCHAR(10),
    SOURCE_ROW_ID    VARCHAR(18),
    RAW_LINE            VARCHAR,
    RAW_RECORD          VARIANT,
    SOURCE_FILE         VARCHAR(500),
    SOURCE_FILE_TS      TIMESTAMP_NTZ,
    SOURCE_ROW_NUMBER   NUMBER,
    BATCH_ID            VARCHAR(100),
    INGESTED_AT         TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP()
);

-- =========================================
-- RAW REDEMPTION LANDING TABLE
-- =========================================

CREATE TABLE IF NOT EXISTS RAW.REDEMPTION_RAW (
    RAW_ID              NUMBER AUTOINCREMENT,
    RAW_PAYLOAD         VARIANT,
    SOURCE_FILE         VARCHAR(500),
    BATCH_ID            VARCHAR(100),
    INGESTED_AT         TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP()
);

-- =========================================
-- STAGING MEMBER PROFILE
-- =========================================

CREATE TABLE IF NOT EXISTS STG.MEMBER_PROFILE (

    GLOBAL_MEMBER_KEY       VARCHAR(100),

    SOURCE_COUNTRY          VARCHAR(10),
    SOURCE_ROW_ID        VARCHAR(18),

    MEMBER_NAME             VARCHAR(255),
    MEMBER_ID               VARCHAR(18),

    ENROLLMENT_DATE         DATE,
    FLIGHT_DATE             DATE,
    TIER_CODE               VARCHAR(5),
    AGENT_NAME              VARCHAR(255),
    STATE                   VARCHAR(5),
    COUNTRY                 VARCHAR(10),
    POST_CODE               NUMBER(10,0),
    DOB                     DATE,
    IS_ACTIVE               CHAR(1),

    INDIVIDUAL_OR_CORPORATE VARCHAR(20),

    AGE                     NUMBER(3,0),
    STALE_MEMBER            BOOLEAN,

    SOURCE_FILE             VARCHAR(500),
    SOURCE_FILE_TS          TIMESTAMP_NTZ,
    SOURCE_ROW_NUMBER       NUMBER,
    BATCH_ID                VARCHAR(100),

    RECORD_HASH             VARCHAR(64),

    DQ_STATUS               VARCHAR(20),
    DQ_ERRORS               ARRAY,

    PROCESSED_AT             TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP()
);

-- =========================================
-- STAGING REDEMPTION TRANSACTIONS
-- =========================================

CREATE TABLE IF NOT EXISTS STG.REDEMPTION_TRANSACTIONS (

    MEMBER_ID           VARCHAR(18),
    TXN_ID              VARCHAR(100),
    TXN_DATE            DATE,
    PARTNER              VARCHAR(255),
    MILES_REDEEMED       NUMBER(18,0),
    STATUS               VARCHAR(30),

    FEED_DATE            DATE,
    SOURCE_FILE          VARCHAR(500),
    BATCH_ID             VARCHAR(100),

    PROCESSED_AT         TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP()
);

-- =========================================
-- MEMBER IDENTITY CROSSWALK
-- =========================================

CREATE TABLE IF NOT EXISTS CURATED.MEMBER_IDENTITY_XREF (

    GLOBAL_MEMBER_KEY   VARCHAR(100),
    SOURCE_COUNTRY      VARCHAR(10),
    SOURCE_MEMBER_ID    VARCHAR(18),

    FIRST_SEEN_AT       TIMESTAMP_NTZ,
    LAST_SEEN_AT        TIMESTAMP_NTZ,

    CREATED_AT          TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP(),
    UPDATED_AT          TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP()
);

-- =========================================
-- CURRENT MEMBER MASTER
-- =========================================

CREATE TABLE IF NOT EXISTS CURATED.MEMBER_CURRENT (

    GLOBAL_MEMBER_KEY       VARCHAR(100),

    MEMBER_ID               VARCHAR(18),
    MEMBER_NAME             VARCHAR(255),

    ENROLLMENT_DATE         DATE,
    FLIGHT_DATE             DATE,
    TIER_CODE               VARCHAR(5),
    AGENT_NAME              VARCHAR(255),
    STATE                   VARCHAR(5),
    COUNTRY                 VARCHAR(10),
    POST_CODE               NUMBER(10,0),
    DOB                     DATE,
    IS_ACTIVE               CHAR(1),

    INDIVIDUAL_OR_CORPORATE VARCHAR(20),

    AGE                     NUMBER(3,0),
    STALE_MEMBER            BOOLEAN,

    SOURCE_COUNTRY          VARCHAR(10),
    SOURCE_MEMBER_ID        VARCHAR(18),

    SOURCE_FILE             VARCHAR(500),
    SOURCE_FILE_TS          TIMESTAMP_NTZ,
    SOURCE_ROW_NUMBER       NUMBER,
    RECORD_HASH             VARCHAR(64),

    UPDATED_AT              TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP()
);

-- =========================================
-- COUNTRY-SPECIFIC TABLES
-- =========================================

CREATE TABLE IF NOT EXISTS CURATED.TABLE_INDIA
LIKE CURATED.MEMBER_CURRENT;

CREATE TABLE IF NOT EXISTS CURATED.TABLE_USA
LIKE CURATED.MEMBER_CURRENT;

CREATE TABLE IF NOT EXISTS CURATED.TABLE_AUSTRALIA
LIKE CURATED.MEMBER_CURRENT;

CREATE TABLE IF NOT EXISTS CURATED.TABLE_PHILIPPINES
LIKE CURATED.MEMBER_CURRENT;

CREATE TABLE IF NOT EXISTS CURATED.TABLE_CANADA
LIKE CURATED.MEMBER_CURRENT;

-- =========================================
-- INGESTION AUDIT
-- =========================================

CREATE TABLE IF NOT EXISTS AUDIT.INGESTION_BATCHES (

    BATCH_ID            VARCHAR(100),
    SOURCE_FILE         VARCHAR(500),
    SOURCE_COUNTRY      VARCHAR(10),
    SOURCE_FILE_TS      TIMESTAMP_NTZ,

    TOTAL_RECORDS       NUMBER,
    SUCCESS_RECORDS    NUMBER,
    FAILED_RECORDS     NUMBER,

    BATCH_STATUS        VARCHAR(30),

    STARTED_AT          TIMESTAMP_NTZ,
    COMPLETED_AT        TIMESTAMP_NTZ,

    CREATED_AT          TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP()
);

-- =========================================
-- DATA QUALITY AUDIT
-- =========================================

CREATE TABLE IF NOT EXISTS AUDIT.DATA_QUALITY_RESULTS (

    VALIDATION_ID       NUMBER AUTOINCREMENT,
    BATCH_ID            VARCHAR(100),
    TABLE_NAME          VARCHAR(255),
    VALIDATION_NAME     VARCHAR(255),

    TOTAL_RECORDS       NUMBER,
    FAILED_RECORDS     NUMBER,

    VALIDATION_STATUS   VARCHAR(20),
    ERROR_DETAILS       VARCHAR,

    VALIDATED_AT        TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP()
);