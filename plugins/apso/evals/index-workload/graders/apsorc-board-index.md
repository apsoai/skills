---
type: regex
# Query 1. The .apsorc of the prompt has no such index, so an unchanged file fails.
pattern: '"fields"\s*:\s*\[(?=[^\]]*"projectId")(?=[^\]]*"status")[^\]]*"dueDate"'
match: contains
target: {source: file, path: .apsorc}
---
