# ── Stage 1: dependency install ───────────────────────────────────────────
FROM python:3.12-slim AS deps

WORKDIR /install

COPY requirements.txt .
RUN pip install --upgrade pip --quiet && \
    pip install --no-cache-dir --quiet -r requirements.txt

# ── Stage 2: lean runtime image ───────────────────────────────────────────
FROM python:3.12-slim

LABEL org.opencontainers.image.title="contpoc-app" \
      org.opencontainers.image.description="Azure Containerisation POC — Flask App" \
      org.opencontainers.image.version="1.0.0" \
      org.opencontainers.image.authors="contpoc"

WORKDIR /app

# Copy installed packages from the deps stage
COPY --from=deps /usr/local/lib/python3.12/site-packages /usr/local/lib/python3.12/site-packages
COPY --from=deps /usr/local/bin/gunicorn /usr/local/bin/gunicorn

COPY app.py .

# Environment defaults — overridden per-environment at runtime
ENV APP_NAME="contpoc-app" \
    APP_VERSION="1.0.0" \
    ENVIRONMENT="local" \
    PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1

EXPOSE 5000

# Run as a non-root user
RUN addgroup --system app && adduser --system --ingroup app --no-create-home app
USER app

# 2 workers × 2 threads — adequate for a POC node
CMD ["gunicorn", "--bind", "0.0.0.0:5000", "--workers", "2", "--threads", "2", \
     "--access-logfile", "-", "--error-logfile", "-", "app:app"]
