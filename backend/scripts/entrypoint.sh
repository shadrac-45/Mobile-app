#!/bin/sh
set -eu

echo "[nova-api] Applying Alembic migrations as owner role..."
alembic upgrade head

echo "[nova-api] Starting Uvicorn as app role..."
exec uvicorn app.main:app --host "${API_HOST:-0.0.0.0}" --port "${API_PORT:-8000}" --workers "${UVICORN_WORKERS:-2}"
