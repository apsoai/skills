---
type: regex
target: {source: file, path: integration.md}
pattern: '(?=[\s\S]*@apso/sdk)(?=[\s\S]*WebhookEvents)(?=[\s\S]*findMany)(?=[\s\S]*findOne)(?=[\s\S]*\.create\()(?=[\s\S]*\.update\()(?=[\s\S]*\.remove\()(?=[\s\S]*\.limit\(10\))(?=[\s\S]*\.offset\(20\))(?=[\s\S]*pending)[\s\S]*'
match: contains
---
