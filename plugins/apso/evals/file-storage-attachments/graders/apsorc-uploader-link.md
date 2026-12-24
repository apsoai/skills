---
type: regex
# The link to the uploader. One link to User is clear without a to_name.
pattern: '\{(?=[^{}]*"from"\s*:\s*"(?:(?:[A-Z]\w*)?(?:Attachment|File)s?)")(?=[^{}]*"to"\s*:\s*"User")[^{}]*\}'
match: contains
target: {source: file, path: .apsorc}
---
