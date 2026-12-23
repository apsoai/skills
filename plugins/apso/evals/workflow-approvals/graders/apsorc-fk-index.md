---
type: regex
# An index entry on the foreign key, or "index": true on the link from the history table.
pattern: '"fields"\s*:\s*\[\s*(?:"\w+"\s*,\s*)*"expense\w*Id"|\{(?=[^{}]*"from"\s*:\s*"\w*(?:Approval|Decision|Review)\w*")(?=[^{}]*"to"\s*:\s*"Expense\w*")(?=[^{}]*"index"\s*:\s*true)[^{}]*\}'
match: contains
target: {source: file, path: .apsorc}
---
