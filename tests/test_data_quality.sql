
-- =====================================================
-- SKYPOINTS DATA ENGINEERING
-- AUTOMATED DATA QUALITY TESTS
-- =====================================================

USE DATABASE SKYPOINTS_DB;

WITH TEST_RESULTS AS
(
    -- Test 1: No duplicate canonical member IDs
    SELECT
        'No duplicate MEMBER_ID in MEMBER_CURRENT' AS TEST_NAME,
        COUNT(*) AS FAILED_COUNT
    FROM
    (
        SELECT MEMBER_ID
        FROM CURATED.MEMBER_CURRENT
        WHERE MEMBER_ID IS NOT NULL
        GROUP BY MEMBER_ID
        HAVING COUNT(*) > 1
    )

    UNION ALL

    -- Test 2: No missing member names
    SELECT
        'No missing member names in MEMBER_CURRENT',
        COUNT(*)
    FROM CURATED.MEMBER_CURRENT
    WHERE MEMBER_NAME IS NULL OR TRIM(MEMBER_NAME) = ''

    UNION ALL

    -- Test 3: Age must be NULL when DOB is NULL
    SELECT
        'Age is NULL when DOB is NULL',
        COUNT(*)
    FROM CURATED.MEMBER_CURRENT
    WHERE DOB IS NULL AND AGE IS NOT NULL

    UNION ALL

    -- Test 4: Age must not be NULL when DOB is available
    SELECT
        'Age is populated when DOB is available',
        COUNT(*)
    FROM CURATED.MEMBER_CURRENT
    WHERE DOB IS NOT NULL AND AGE IS NULL

    UNION ALL

    -- Test 5: India table contains only India records
    SELECT
        'TABLE_INDIA contains only IND records',
        COUNT(*)
    FROM CURATED.TABLE_INDIA
    WHERE SOURCE_COUNTRY <> 'IND'
       OR SOURCE_COUNTRY IS NULL

    UNION ALL

    -- Test 6: USA table contains only USA records
    SELECT
        'TABLE_USA contains only USA records',
        COUNT(*)
    FROM CURATED.TABLE_USA
    WHERE SOURCE_COUNTRY <> 'USA'
       OR SOURCE_COUNTRY IS NULL

    UNION ALL

    -- Test 7: Australia table contains only AUS records
    SELECT
        'TABLE_AUSTRALIA contains only AUS records',
        COUNT(*)
    FROM CURATED.TABLE_AUSTRALIA
    WHERE SOURCE_COUNTRY <> 'AUS'
       OR SOURCE_COUNTRY IS NULL

    UNION ALL

    -- Test 8: No duplicate redemption transaction IDs
    SELECT
        'No duplicate redemption transaction IDs',
        COUNT(*)
    FROM
    (
        SELECT TXN_ID
        FROM STG.REDEMPTION_TRANSACTIONS
        GROUP BY TXN_ID
        HAVING COUNT(*) > 1
    )

    UNION ALL

    -- Test 9: No negative redemption miles
    SELECT
        'No negative redemption miles',
        COUNT(*)
    FROM STG.REDEMPTION_TRANSACTIONS
    WHERE MILES_REDEEMED < 0

    UNION ALL

    -- Test 10: No missing redemption transaction IDs
    SELECT
        'No missing redemption transaction IDs',
        COUNT(*)
    FROM STG.REDEMPTION_TRANSACTIONS
    WHERE TXN_ID IS NULL
    UNION ALL

    SELECT 'TABLE_INDIA has 4 sample rows', ABS(COUNT(*) - 4)
    FROM CURATED.TABLE_INDIA

    UNION ALL

    SELECT 'TABLE_USA has 4 sample rows', ABS(COUNT(*) - 4)
    FROM CURATED.TABLE_USA

    UNION ALL

    SELECT 'TABLE_AUSTRALIA has 3 sample rows', ABS(COUNT(*) - 3)
    FROM CURATED.TABLE_AUSTRALIA

    UNION ALL

    SELECT 'TABLE_PHILIPPINES has 1 sample rows', ABS(COUNT(*) - 1)
    FROM CURATED.TABLE_PHILIPPINES

    UNION ALL

    SELECT 'TABLE_CANADA has 1 sample rows', ABS(COUNT(*) - 1)
    FROM CURATED.TABLE_CANADA

    UNION ALL

    SELECT 'Redemption sample has 2 rows', ABS(COUNT(*) - 2)
    FROM STG.REDEMPTION_TRANSACTIONS

    UNION ALL

    SELECT 'Redemption sample totals 17000 miles', ABS(COALESCE(SUM(MILES_REDEEMED), 0) - 17000)
    FROM STG.REDEMPTION_TRANSACTIONS
)
SELECT
    TEST_NAME,
    CASE
        WHEN FAILED_COUNT = 0 THEN 'PASS'
        ELSE 'FAIL'
    END AS TEST_STATUS,
    FAILED_COUNT
FROM TEST_RESULTS
ORDER BY TEST_NAME;
