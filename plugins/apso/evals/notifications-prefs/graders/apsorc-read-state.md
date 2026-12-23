---
type: regex
# A field in camelCase or snake_case.
pattern: '"name"\s*:\s*"(?:is_?[Rr]ead|read_?[Aa]t)"'
match: contains
target: {source: file, path: .apsorc}
---
