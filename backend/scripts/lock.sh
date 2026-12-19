#!/bin/sh
# Regenerate hash-pinned lock files inside the same Python image used at runtime,
# so resolution matches the Linux containers and CI.
#
# Usage (from the repository root):
#   docker run --rm -v "$PWD:/repo" -w /repo \
#     python:3.12-slim@sha256:5b5fe805d367f8f5a359ded6ab2652b7f9a206453ee6ee789c0045ba6ec15016 \
#     sh backend/scripts/lock.sh
set -eu

pip install --quiet --root-user-action=ignore pip-tools==7.7.0

cd /repo/backend
pip-compile --quiet --generate-hashes --allow-unsafe --strip-extras \
  --output-file requirements.lock requirements.in
pip-compile --quiet --generate-hashes --allow-unsafe --strip-extras \
  --output-file requirements-dev.lock requirements-dev.in

cd /repo/simulator
pip-compile --quiet --generate-hashes --allow-unsafe --strip-extras \
  --output-file requirements.lock requirements.in

echo "Lock files regenerated."
