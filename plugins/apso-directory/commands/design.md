---
description: "Design a validated Apso .apsorc Postgres schema and REST API model from plain-English requirements."
---

Use the `schema-designer` skill (and domain skills such as `multi-tenancy`, `auth-entities`, `billing-subscription`, `audit-trail`, or `workflow-state` where relevant) to design a complete, production-ready `.apsorc` schema for the user's request:

$ARGUMENTS

Follow this workflow:
1. Clarify the core domain entities, tenant boundary (single-tenant vs. organization/workspace multi-tenant), and target language (`typescript`, `python`, or `go`) if not stated.
2. Read `${CLAUDE_PLUGIN_ROOT}/references/schema-design-quick.md` and apply Apso's naming, relationship, indexing, and API-level `scopeBy` rules.
3. Produce a clean `.apsorc` with explicit foreign-key indexes, unique constraints, timestamps, and tenant isolation on every tenant-owned entity.
4. Summarize the entities, relationships, tenant scope, and next steps to validate and generate the API with the Apso CLI.
