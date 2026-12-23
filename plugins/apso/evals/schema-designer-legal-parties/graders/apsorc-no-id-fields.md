---
type: regex
# Hand-written foreign keys. Business identifiers like taxId are allowed,
# and so is a plain tenant column (references/tenant-scoping.md, rule 5).
pattern: '"name"\s*:\s*"(?!(?:organizationId|workspaceId|tenantId)")(?![^"]*(?:[Tt]ax|TAX|[Vv]at|[Ee]xternal|[Ss]tripe))\w+(_id|Id)"'
match: not_contains
target: {source: file, path: .apsorc}
---
