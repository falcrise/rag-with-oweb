# --- file: rag-api/Dockerfile ---
FROM python:3.12-slim

# [Security] Run as non-root
RUN groupadd -r appuser && useradd -r -g appuser appuser

WORKDIR /app

# [Dependencies] Install separately for layer caching
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

# [App] Copy source
COPY app/ ./app/

# Read-only filesystem safe: tmp dir for uploads
RUN mkdir -p /tmp/uploads && chown appuser:appuser /tmp/uploads

USER appuser

EXPOSE 8000

CMD ["uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000", "--workers", "2"]
