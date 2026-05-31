CREATE DATABASE IF NOT EXISTS IMAGE_EXTRACT;

USE DATABASE IMAGE_EXTRACT;

CREATE SCHEMA IF NOT EXISTS IMAGE_EXTRACT.RAW;
CREATE SCHEMA IF NOT EXISTS IMAGE_EXTRACT.CURATED;
CREATE SCHEMA IF NOT EXISTS IMAGE_EXTRACT.ANALYTICS;

CREATE STAGE IF NOT EXISTS IMAGE_EXTRACT.ANALYTICS.RECEIPT_STAGE
    DIRECTORY = (ENABLE = TRUE);

LIST @IMAGE_EXTRACT.ANALYTICS.RECEIPT_STAGE;

CREATE OR REPLACE TABLE IMAGE_EXTRACT.RAW.RECEIPT (
    FILE_NAME VARCHAR(16777216),
    STORE_NAME VARCHAR(16777216),
    STORE_ADDRESS VARCHAR(16777216),
    RECEIPT_DATE VARCHAR(16777216),
    TOTAL_AMOUNT VARCHAR(16777216),
    SUBTOTAL VARCHAR(16777216),
    TAX VARCHAR(16777216),
    PAYMENT_METHOD VARCHAR(16777216),
    ITEMS VARIANT,
    RAW_TEXT VARCHAR(16777216),
    LOAD_TIME TIMESTAMP_NTZ(9) DEFAULT CURRENT_TIMESTAMP()
);

CREATE OR REPLACE STAGE IMAGE_EXTRACT.ANALYTICS.RECEIPT_STAGE_UNENCRYPTED
    DIRECTORY = (ENABLE = TRUE)
    ENCRYPTION = (TYPE = 'SNOWFLAKE_SSE');

COPY FILES INTO @IMAGE_EXTRACT.ANALYTICS.RECEIPT_STAGE_UNENCRYPTED
FROM @IMAGE_EXTRACT.ANALYTICS.RECEIPT_STAGE;

ALTER STAGE IMAGE_EXTRACT.ANALYTICS.RECEIPT_STAGE_UNENCRYPTED REFRESH;

INSERT INTO IMAGE_EXTRACT.RAW.RECEIPT (FILE_NAME, STORE_NAME, STORE_ADDRESS, RECEIPT_DATE, TOTAL_AMOUNT, SUBTOTAL, TAX, PAYMENT_METHOD, ITEMS, RAW_TEXT)
WITH parsed AS (
    SELECT 
        RELATIVE_PATH AS FILE_NAME,
        AI_PARSE_DOCUMENT(
            TO_FILE('@IMAGE_EXTRACT.ANALYTICS.RECEIPT_STAGE_UNENCRYPTED', RELATIVE_PATH),
            {'mode': 'OCR'}
        ):content::VARCHAR AS RAW_TEXT
    FROM DIRECTORY(@IMAGE_EXTRACT.ANALYTICS.RECEIPT_STAGE_UNENCRYPTED)
),
extracted AS (
    SELECT
        FILE_NAME,
        RAW_TEXT,
        AI_EXTRACT(
            RAW_TEXT,
            {
                'store_name': 'The name of the store, restaurant, or business. Must not be None.',
                'store_address': 'The full street address including city, state and zip code. Must not be None.',
                'receipt_date': 'The date of the transaction in YYYY-MM-DD format',
                'total_amount': 'The total amount paid including tax as a number without currency symbol',
                'subtotal': 'The subtotal before tax as a number without currency symbol',
                'tax': 'The tax amount as a number without currency symbol',
                'payment_method': 'The payment method used (cash, credit card, debit, etc.)',
                'items': 'A JSON array of items purchased, each with name and price'
            }
        ) AS extracted_data
    FROM parsed
)
SELECT
    FILE_NAME,
    NULLIF(extracted_data:response:store_name::VARCHAR, 'None'),
    NULLIF(extracted_data:response:store_address::VARCHAR, 'None'),
    extracted_data:response:receipt_date::VARCHAR,
    '$' || REPLACE(REPLACE(extracted_data:response:total_amount::VARCHAR, '$', ''), ' ', ''),
    '$' || REPLACE(REPLACE(extracted_data:response:subtotal::VARCHAR, '$', ''), ' ', ''),
    extracted_data:response:tax::VARCHAR,
    NULLIF(extracted_data:response:payment_method::VARCHAR, 'None'),
    extracted_data:response:items::VARIANT,
    RAW_TEXT
FROM extracted;

-- Fix any remaining None store names by re-extracting from raw text
UPDATE IMAGE_EXTRACT.RAW.RECEIPT
SET STORE_NAME = AI_EXTRACT(RAW_TEXT, {'store_name': 'The name of the store, restaurant, or business'}):response:store_name::VARCHAR
WHERE STORE_NAME IS NULL;

-- Fix any remaining None store addresses by re-extracting from raw text
UPDATE IMAGE_EXTRACT.RAW.RECEIPT
SET STORE_ADDRESS = AI_EXTRACT(RAW_TEXT, {'store_address': 'The full street address including city, state and zip code'}):response:store_address::VARCHAR
WHERE STORE_ADDRESS IS NULL;

-- Set any remaining None values to NULL
UPDATE IMAGE_EXTRACT.RAW.RECEIPT SET STORE_NAME = NULL WHERE STORE_NAME = 'None';
UPDATE IMAGE_EXTRACT.RAW.RECEIPT SET STORE_ADDRESS = NULL WHERE STORE_ADDRESS = 'None';
UPDATE IMAGE_EXTRACT.RAW.RECEIPT SET PAYMENT_METHOD = NULL WHERE PAYMENT_METHOD = 'None';

CREATE OR REPLACE TABLE CURATED.RECEIPT_ITEMS AS
SELECT
    STORE_NAME,
    RECEIPT_DATE,
    ITEM.VALUE:name::STRING AS ITEM_NAME,
    ITEM.VALUE:price::FLOAT AS ITEM_PRICE
FROM IMAGE_EXTRACT.RAW.RECEIPT,
LATERAL FLATTEN(INPUT => ITEMS) ITEM;


CREATE OR REPLACE VIEW V_MERCHANT_SPEND AS
SELECT
    STORE_NAME,
    SUM(TOTAL_AMOUNT) AS TOTAL_SPEND,
    COUNT(*) AS NUM_RECEIPTS
FROM IMAGE_EXTRACT.RAW.RECEIPT
GROUP BY STORE_NAME;


CREATE OR REPLACE VIEW V_DAILY_SPEND AS
SELECT
    RECEIPT_DATE,
    SUM(TOTAL_AMOUNT) TOTAL_SPEND
FROM IMAGE_EXTRACT.RAW.RECEIPT
GROUP BY RECEIPT_DATE;


CREATE OR REPLACE VIEW V_ITEM_SPEND AS
SELECT
    ITEM_NAME,
    SUM(ITEM_PRICE) TOTAL_SPEND
FROM CURATED.RECEIPT_ITEMS
GROUP BY ITEM_NAME;

