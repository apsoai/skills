---
type: regex
# A field in camelCase or snake_case.
pattern: '"name"\s*:\s*"stripe_?[Ss]ubscription_?[Ii]d"'
match: contains
target: {source: file, path: .apsorc}
---
