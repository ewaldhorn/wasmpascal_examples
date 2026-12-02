#!/usr/bin/env bash
# Build Camera Night Vision into dist/.
#
# The camera needs a secure context, so serve the result over http://localhost
# (or https). Opening index.html from file:// will not give you a camera.
set -euo pipefail
cd "$(dirname "$0")"

mkdir -p dist

cp ../../docs/pascaldom.js dist/
cp ../../docs/standalone/runtime-core.js dist/
cp ../../docs/standalone/runtime-pascaldom.js dist/
cp web/index.html dist/

node ../../tools/wpcompile.mjs camera_vision.pas -o dist/camera_vision.wasm

echo "Built dist/camera_vision.wasm"
echo "Run: python3 -m http.server 8000 -d dist"
echo "Then open http://localhost:8000/ and allow camera access."
