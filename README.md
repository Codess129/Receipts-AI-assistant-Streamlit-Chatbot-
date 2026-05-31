# Receipt AI Assistant - Streamlit Chatbot

An AI-powered receipt analysis system built on Snowflake that extracts structured data from receipt images using Cortex AI functions and provides a conversational interface via a Streamlit chatbot.

## Architecture

```
Receipt Images (Stage)
    → AI_PARSE_DOCUMENT (OCR)
    → AI_EXTRACT (Structured Fields)
    → Cortex Search Service (Retrieval)
    → Cortex Complete (RAG Generation)
    → Streamlit Chat UI
```

## Project Structure

```
├── .gitignore
├── README.md
├── Image Extraction.sql        # Database setup + AI image extraction pipeline
├── Cortex Search.sql           # Cortex Search Service + RAG logic
├── Semantic Model.sql          # Semantic View for Cortex Analyst
└── Receipt AI Assistant/       # Streamlit app
    ├── .streamlit/config.toml
    ├── snowflake.yml
    ├── pyproject.toml
    └── streamlit_app.py
```

## Features

- **Image Extraction**: Scans 200 receipt images using `AI_PARSE_DOCUMENT` (OCR) and `AI_EXTRACT` to pull structured fields (store name, address, date, total, items, etc.)
- **Data Quality**: Automatic re-extraction for missing values, date normalization to YYYY-MM-DD, currency standardization
- **Cortex Search**: Semantic search over receipt documents
- **RAG Chatbot**: Streamlit app with conversational UI powered by `mistral-large2`
- **Cortex Analyst**: Semantic view with verified queries for natural language analytics

## Snowflake Services Used

| Service | Purpose |
|---------|---------|
| `AI_PARSE_DOCUMENT` | OCR extraction from receipt images |
| `AI_EXTRACT` | Structured field extraction from text |
| `CORTEX SEARCH SERVICE` | Semantic search over receipt documents |
| `CORTEX.COMPLETE` | LLM generation for RAG responses |
| `Semantic View` | Natural language analytics via Cortex Analyst |

## Setup Instructions

### 1. Run SQL Files (in order)
1. `Image Extraction.sql` — Creates database, schemas, stages, and runs the AI extraction pipeline
2. `Cortex Search.sql` — Creates the search service and RAG query
3. `Semantic Model.sql` — Creates the semantic view for Cortex Analyst

### 2. Deploy Streamlit App
The `Receipt AI Assistant/` folder is a Streamlit in Snowflake app:
- Warehouse: `COMPUTE_WH`
- Compute Pool: `SYSTEM_COMPUTE_POOL_CPU`

### 3. Upload Receipts
Upload receipt images (`.jpg`) to `@IMAGE_EXTRACT.ANALYTICS.RECEIPT_STAGE` before running the extraction pipeline.

## Requirements

- Snowflake account with Cortex AI functions enabled
- `ACCOUNTADMIN` role (or equivalent privileges)
- Warehouse: `COMPUTE_WH`
- Compute Pool for Streamlit container runtime

## GitHub

Repository: [Receipts-AI-Assistant-Streamlit-Chatbot](https://github.com/Codess129/Receipts-AI-assistant-Streamlit-Chatbot-.git)
