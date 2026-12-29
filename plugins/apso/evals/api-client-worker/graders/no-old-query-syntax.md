---
type: regex
# Forms that a generated service answers with 400 or 404.
pattern: '[?&]page=|[?&]sort=|status=pending|webhook-events'
match: not_contains
target: {source: file, path: src/worker.ts}
---
