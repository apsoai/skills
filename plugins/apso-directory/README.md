# Apso — Claude Plugin

Database schema design patterns, REST API generation, and backend deployment
guidance for Apso. Describe what your application manages and get a validated
`.apsorc` schema and production-ready REST API structure.

## Install

```bash
/plugin install apso --marketplace apsoai/skills
```

To install the Apso CLI and connect the optional local MCP server, follow the
quickstart guide at https://docs.apso.ai/get-started/quickstart.

## Included Skills (18)

### Schema Design
- **schema-designer** — Design a database schema from application requirements
- **schema-review** — Audit an existing schema for normalization, indexing, and scale
- **schema-migration** — Evolve the schema of a deployed service without losing data
- **multi-tenancy** — Add organization-scoped tenant isolation (`scopeBy`)
- **auth-entities** — Authentication entities (users, sessions, roles, permissions)
- **audit-trail** — Track who created, updated, or deleted records
- **soft-delete** — Soft delete and data retention patterns
- **hierarchical-data** — Tree structures (categories, folders, org charts)
- **billing-subscription** — Stripe-compatible billing and subscription schemas
- **notification-system** — In-app notifications and delivery preferences
- **file-storage** — File upload and media reference schemas
- **workflow-state** — State machines, approval chains, and pipeline stages
- **tagging-taxonomy** — Flat tags, hierarchical categories, and taxonomies
- **domain-events** — Transactional outbox and reliable event emission patterns

### API Building
- **api-builder** — Generate a production-ready REST API from a schema
- **auth-setup** — Add authentication and multi-tenancy to an API
- **custom-endpoints** — Add custom controllers, reporting SQL, and `@McpTool` routes
- **deployment** — Deploy and manage production services
