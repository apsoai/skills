---
type: regex
# Skip nested field and index objects. Check all keys on the same log entity.
pattern: '\{(?=(?:[^{}]|\{[^{}]*\})*"name"\s*:\s*"(?:ActivityLog|AuditLog)")(?=(?:[^{}]|\{[^{}]*\})*"appendOnly"\s*:\s*true)(?=(?:[^{}]|\{[^{}]*\})*"created_at"\s*:\s*true)(?!(?:[^{}]|\{[^{}]*\})*"updated_at"\s*:)'
match: contains
target: {source: file, path: .apsorc}
---
