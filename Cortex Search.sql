CREATE OR REPLACE TABLE IMAGE_EXTRACT.RAW.RECEIPT_DOCUMENTS AS
SELECT
    ROW_NUMBER() OVER(ORDER BY RECEIPT_DATE) AS DOC_ID,
    CONCAT(
        'Store: ', COALESCE(STORE_NAME, ''),
        ' Date: ', COALESCE(RECEIPT_DATE, ''),
        ' Total: ', COALESCE(TOTAL_AMOUNT, ''),
        ' Payment: ', COALESCE(PAYMENT_METHOD, ''),
        ' Address: ', COALESCE(STORE_ADDRESS, '')
    ) AS DOCUMENT_TEXT,
    STORE_NAME,
    RECEIPT_DATE
FROM IMAGE_EXTRACT.RAW.RECEIPT;

CREATE OR REPLACE CORTEX SEARCH SERVICE IMAGE_EXTRACT.RAW.RECEIPT_SEARCH
ON DOCUMENT_TEXT
ATTRIBUTES STORE_NAME, RECEIPT_DATE
WAREHOUSE = COMPUTE_WH
TARGET_LAG = '1 minute'
AS
SELECT
    DOC_ID,
    DOCUMENT_TEXT,
    STORE_NAME,
    RECEIPT_DATE
FROM IMAGE_EXTRACT.RAW.RECEIPT_DOCUMENTS;

SELECT PARSE_JSON(
    SNOWFLAKE.CORTEX.SEARCH_PREVIEW(
        'IMAGE_EXTRACT.RAW.RECEIPT_SEARCH',
        '{
            "query": "coffee purchases",
            "columns": ["DOCUMENT_TEXT", "STORE_NAME", "RECEIPT_DATE"],
            "limit": 5
        }'
    )
)['results'] AS results;

SET QUESTION = 'What are my top spending categories and which stores did I visit most frequently?';

WITH search_results AS (
    SELECT PARSE_JSON(
        SNOWFLAKE.CORTEX.SEARCH_PREVIEW(
            'IMAGE_EXTRACT.RAW.RECEIPT_SEARCH',
            '{
                "query": "' || $QUESTION || '",
                "columns": ["DOCUMENT_TEXT", "STORE_NAME", "RECEIPT_DATE"],
                "limit": 10
            }'
        )
    )['results'] AS results
),
context AS (
    SELECT LISTAGG(value['DOCUMENT_TEXT']::VARCHAR, '\n\n') AS context_text
    FROM search_results, LATERAL FLATTEN(input => results)
)
SELECT SNOWFLAKE.CORTEX.COMPLETE(
    'mistral-large2',
    CONCAT(
        'You are a helpful financial assistant that analyzes receipt data. ',
        'Use the following receipt context to answer the user question accurately. ',
        'If the context does not contain enough information, say so.\n\n',
        '<context>\n', context_text, '\n</context>\n\n',
        '<question>\n', $QUESTION, '\n</question>\n\n',
        'Answer:'
    )
) AS RAG_RESPONSE
FROM context;
