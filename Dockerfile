FROM python:3.11-slim

WORKDIR /app

# System dependencies for pdfplumber, chromadb, sentence-transformers
RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential \
    libpoppler-cpp-dev \
    poppler-utils \
    sqlite3 \
    curl \
    && rm -rf /var/lib/apt/lists/*

# Install Python dependencies first (layer caching)
COPY requirements.txt .
RUN pip install --no-cache-dir --upgrade pip && \
    pip install --no-cache-dir -r requirements.txt

# Pre-download embedding models into the image at build time.
# This avoids any HuggingFace downloads at container startup.
ARG HF_TOKEN
ENV HF_TOKEN=$HF_TOKEN

RUN python - <<'EOF'
import os
from sentence_transformers import SentenceTransformer

token = os.getenv("HF_TOKEN")
token_kwargs = {"token": token} if token and token.strip() else {}

# Primary embedding model (gated - requires valid HF_TOKEN if gated)
SentenceTransformer("google/embeddinggemma-300m", **token_kwargs)
# Backup / fallback embedding model (public)
SentenceTransformer("BAAI/bge-small-en-v1.5")
print("Both embedding models downloaded and cached.")
EOF

# Copy application source
COPY . .

# Ensure runtime directories exist (overridden by volume mounts in production)
RUN mkdir -p chroma_db logs data metadata

EXPOSE 8501

HEALTHCHECK --interval=30s --timeout=10s --start-period=60s --retries=3 \
    CMD curl --fail http://localhost:8501/_stcore/health || exit 1

CMD ["streamlit", "run", "app.py", \
     "--server.port=8501", \
     "--server.address=0.0.0.0", \
     "--server.headless=true", \
     "--server.fileWatcherType=none"]
