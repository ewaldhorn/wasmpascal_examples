# WebGL2 Stencil Operations

A WebGL2 stencil buffer demonstration compiled with [WasmPascal](https://wasmpascal.com/) using `uses WEB, WEBGL`.

It exercises `ClearStencil`, `StencilFunc`, `StencilOp`, and `StencilMask` through `TGLCmdBuf`, demonstrating `REPLACE` stamping, `INCR_WRAP` overlap counting, `NOTEQUAL` guarded `DECR_WRAP` carving, and `NOTEQUAL` reveal.
