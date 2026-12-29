---
type: regex
target: {source: file, path: integration.md}
pattern: '(?=[\s\S]*APSO_SERVICE_TOKEN_JWKS_URL)(?=[\s\S]*x-api-key)(?=[\s\S]*[Aa]uthenticat)(?=[\s\S]*[Aa]uthoriz)(?=[\s\S]*[Tt]enant)(?=[\s\S]*\/WebhookEvents\?decision=eq\.pending&limit=10&offset=20)[\s\S]*'
match: contains
---
