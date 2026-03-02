# --- file: rag-api/app/main.py ---
# [RAG API] FastAPI service for PDF ingestion and retrieval-augmented generation.
#
# Endpoints:
#   GET  /healthz           - Liveness probe
#   GET  /readyz            - Readiness probe (checks Qdrant connectivity)
#   POST /ingest            - Upload a PDF, embed chunks, upsert into Qdrant
#   POST /query             - Answer a question using retrieved context
#
# Config via environment variables (see Settings class below).
# Authentication: Workload Identity via DefaultAzureCredential (no keys stored).

from __future__ import annotations

import hashlib
import io
import os
import tempfile
import uuid
from typing import List

import httpx
import pdfplumber
import structlog
from azure.identity import DefaultAzureCredential
from azure.storage.blob import BlobServiceClient
from fastapi import FastAPI, File, HTTPException, UploadFile, status
from fastapi.responses import JSONResponse
from pydantic import BaseModel, Field
from pydantic_settings import BaseSettings
from qdrant_client import QdrantClient
from qdrant_client.http.models import (
    Distance,
    PointStruct,
    ScoredPoint,
    VectorParams,
)

# ── [Config Loader] ───────────────────────────────────────────────────────────
class Settings(BaseSettings):
    """All configuration comes from environment variables (injected by ConfigMap)."""

    qdrant_host: str = "qdrant.platform.svc.cluster.local"
    qdrant_port: int = 6333
    qdrant_collection_name: str = "documents"

    storage_account_name: str = ""
    storage_container_documents: str = "documents"
    storage_container_processed: str = "processed"
    storage_account_key: str = ""     # Optional; prefer Workload Identity

    llm_base_url: str = "http://ollama.ai.svc.cluster.local:11434"
    llm_model: str = "phi3:mini"
    embedding_model: str = "nomic-embed-text"

    chunk_size: int = 512
    chunk_overlap: int = 64

    log_level: str = "INFO"

    class Config:
        env_file = ".env"
        case_sensitive = False


settings = Settings()

# ── [Logging] ─────────────────────────────────────────────────────────────────
structlog.configure(
    wrapper_class=structlog.make_filtering_bound_logger(
        getattr(__import__("logging"), settings.log_level, 20)
    ),
    processors=[
        structlog.processors.TimeStamper(fmt="iso"),
        structlog.processors.JSONRenderer(),
    ],
)
log = structlog.get_logger()

# ── [Clients] ─────────────────────────────────────────────────────────────────
qdrant = QdrantClient(host=settings.qdrant_host, port=settings.qdrant_port)

def _get_blob_client() -> BlobServiceClient:
    """Return a BlobServiceClient using Workload Identity or account key."""
    account_url = f"https://{settings.storage_account_name}.blob.core.windows.net"
    if settings.storage_account_key:
        return BlobServiceClient(
            account_url=account_url,
            credential=settings.storage_account_key,
        )
    # Workload Identity / DefaultAzureCredential (preferred)
    return BlobServiceClient(
        account_url=account_url,
        credential=DefaultAzureCredential(),
    )


# ── [FastAPI App] ─────────────────────────────────────────────────────────────
app = FastAPI(
    title="RAG API",
    description="PDF ingestion + RAG query service for the Azure RAG Platform.",
    version="0.1.0",
)


# ── [Health Probes] ───────────────────────────────────────────────────────────
@app.get("/healthz", status_code=200, tags=["health"])
async def liveness() -> dict:
    """Liveness probe — always returns 200 while the process is alive."""
    return {"status": "ok"}


@app.get("/readyz", status_code=200, tags=["health"])
async def readiness() -> dict:
    """Readiness probe — checks Qdrant connectivity."""
    try:
        qdrant.get_collections()
    except Exception as exc:
        log.error("qdrant_unreachable", error=str(exc))
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail=f"Qdrant unreachable: {exc}",
        )
    return {"status": "ready"}


# ── [Helpers] ─────────────────────────────────────────────────────────────────
def _chunk_text(text: str, chunk_size: int, overlap: int) -> List[str]:
    """Split text into fixed-size overlapping character chunks."""
    chunks: List[str] = []
    start = 0
    while start < len(text):
        end = start + chunk_size
        chunks.append(text[start:end].strip())
        start += chunk_size - overlap
    return [c for c in chunks if c]


async def _embed(texts: List[str]) -> List[List[float]]:
    """Call Ollama /api/embeddings for a list of text chunks."""
    async with httpx.AsyncClient(timeout=60.0) as client:
        embeddings: List[List[float]] = []
        for text in texts:
            resp = await client.post(
                f"{settings.llm_base_url}/api/embeddings",
                json={"model": settings.embedding_model, "prompt": text},
            )
            resp.raise_for_status()
            embeddings.append(resp.json()["embedding"])
    return embeddings


def _ensure_collection(vector_size: int) -> None:
    """Create Qdrant collection if it does not already exist."""
    existing = {c.name for c in qdrant.get_collections().collections}
    if settings.qdrant_collection_name not in existing:
        qdrant.create_collection(
            collection_name=settings.qdrant_collection_name,
            vectors_config=VectorParams(size=vector_size, distance=Distance.COSINE),
        )
        log.info("qdrant_collection_created", name=settings.qdrant_collection_name)


# ── [Ingest Endpoint] ─────────────────────────────────────────────────────────
@app.post("/ingest", status_code=200, tags=["rag"])
async def ingest(file: UploadFile = File(...)) -> dict:
    """
    Upload a PDF, extract text, embed chunks, and upsert into Qdrant.
    Also archives the original PDF in ADLS 'documents' container.
    Idempotent: existing chunks for the same document are overwritten.
    """
    if not file.filename or not file.filename.lower().endswith(".pdf"):
        raise HTTPException(status_code=400, detail="Only PDF files are accepted.")

    raw_bytes = await file.read()
    doc_id = hashlib.sha256(raw_bytes).hexdigest()[:16]

    log.info("ingest_start", filename=file.filename, doc_id=doc_id, size=len(raw_bytes))

    # ── 1. Extract text from PDF ───────────────────────────────────────────────
    text = ""
    with pdfplumber.open(io.BytesIO(raw_bytes)) as pdf:
        for page in pdf.pages:
            page_text = page.extract_text() or ""
            text += page_text + "\n"

    if not text.strip():
        raise HTTPException(status_code=422, detail="No extractable text found in PDF.")

    # ── 2. Chunk ───────────────────────────────────────────────────────────────
    chunks = _chunk_text(text, settings.chunk_size, settings.chunk_overlap)
    log.info("chunks_created", count=len(chunks), doc_id=doc_id)

    # ── 3. Embed ───────────────────────────────────────────────────────────────
    vectors = await _embed(chunks)

    # ── 4. Ensure Qdrant collection exists ────────────────────────────────────
    _ensure_collection(vector_size=len(vectors[0]))

    # ── 5. Upsert into Qdrant ─────────────────────────────────────────────────
    points = [
        PointStruct(
            id=str(uuid.uuid5(uuid.NAMESPACE_URL, f"{doc_id}-{i}")),
            vector=vectors[i],
            payload={
                "doc_id": doc_id,
                "filename": file.filename,
                "chunk_index": i,
                "text": chunks[i],
            },
        )
        for i in range(len(chunks))
    ]
    qdrant.upsert(collection_name=settings.qdrant_collection_name, points=points)
    log.info("qdrant_upsert_done", doc_id=doc_id, num_points=len(points))

    # ── 6. Archive PDF in ADLS ────────────────────────────────────────────────
    if settings.storage_account_name:
        try:
            blob_client = _get_blob_client()
            container = blob_client.get_container_client(
                settings.storage_container_documents
            )
            blob_name = f"{doc_id}/{file.filename}"
            container.upload_blob(name=blob_name, data=raw_bytes, overwrite=True)
            log.info("blob_uploaded", blob=blob_name)
        except Exception as exc:
            log.warning("blob_upload_failed", error=str(exc))
            # Non-fatal: embedding succeeded; storage failure is logged only.

    return {
        "doc_id": doc_id,
        "filename": file.filename,
        "chunks_indexed": len(chunks),
        "collection": settings.qdrant_collection_name,
    }


# ── [Query Endpoint] ──────────────────────────────────────────────────────────
class QueryRequest(BaseModel):
    question: str = Field(..., min_length=1, max_length=2000)
    top_k: int = Field(default=5, ge=1, le=20)
    collection: str | None = None


class QueryResponse(BaseModel):
    question: str
    answer: str
    sources: List[dict]


@app.post("/query", response_model=QueryResponse, tags=["rag"])
async def query(req: QueryRequest) -> QueryResponse:
    """
    Retrieve top-k relevant chunks from Qdrant, then generate an answer
    using the configured LLM (Ollama or vLLM-compatible endpoint).
    """
    collection = req.collection or settings.qdrant_collection_name

    # ── 1. Embed the question ─────────────────────────────────────────────────
    q_vectors = await _embed([req.question])
    q_vector = q_vectors[0]

    # ── 2. Retrieve from Qdrant ───────────────────────────────────────────────
    results: List[ScoredPoint] = qdrant.search(
        collection_name=collection,
        query_vector=q_vector,
        limit=req.top_k,
        with_payload=True,
    )

    if not results:
        return QueryResponse(
            question=req.question,
            answer="No relevant documents found. Please ingest some PDFs first.",
            sources=[],
        )

    context = "\n\n".join(
        f"[Source {i+1}] {r.payload.get('text', '')}"
        for i, r in enumerate(results)
    )
    sources = [
        {
            "filename": r.payload.get("filename"),
            "doc_id": r.payload.get("doc_id"),
            "chunk_index": r.payload.get("chunk_index"),
            "score": round(r.score, 4),
        }
        for r in results
    ]

    # ── 3. Generate answer via LLM ────────────────────────────────────────────
    prompt = (
        f"You are a helpful assistant. Answer the question based only on the provided context.\n\n"
        f"Context:\n{context}\n\n"
        f"Question: {req.question}\n\n"
        f"Answer:"
    )

    async with httpx.AsyncClient(timeout=120.0) as client:
        # Ollama-compatible /api/generate endpoint
        llm_resp = await client.post(
            f"{settings.llm_base_url}/api/generate",
            json={
                "model": settings.llm_model,
                "prompt": prompt,
                "stream": False,
            },
        )
        llm_resp.raise_for_status()
        answer = llm_resp.json().get("response", "").strip()

    log.info("query_done", question=req.question[:80], sources=len(sources))

    return QueryResponse(question=req.question, answer=answer, sources=sources)


# REFERENCES:
# - FastAPI docs:           https://fastapi.tiangolo.com/
# - Qdrant Python client:   https://python-client.qdrant.tech/
# - Ollama API:             https://github.com/ollama/ollama/blob/main/docs/api.md
# - pdfplumber:             https://github.com/jsvine/pdfplumber
# - Azure Identity:         https://learn.microsoft.com/python/api/azure-identity/
