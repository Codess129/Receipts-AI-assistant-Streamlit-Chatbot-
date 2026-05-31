CREATE SCHEMA IF NOT EXISTS IMAGE_EXTRACT.ANALYTICS;

CALL SYSTEM$CREATE_SEMANTIC_VIEW_FROM_YAML(
  'IMAGE_EXTRACT.ANALYTICS',
  $$
name: RECEIPT_SEMANTIC_VIEW
description: "Semantic view for analyzing receipt and spending data extracted from scanned images"

tables:
  - name: RECEIPTS
    description: "Receipt data extracted from scanned images using AI_PARSE_DOCUMENT and AI_EXTRACT"
    base_table:
      database: IMAGE_EXTRACT
      schema: RAW
      table: RECEIPT
    dimensions:
      - name: STORE_NAME
        synonyms: ["merchant", "restaurant", "shop", "vendor", "business"]
        description: "Name of the store or restaurant"
        expr: STORE_NAME
        data_type: VARCHAR
      - name: STORE_ADDRESS
        synonyms: ["location", "address", "place"]
        description: "Full street address of the store including city, state and zip"
        expr: STORE_ADDRESS
        data_type: VARCHAR
      - name: PAYMENT_METHOD
        synonyms: ["payment type", "paid with", "payment"]
        description: "Method of payment used (cash, credit card, Visa, etc.)"
        expr: PAYMENT_METHOD
        data_type: VARCHAR
        is_enum: true
      - name: FILE_NAME
        description: "Source receipt image file name"
        expr: FILE_NAME
        data_type: VARCHAR
    time_dimensions:
      - name: RECEIPT_DATE
        synonyms: ["date", "purchase date", "transaction date", "when"]
        description: "Date of the transaction in YYYY-MM-DD format"
        expr: RECEIPT_DATE
        data_type: VARCHAR
    facts:
      - name: TOTAL_AMOUNT
        synonyms: ["total", "amount paid", "bill", "grand total"]
        description: "Total amount paid including tax in dollars"
        expr: "TRY_CAST(REPLACE(TOTAL_AMOUNT, '$', '') AS FLOAT)"
        data_type: FLOAT
      - name: SUBTOTAL
        synonyms: ["subtotal before tax", "pre-tax total"]
        description: "Subtotal before tax in dollars"
        expr: "TRY_CAST(REPLACE(SUBTOTAL, '$', '') AS FLOAT)"
        data_type: FLOAT
      - name: TAX
        synonyms: ["tax amount", "sales tax"]
        description: "Tax amount charged in dollars"
        expr: "TRY_CAST(TAX AS FLOAT)"
        data_type: FLOAT
    metrics:
      - name: TOTAL_SPEND
        synonyms: ["total spending", "sum of spending", "all spending"]
        description: "Sum of all receipt totals"
        expr: "SUM(TRY_CAST(REPLACE(TOTAL_AMOUNT, '$', '') AS FLOAT))"
      - name: AVERAGE_SPEND
        synonyms: ["average receipt", "avg spend", "mean spend"]
        description: "Average amount per receipt"
        expr: "AVG(TRY_CAST(REPLACE(TOTAL_AMOUNT, '$', '') AS FLOAT))"
      - name: RECEIPT_COUNT
        synonyms: ["number of receipts", "transaction count", "how many receipts"]
        description: "Total number of receipts"
        expr: "COUNT(*)"
      - name: TOTAL_TAX_PAID
        synonyms: ["sum of tax", "all taxes"]
        description: "Sum of all tax amounts"
        expr: "SUM(TRY_CAST(TAX AS FLOAT))"
      - name: MAX_SPEND
        synonyms: ["highest receipt", "most expensive", "biggest purchase"]
        description: "Maximum single receipt total"
        expr: "MAX(TRY_CAST(REPLACE(TOTAL_AMOUNT, '$', '') AS FLOAT))"
      - name: MIN_SPEND
        synonyms: ["lowest receipt", "cheapest", "smallest purchase"]
        description: "Minimum single receipt total"
        expr: "MIN(TRY_CAST(REPLACE(TOTAL_AMOUNT, '$', '') AS FLOAT))"

verified_queries:
  - name: top_stores_by_spend
    question: "Which stores did I spend the most at?"
    use_as_onboarding_question: true
    sql: |
      SELECT STORE_NAME, SUM(TRY_CAST(REPLACE(TOTAL_AMOUNT, '$', '') AS FLOAT)) AS total_spend
      FROM IMAGE_EXTRACT.RAW.RECEIPT
      GROUP BY STORE_NAME
      ORDER BY total_spend DESC
      LIMIT 10
  - name: monthly_spending
    question: "What is my monthly spending?"
    use_as_onboarding_question: true
    sql: |
      SELECT DATE_TRUNC('month', TRY_TO_DATE(RECEIPT_DATE)) AS month,
             SUM(TRY_CAST(REPLACE(TOTAL_AMOUNT, '$', '') AS FLOAT)) AS total_spend
      FROM IMAGE_EXTRACT.RAW.RECEIPT
      GROUP BY month
      ORDER BY month
  - name: spending_by_payment_method
    question: "How much did I spend by payment method?"
    use_as_onboarding_question: true
    sql: |
      SELECT PAYMENT_METHOD, SUM(TRY_CAST(REPLACE(TOTAL_AMOUNT, '$', '') AS FLOAT)) AS total_spend
      FROM IMAGE_EXTRACT.RAW.RECEIPT
      WHERE PAYMENT_METHOD IS NOT NULL
      GROUP BY PAYMENT_METHOD
      ORDER BY total_spend DESC
  - name: average_receipt_amount
    question: "What is my average receipt amount?"
    sql: |
      SELECT AVG(TRY_CAST(REPLACE(TOTAL_AMOUNT, '$', '') AS FLOAT)) AS average_spend
      FROM IMAGE_EXTRACT.RAW.RECEIPT
  - name: receipts_per_store
    question: "How many times did I visit each store?"
    sql: |
      SELECT STORE_NAME, COUNT(*) AS visit_count
      FROM IMAGE_EXTRACT.RAW.RECEIPT
      GROUP BY STORE_NAME
      ORDER BY visit_count DESC
      LIMIT 10
  $$
);
