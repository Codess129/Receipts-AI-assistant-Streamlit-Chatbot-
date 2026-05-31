import os
import json
import logging
import streamlit as st

logging.basicConfig(level=logging.DEBUG)
logger = logging.getLogger(__name__)

st.title("Receipt AI Assistant")

try:
    conn = st.connection("snowflake", ttl=os.getenv("SNOWFLAKE_CONNECTION_TTL"))
    session = conn.session()
    logger.info("Snowflake connection established successfully")
except Exception as e:
    logger.error(f"Failed to connect to Snowflake: {e}")
    st.error(f"Connection error: {e}")
    st.stop()

SEARCH_SERVICE = "IMAGE_EXTRACT.RAW.RECEIPT_SEARCH"

if "messages" not in st.session_state:
    st.session_state.messages = []

SUGGESTIONS = {
    ":blue[:material/search:] Where did I spend the most?": "Which stores did I spend the most money at?",
    ":green[:material/restaurant:] What food did I buy?": "What food items appear most frequently on my receipts?",
    ":orange[:material/calendar_today:] Recent purchases": "What are my most recent purchases?",
}

if not st.session_state.messages:
    selected = st.pills("Try asking:", list(SUGGESTIONS.keys()), label_visibility="collapsed")
    if selected:
        st.session_state.messages.append({"role": "user", "content": SUGGESTIONS[selected]})
        st.rerun()

for msg in st.session_state.messages:
    with st.chat_message(msg["role"]):
        st.write(msg["content"])


def search_receipts(query, limit=5):
    try:
        logger.debug(f"Searching for: {query}")
        search_query = json.dumps({
            "query": query,
            "columns": ["DOCUMENT_TEXT", "STORE_NAME", "RECEIPT_DATE"],
            "limit": limit
        })
        sql = f"""
            SELECT PARSE_JSON(
                SNOWFLAKE.CORTEX.SEARCH_PREVIEW(
                    '{SEARCH_SERVICE}',
                    '{search_query.replace("'", "''")}'
                )
            )['results'] AS results
        """
        result = session.sql(sql).collect()
        results = json.loads(result[0]["RESULTS"])
        logger.info(f"Search returned {len(results)} results")
        return results
    except Exception as e:
        logger.error(f"Cortex Search error: {e}", exc_info=True)
        st.error(f"Search service error: {e}")
        return []


def build_context(results):
    context = ""
    for i, r in enumerate(results):
        context += f"Receipt {i+1}: {r['DOCUMENT_TEXT']}\n\n"
    return context


def get_response(question, context):
    try:
        prompt = (
            "You are a helpful financial assistant that analyzes receipt data. "
            "Use the following receipt context to answer the user question accurately. "
            "Be concise and specific. If the context does not contain enough information, say so.\n\n"
            f"<context>\n{context}\n</context>\n\n"
            f"<question>\n{question}\n</question>\n\n"
            "Answer:"
        )
        logger.debug(f"Calling Cortex Complete with prompt length: {len(prompt)}")
        escaped_prompt = prompt.replace("\\", "\\\\").replace("'", "''")
        sql = f"SELECT SNOWFLAKE.CORTEX.COMPLETE('mistral-large2', '{escaped_prompt}') AS response"
        result = session.sql(sql).collect()
        response = result[0]["RESPONSE"]
        logger.info("Cortex Complete returned successfully")
        return response
    except Exception as e:
        logger.error(f"Cortex Complete error: {e}", exc_info=True)
        st.error(f"LLM error: {e}")
        return "Sorry, I encountered an error generating a response."


if question := st.chat_input("Ask about your receipts"):
    st.session_state.messages.append({"role": "user", "content": question})

    with st.chat_message("user"):
        st.write(question)

    with st.chat_message("assistant"):
        with st.spinner("Searching receipts..."):
            results = search_receipts(question)
            if results:
                context = build_context(results)
                response = get_response(question, context)
            else:
                response = "No matching receipts found. Try rephrasing your question."
            st.write(response)

            if results:
                with st.expander("Sources"):
                    for r in results:
                        st.caption(f"{r['STORE_NAME']} — {r['RECEIPT_DATE']}")

    st.session_state.messages.append({"role": "assistant", "content": response})
