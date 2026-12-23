---
type: regex
# A history table. Its name can be Approval, Decision or Review.
pattern: '"name"\s*:\s*"(?=[A-Z])\w*(?:Approval|Decision|Review)\w*"'
match: contains
target: {source: file, path: .apsorc}
---
