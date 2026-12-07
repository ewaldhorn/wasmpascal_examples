# WebGL2 Basic Triangle

A minimal WebGL2 demo compiled with [WasmPascal](https://wasmpascal.com/) using `uses WEB, WEBGL`.

It renders the classic rotating RGB vertex colored triangle and batches `Clear`, shader binding, uniform updates, and draw calls into one `TGLCmdBuf.Flush` call per frame.
