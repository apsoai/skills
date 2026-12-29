---
type: regex
pattern: 'from\s+[''"]@apso/sdk[''"]'
match: contains
target: {source: file, path: src/worker.ts}
---
