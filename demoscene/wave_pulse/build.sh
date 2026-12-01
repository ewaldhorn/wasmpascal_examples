mkdir -p dist
cp ../../docs/pascaldom.js dist/
cp ../../docs/standalone/runtime-core.js dist/
cp ../../docs/standalone/runtime-pascaldom.js dist/
cp web/index.html dist/
node ../../tools/wpcompile.mjs wave_pulse.pas -o dist/wave_pulse.wasm
