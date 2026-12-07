# WebGL2 Instanced SDF Quads

An instanced signed distance field rounded quad shower compiled with [WasmPascal](https://wasmpascal.com/) using `uses WEB, WEBGL`.

256 animated, rotating, radius morphing HSL quads are batched into a single `DrawElementsInstanced` call and one `TGLCmdBuf.Flush` call per frame.
