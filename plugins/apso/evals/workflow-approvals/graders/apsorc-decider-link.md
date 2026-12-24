---
type: regex
# The link to the person who decided. One link to User is clear without a to_name.
pattern: '\{(?=[^{}]*"from"\s*:\s*"\w*(?:Approval|Decision|Review)\w*")(?=[^{}]*"to"\s*:\s*"User")[^{}]*\}'
match: contains
target: {source: file, path: .apsorc}
---
