---
description: "Audit an existing Apso .apsorc schema for normalization, indexing, API-level tenant isolation, and scale."
---

Use the `schema-review` skill to audit the `.apsorc` schema in the current project (or the path/content specified below):

$ARGUMENTS

Check and report findings grouped by severity (Critical, High, Medium, Suggestions):
1. **Tenant isolation (`scopeBy`):** Verify every tenant-owned entity (including child tables) has its own tenant column and API-level `scopeBy` rule rather than nested paths.
2. **Indexing & constraints:** Flag unindexed foreign keys, missing composite unique constraints, and hot query paths.
3. **Normalization & types:** Flag duplicate data, weak stringly-typed enums, float money columns, and missing timestamps.
4. **Concrete fixes:** Provide exact `.apsorc` edits for every finding.
