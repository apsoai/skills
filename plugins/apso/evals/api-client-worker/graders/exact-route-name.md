---
type: regex
pattern: '[''"/]WebhookEvents\b'
match: contains
target: {source: file, path: src/worker.ts}
---
