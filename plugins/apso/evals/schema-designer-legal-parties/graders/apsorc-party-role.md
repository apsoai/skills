---
type: regex
# The roles of a party. An empty .apsorc fails.
pattern: '(?=[\s\S]*plaintiff)(?=[\s\S]*defendant)'
flags: i
match: contains
target: {source: file, path: .apsorc}
---
