# WebGL2 Batched SDF Cards

Batched signed distance field UI cards compiled with [WasmPascal](https://wasmpascal.com/) using `uses WEB, WEBGL`.

It renders directional drop shadows, a Canvas2D native glyph atlas, and per instance scroll viewport clipping in a single `DrawElementsInstanced` call and one `TGLCmdBuf.Flush` call per frame.
