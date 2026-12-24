---
type: regex
# The history table has a tenant scope.
pattern: '"name"\s*:\s*"(?=[A-Z])\w*(?:Approval|Decision|Review)\w*"(?:(?!"name"\s*:\s*"[A-Z])[\s\S])*?"scopeBy"|"scopeBy"[^\[\]{}]*"name"\s*:\s*"(?=[A-Z])\w*(?:Approval|Decision|Review)\w*"'
match: contains
target: {source: file, path: .apsorc}
---
