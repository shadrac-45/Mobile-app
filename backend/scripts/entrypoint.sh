#!/bin/sh
set -eu

echo "[ember-api] Applying Alembic migrations as owner role..."
alembic upgrade head

if [ "${APP_ENV:-development}" != "production" ]; then
  echo "[ember-api] Ensuring idempotent demo seed data (non-production)..."
  python -m scripts.seed
fi

echo "[ember-api] Starting Uvicorn as least-privilege app role..."
exec uvicorn app.main:app \
  --host "${API_HOST:-0.0.0.0}" \
  --port "${API_PORT:-8000}" \
  --workers "${UVICORN_WORKERS:-2}" \
  --timeout-keep-alive "${UVICORN_KEEP_ALIVE_SECONDS:-30}" \
  --timeout-graceful-shutdown "${UVICORN_GRACEFUL_SHUTDOWN_SECONDS:-15}"
