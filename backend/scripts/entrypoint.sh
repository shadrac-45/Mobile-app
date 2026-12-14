#!/bin/sh
set -e

echo "[nova-api] Running Alembic migrations..."
alembic upgrade head

echo "[nova-api] Running idempotent demo seed..."
python -m scripts.seed

echo "[nova-api] Starting Uvicorn..."
exec uvicorn app.main:app --host "${API_HOST:-0.0.0.0}" --port "${API_PORT:-8000}"
