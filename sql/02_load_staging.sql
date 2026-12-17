-- ============================================================
-- SECTION 01: VERIFY RAW MEMBER DATA
-- ============================================================

SELECT
    SOURCE_COUNTRY,
    COUNT(*) AS TOTAL_RECORDS
FROM SKYPOINTS_DB.RAW.MEMBER_PROFILE_RAW
GROUP BY SOURCE_COUNTRY
ORDER BY SOURCE_COUNTRY;


-- ============================================================
-- SECTION 02: COUNTRY-WISE SOURCE MAPPING
-- ============================================================

-- AUS:
-- Unique ID       -> SOURCE_ROW_ID
-- Member Name     -> MEMBER_NAME
-- Tier Type       -> TIER_CODE
-- Date of Birth   -> DOB
-- Date of Enrollment -> ENROLLMENT_DATE
-- Date of Flight  -> FLIGHT_DATE

-- IND:
-- ID              -> SOURCE_ROW_ID
-- Name            -> MEMBER_NAME
-- TierCode        -> TIER_CODE
-- DOB             -> DOB
-- EnrollmentDate  -> ENROLLMENT_DATE
-- Flight Date     -> FLIGHT_DATE
-- Individual or Corporate -> INDIVIDUAL_OR_CORPORATE

-- USA:
-- ID              -> SOURCE_ROW_ID
-- Name            -> MEMBER_NAME
-- TierCode        -> TIER_CODE
-- EnrollmentDate  -> ENROLLMENT_DATE
-- FlightDate      -> FLIGHT_DATE

-- NOTE:
-- Source serial numbers are not actual MEMBER_ID values.
-- Actual member identity must come from a trusted Member_Id.


-- ============================================================
-- SECTION 03: TRANSFORM AND STANDARDIZE SOURCE DATA
-- ============================================================

INSERT INTO SKYPOINTS_DB.STG.MEMBER_PROFILE
(
    GLOBAL_MEMBER_KEY,
    SOURCE_COUNTRY,
    SOURCE_ROW_ID,
    MEMBER_NAME,
    MEMBER_ID,
    ENROLLMENT_DATE,
    FLIGHT_DATE,
    TIER_CODE,
    AGENT_NAME,
    STATE,
    COUNTRY,
    POST_CODE,
    DOB,
    IS_ACTIVE,
    INDIVIDUAL_OR_CORPORATE,
    AGE,
    STALE_MEMBER,
    SOURCE_FILE,
    SOURCE_FILE_TS,
    SOURCE_ROW_NUMBER,
    BATCH_ID,
    RECORD_HASH,
    DQ_STATUS,
    DQ_ERRORS
)

WITH SOURCE_DATA AS
(
    SELECT
        SOURCE_COUNTRY,
        SOURCE_ROW_ID,
        RAW_RECORD,
        SOURCE_FILE,
        SOURCE_FILE_TS,
        SOURCE_ROW_NUMBER,
        BATCH_ID,

        CASE
            WHEN SOURCE_COUNTRY = 'AUS'
                THEN RAW_RECORD:"Member Name"::VARCHAR
            ELSE RAW_RECORD:"Name"::VARCHAR
        END AS MEMBER_NAME,

        CASE
            WHEN SOURCE_COUNTRY = 'AUS'
                THEN RAW_RECORD:"Tier Type"::VARCHAR
            ELSE RAW_RECORD:"TierCode"::VARCHAR
        END AS TIER_CODE,

        CASE
            WHEN SOURCE_COUNTRY = 'AUS'
                THEN TRY_TO_DATE(
                    NULLIF(RAW_RECORD:"Date of Birth"::VARCHAR, 'NULL')
                )
            WHEN SOURCE_COUNTRY = 'IND'
                THEN TRY_TO_DATE(
                    RAW_RECORD:"DOB"::VARCHAR,
                    'MM/DD/YYYY'
                )
            ELSE NULL
        END AS DOB,

        CASE
            WHEN SOURCE_COUNTRY = 'AUS'
                THEN TRY_TO_DATE(
                    RAW_RECORD:"Date of Enrollment"::VARCHAR
                )
            WHEN SOURCE_COUNTRY = 'IND'
                THEN TRY_TO_DATE(
                    RAW_RECORD:"EnrollmentDate"::VARCHAR,
                    'MM/DD/YYYY'
                )
            WHEN SOURCE_COUNTRY = 'USA'
                THEN TRY_TO_DATE(
                    LPAD(
                        RAW_RECORD:"EnrollmentDate"::VARCHAR,
                        8,
                        '0'
                    ),
                    'MMDDYYYY'
                )
        END AS ENROLLMENT_DATE,

        CASE
            WHEN SOURCE_COUNTRY = 'AUS'
                THEN TRY_TO_DATE(
                    RAW_RECORD:"Date of Flight"::VARCHAR
                )
            WHEN SOURCE_COUNTRY = 'IND'
                THEN TRY_TO_DATE(
                    RAW_RECORD:"Flight Date"::VARCHAR,
                    'MM/DD/YYYY'
                )
            WHEN SOURCE_COUNTRY = 'USA'
                THEN TRY_TO_DATE(
                    LPAD(
                        RAW_RECORD:"FlightDate"::VARCHAR,
                        8,
                        '0'
                    ),
                    'MMDDYYYY'
                )
        END AS FLIGHT_DATE,

        CASE
            WHEN SOURCE_COUNTRY = 'IND'
                THEN RAW_RECORD:"Individual or Corporate"::VARCHAR
            ELSE NULL
        END AS INDIVIDUAL_OR_CORPORATE,

        CASE
            WHEN SOURCE_COUNTRY = 'AUS'
                THEN RAW_RECORD:"Date of Birth"::VARCHAR
            WHEN SOURCE_COUNTRY = 'IND'
                THEN RAW_RECORD:"DOB"::VARCHAR
            ELSE NULL
        END AS RAW_DOB,

        CASE
            WHEN SOURCE_COUNTRY = 'AUS'
                THEN RAW_RECORD:"Date of Enrollment"::VARCHAR
            WHEN SOURCE_COUNTRY = 'IND'
                THEN RAW_RECORD:"EnrollmentDate"::VARCHAR
            WHEN SOURCE_COUNTRY = 'USA'
                THEN RAW_RECORD:"EnrollmentDate"::VARCHAR
        END AS RAW_ENROLLMENT_DATE,

        CASE
            WHEN SOURCE_COUNTRY = 'AUS'
                THEN RAW_RECORD:"Date of Flight"::VARCHAR
            WHEN SOURCE_COUNTRY = 'IND'
                THEN RAW_RECORD:"Flight Date"::VARCHAR
            WHEN SOURCE_COUNTRY = 'USA'
                THEN RAW_RECORD:"FlightDate"::VARCHAR
        END AS RAW_FLIGHT_DATE

    FROM SKYPOINTS_DB.RAW.MEMBER_PROFILE_RAW
    WHERE SOURCE_FILE <> 'member_profile_sample.txt'
),

CALCULATED AS
(
    SELECT
        NULL::VARCHAR AS GLOBAL_MEMBER_KEY,
        SOURCE_COUNTRY,
        SOURCE_ROW_ID,
        MEMBER_NAME,

        -- Country feeds contain serial numbers, not Member_Id.
        NULL::VARCHAR AS MEMBER_ID,

        ENROLLMENT_DATE,
        FLIGHT_DATE,
        TIER_CODE,
        NULL::VARCHAR AS AGENT_NAME,
        NULL::VARCHAR AS STATE,

        CASE SOURCE_COUNTRY
            WHEN 'AUS' THEN 'Australia'
            WHEN 'IND' THEN 'India'
            WHEN 'USA' THEN 'USA'
        END AS COUNTRY,

        NULL::NUMBER AS POST_CODE,
        DOB,
        NULL::VARCHAR AS IS_ACTIVE,
        INDIVIDUAL_OR_CORPORATE,

        CASE
            WHEN DOB IS NOT NULL THEN
                DATEDIFF(YEAR, DOB, CURRENT_DATE())
                - IFF(
                    TO_CHAR(CURRENT_DATE(), 'MMDD')
                    < TO_CHAR(DOB, 'MMDD'),
                    1,
                    0
                )
            ELSE NULL
        END AS AGE,

        CASE
            WHEN FLIGHT_DATE IS NULL THEN NULL
            ELSE DATEDIFF(
                DAY,
                FLIGHT_DATE,
                CURRENT_DATE()
            ) > 90
        END AS STALE_MEMBER,

        SOURCE_FILE,
        SOURCE_FILE_TS,
        SOURCE_ROW_NUMBER,
        BATCH_ID,

        SHA2(TO_JSON(RAW_RECORD), 256) AS RECORD_HASH,

        RAW_DOB,
        RAW_ENROLLMENT_DATE,
        RAW_FLIGHT_DATE

    FROM SOURCE_DATA
),

VALIDATED AS
(
    SELECT
        *,
        ARRAY_COMPACT(
            ARRAY_CONSTRUCT(
                IFF(
                    MEMBER_NAME IS NULL OR TRIM(MEMBER_NAME) = '',
                    'MISSING_MEMBER_NAME',
                    NULL
                ),
                IFF(
                    MEMBER_ID IS NULL,
                    'MISSING_ACTUAL_MEMBER_ID',
                    NULL
                ),
                IFF(
                    ENROLLMENT_DATE IS NULL,
                    'MISSING_OR_INVALID_ENROLLMENT_DATE',
                    NULL
                ),
                IFF(
                    RAW_FLIGHT_DATE IS NOT NULL
                    AND FLIGHT_DATE IS NULL,
                    'INVALID_FLIGHT_DATE',
                    NULL
                ),
                IFF(
                    RAW_DOB IS NOT NULL
                    AND UPPER(TRIM(RAW_DOB)) NOT IN ('NULL', '')
                    AND DOB IS NULL,
                    'INVALID_DOB',
                    NULL
                )
            )
        ) AS DQ_ERRORS

    FROM CALCULATED
)


-- ============================================================
-- SECTION 04B: TRANSFORM H/D MEMBER FEED
-- ============================================================

INSERT INTO SKYPOINTS_DB.STG.MEMBER_PROFILE
(
    GLOBAL_MEMBER_KEY,
    SOURCE_COUNTRY,
    SOURCE_ROW_ID,
    MEMBER_NAME,
    MEMBER_ID,
    ENROLLMENT_DATE,
    FLIGHT_DATE,
    TIER_CODE,
    AGENT_NAME,
    STATE,
    COUNTRY,
    POST_CODE,
    DOB,
    IS_ACTIVE,
    INDIVIDUAL_OR_CORPORATE,
    AGE,
    STALE_MEMBER,
    SOURCE_FILE,
    SOURCE_FILE_TS,
    SOURCE_ROW_NUMBER,
    BATCH_ID,
    RECORD_HASH,
    DQ_STATUS,
    DQ_ERRORS
)

WITH HD_DATA AS
(
    SELECT
        RAW_RECORD:"Member_Id"::VARCHAR AS MEMBER_ID,
        RAW_RECORD:"Member_Name"::VARCHAR AS MEMBER_NAME,
        RAW_RECORD:"Enrollment_Date"::VARCHAR AS RAW_ENROLLMENT_DATE,
        RAW_RECORD:"Last_Flight_Date"::VARCHAR AS RAW_FLIGHT_DATE,
        RAW_RECORD:"Tier_Code"::VARCHAR AS TIER_CODE,
        RAW_RECORD:"Agent_Name"::VARCHAR AS AGENT_NAME,
        RAW_RECORD:"State"::VARCHAR AS STATE,
        RAW_RECORD:"Country"::VARCHAR AS COUNTRY_CODE,
        RAW_RECORD:"DOB"::VARCHAR AS RAW_DOB,
        RAW_RECORD:"Is_Active"::VARCHAR AS IS_ACTIVE,
        SOURCE_FILE,
        SOURCE_FILE_TS,
        SOURCE_ROW_NUMBER,
        BATCH_ID,
        RAW_RECORD
    FROM SKYPOINTS_DB.RAW.MEMBER_PROFILE_RAW
    WHERE SOURCE_FILE = 'member_profile_sample.txt'
),

PARSED AS
(
    SELECT
        *,
        TRY_TO_DATE(RAW_ENROLLMENT_DATE, 'YYYYMMDD') AS ENROLLMENT_DATE,
        TRY_TO_DATE(RAW_FLIGHT_DATE, 'YYYYMMDD') AS FLIGHT_DATE,
        TRY_TO_DATE(RAW_DOB, 'MMDDYYYY') AS DOB
    FROM HD_DATA
),

CALCULATED AS
(
    SELECT
        MEMBER_ID AS GLOBAL_MEMBER_KEY,
        COUNTRY_CODE AS SOURCE_COUNTRY,
        NULL::VARCHAR AS SOURCE_ROW_ID,
        MEMBER_NAME,
        MEMBER_ID,
        ENROLLMENT_DATE,
        FLIGHT_DATE,
        TIER_CODE,
        AGENT_NAME,
        STATE,
        CASE COUNTRY_CODE
            WHEN 'USA' THEN 'USA'
            WHEN 'IND' THEN 'India'
            WHEN 'AUS' THEN 'Australia'
            ELSE COUNTRY_CODE
        END AS COUNTRY,
        NULL::NUMBER AS POST_CODE,
        DOB,
        IS_ACTIVE,
        NULL::VARCHAR AS INDIVIDUAL_OR_CORPORATE,

        CASE
            WHEN DOB IS NULL THEN NULL
            ELSE DATEDIFF(YEAR, DOB, CURRENT_DATE())
                 - IFF(
                     TO_CHAR(CURRENT_DATE(), 'MMDD')
                     < TO_CHAR(DOB, 'MMDD'),
                     1,
                     0
                 )
        END AS AGE,

        CASE
            WHEN FLIGHT_DATE IS NULL THEN NULL
            ELSE DATEDIFF(DAY, FLIGHT_DATE, CURRENT_DATE()) > 90
        END AS STALE_MEMBER,

        SOURCE_FILE,
        SOURCE_FILE_TS,
        SOURCE_ROW_NUMBER,
        BATCH_ID,
        SHA2(TO_JSON(RAW_RECORD), 256) AS RECORD_HASH,

        ARRAY_COMPACT(
            ARRAY_CONSTRUCT(
                IFF(MEMBER_ID IS NULL OR TRIM(MEMBER_ID) = '',
                    'MISSING_MEMBER_ID', NULL),
                IFF(MEMBER_NAME IS NULL OR TRIM(MEMBER_NAME) = '',
                    'MISSING_MEMBER_NAME', NULL),
                IFF(ENROLLMENT_DATE IS NULL,
                    'MISSING_OR_INVALID_ENROLLMENT_DATE', NULL)
            )
        ) AS DQ_ERRORS

    FROM PARSED
)

SELECT
    GLOBAL_MEMBER_KEY,
    SOURCE_COUNTRY,
    SOURCE_ROW_ID,
    MEMBER_NAME,
    MEMBER_ID,
    ENROLLMENT_DATE,
    FLIGHT_DATE,
    TIER_CODE,
    AGENT_NAME,
    STATE,
    COUNTRY,
    POST_CODE,
    DOB,
    IS_ACTIVE,
    INDIVIDUAL_OR_CORPORATE,
    AGE,
    STALE_MEMBER,
    SOURCE_FILE,
    SOURCE_FILE_TS,
    SOURCE_ROW_NUMBER,
    BATCH_ID,
    RECORD_HASH,

    IFF(ARRAY_SIZE(DQ_ERRORS) = 0, 'VALID', 'INVALID'),
    DQ_ERRORS

FROM CALCULATED T

WHERE NOT EXISTS
(
    SELECT 1
    FROM SKYPOINTS_DB.STG.MEMBER_PROFILE S
    WHERE S.MEMBER_ID = T.MEMBER_ID
      AND S.SOURCE_FILE = T.SOURCE_FILE
      AND S.BATCH_ID = T.BATCH_ID
);

-- ============================================================
-- SECTION 04: INSERT TRANSFORMED DATA INTO STAGING
-- ============================================================

SELECT
    GLOBAL_MEMBER_KEY,
    SOURCE_COUNTRY,
    SOURCE_ROW_ID,
    MEMBER_NAME,
    MEMBER_ID,
    ENROLLMENT_DATE,
    FLIGHT_DATE,
    TIER_CODE,
    AGENT_NAME,
    STATE,
    COUNTRY,
    POST_CODE,
    DOB,
    IS_ACTIVE,
    INDIVIDUAL_OR_CORPORATE,
    AGE,
    STALE_MEMBER,
    SOURCE_FILE,
    SOURCE_FILE_TS,
    SOURCE_ROW_NUMBER,
    BATCH_ID,
    RECORD_HASH,

    IFF(
        ARRAY_SIZE(DQ_ERRORS) = 0,
        'VALID',
        'INVALID'
    ) AS DQ_STATUS,

    DQ_ERRORS

FROM VALIDATED T

WHERE NOT EXISTS
(
    SELECT 1
    FROM SKYPOINTS_DB.STG.MEMBER_PROFILE S
    WHERE S.SOURCE_COUNTRY = T.SOURCE_COUNTRY
      AND S.SOURCE_ROW_ID = T.SOURCE_ROW_ID
      AND S.BATCH_ID = T.BATCH_ID
);


-- ============================================================
-- SECTION 05: VERIFY STAGING RECORD COUNTS
-- ============================================================

SELECT
    SOURCE_COUNTRY,
    COUNT(*) AS TOTAL_RECORDS,
    COUNT(DISTINCT SOURCE_ROW_ID) AS UNIQUE_SERIAL_NUMBERS
FROM SKYPOINTS_DB.STG.MEMBER_PROFILE
GROUP BY SOURCE_COUNTRY
ORDER BY SOURCE_COUNTRY;


-- ============================================================
-- SECTION 06: VERIFY TRANSFORMED MEMBER DATA
-- ============================================================

SELECT
    SOURCE_COUNTRY,
    SOURCE_ROW_ID,
    MEMBER_NAME,
    MEMBER_ID,
    ENROLLMENT_DATE,
    FLIGHT_DATE,
    TIER_CODE,
    DOB,
    AGE,
    STALE_MEMBER,
    DQ_STATUS,
    DQ_ERRORS
FROM SKYPOINTS_DB.STG.MEMBER_PROFILE
ORDER BY SOURCE_COUNTRY, SOURCE_ROW_NUMBER;


-- ============================================================
-- SECTION 07: DATA QUALITY SUMMARY
-- ============================================================

SELECT
    SOURCE_COUNTRY,
    DQ_STATUS,
    COUNT(*) AS RECORD_COUNT
FROM SKYPOINTS_DB.STG.MEMBER_PROFILE
GROUP BY SOURCE_COUNTRY, DQ_STATUS
ORDER BY SOURCE_COUNTRY, DQ_STATUS;
