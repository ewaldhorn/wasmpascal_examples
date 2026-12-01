# Editor shortcuts & toolbar

> Part of the WasmPascal in-browser **Pascal quick reference** (the `?` help overlay). Source: `webpascal/index.html`.

- **Native Pascal highlighting & inline diagnostics**: keywords, built in types (`Integer`, `Cardinal`, `Int64`, `QWord`, `String`), builtins, `{$directives}`, `$hex` / `%bin` numbers, TP7 strings, comments, and operators highlight live; errors and warnings get inline underlines with hover messages and clickable diagnostic links (including cross file unit jumps).
- **Autocomplete (`Ctrl+Space`)**: suggests Pascal keywords, builtins with parameter hints, types, project symbols, variables, and `WEB` / `Crt` / `Classes` members (typing `web.` triggers method completion automatically).
- **File tabs & per file history**: click a tab above the editor to switch units with one click (double click a unit tab to rename it, click `+` to add a unit, or `×` to remove one). Each file keeps its own undo stack, cursor, and scroll position.
- `Ctrl/Cmd+P`: Quick Open any file in the project (prefix `:line` or `@symbol`).
- `Ctrl/Cmd+Shift+O` (or `@` on the tab bar): Go to Symbol (procedures, functions, types, constants).
- `Ctrl/Cmd+Shift+F` (or `Find` on the tab bar): Find across all project files.
- `Ctrl/Cmd+G` (or click `Ln x, Col y`): Go to Line (`line` or `line:col`).
- `F12` (or `Ctrl/Cmd+Click`): jump to a `uses` unit or symbol declaration.
- **Code folding**: click gutter arrows or press `Ctrl/Cmd+Shift+[` / `]` to collapse and expand Pascal blocks and multi line comments.
- `Tab`: indent / smart indent; `Shift+Tab`: unindent.
- `Ctrl/Cmd+Enter`: Run.
- `F8` / `Shift+F8`: jump to next / previous diagnostic across project files.
- `Ctrl/Cmd+/`: toggle `//` line comments across single or multi line selections.
- `Alt+Z` (or `Wrap:` in the status bar): toggle word wrap.
- `Shift+Alt+Down` / `Shift+Alt+Up`: duplicate the current line or selected lines.
- `Ctrl/Cmd+F` / `Ctrl/Cmd+H`: find and replace; selecting an identifier highlights matching occurrences in view.
- `Ctrl/Cmd+X`: cut the current line (when nothing is selected) or the selection.
- `Ctrl/Cmd+Z`: undo; `Ctrl/Cmd+Shift+Z` (or `Ctrl/Cmd+Y`): redo.
- `(` `[` `{` `'` `"`: auto close brackets and quotes (wrap selection, skip over closing char, Backspace deletes empty pair).
- `A`: cycle editor font size; `Clear` (output panel): clear the console output.
- `Help…` menu / `F1`: this reference; `Esc`: close.
- Toolbar: `Run`, `Stop`, `Download…` (compiled `.wasm` / project `.zip` / standalone app `.zip` or `.html`), `Upload files`, `A` (cycle editor font size), `Help…` (quick reference / lessons), `Examples…`, `Rename project`, file dropdown, `Files…` (`+ File` / `Rename file` / `Set as root` / `− File`).
- **Standalone apps**: the `Download…` standalone `.zip` is a ready to host folder whose runner page loads the compiled `.wasm` file over HTTP (opening `index.html` from `file://` shows a "serve this folder over HTTP" error). The single file `.html` has everything inlined and opens straight from disk.
