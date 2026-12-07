# WebGL2 Instanced 3D Cubes

An instanced 3D cube grid demo compiled with [WasmPascal](https://wasmpascal.com/) using `uses WEB, WEBGL, GLMATH`.

It combines a perspective camera, directional lighting, backface culling, depth testing, an SVG data URL mipmapped texture, and column major `GLMATH` transforms batched into one `TGLCmdBuf.Flush` call per frame.
