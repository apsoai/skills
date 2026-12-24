---
type: regex
# The link to the recipient. A link to the actor or sender alone does not count.
pattern: '\{(?=[^{}]*"from"\s*:\s*"Notification")(?=[^{}]*"to"\s*:\s*"User")(?![^{}]*"to_name"\s*:\s*"(?:actor|sender|createdBy|triggeredBy)")[^{}]*\}'
match: contains
target: {source: file, path: .apsorc}
---
