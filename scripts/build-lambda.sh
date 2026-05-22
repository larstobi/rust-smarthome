#!/usr/bin/env bash
# Build a Lambda function and package it as bootstrap.zip
# Usage: ./scripts/build-lambda.sh temperature-ingest
set -euo pipefail

LAMBDA=${1:?Usage: $0 <lambda-name>}
TARGET="x86_64-unknown-linux-musl"
OUT_DIR="target/lambda/${LAMBDA}"

echo "==> Building ${LAMBDA} for ${TARGET}..."
cargo build \
  --release \
  --target "${TARGET}" \
  --bin bootstrap \
  -p "${LAMBDA}"

echo "==> Packaging..."
mkdir -p "${OUT_DIR}"
cp "target/${TARGET}/release/bootstrap" "${OUT_DIR}/bootstrap"
zip -j "${OUT_DIR}/bootstrap.zip" "${OUT_DIR}/bootstrap"

echo "==> Done: ${OUT_DIR}/bootstrap.zip"
