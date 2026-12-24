---
type: regex
# The link to the actor. One link to User is clear without a to_name.
pattern: '\{(?=[^{}]*"from"\s*:\s*"(?:ActivityLog|AuditLog)")(?=[^{}]*"to"\s*:\s*"User")[^{}]*\}'
match: contains
target: {source: file, path: .apsorc}
---
