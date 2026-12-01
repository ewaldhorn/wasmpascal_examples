# Operators & precedence

> Part of the WasmPascal in-browser **Pascal quick reference** (the `?` help overlay). Source: `webpascal/index.html`.

- `not`, unary `-`
- `*` `/` `div` `mod` `and`
- `+` `-` `or` `xor`
- `=` `<>` `<` `>` `<=` `>=` `in`

Unsigned `div` and `mod` stay unsigned whenever either operand is `Cardinal` or `QWord` (including with literals). Relational comparisons (`<`, `<=`, `>`, `>=`) are unsigned when both operands are `Cardinal` (e.g. `c > Cardinal(1)`) or when either operand is `QWord`.

Set operators (both operands `set of`): `+` union, `-` difference, `*` intersection; `=` `<>` equality; `<=` `>=` subset/superset; `x in s` membership.
