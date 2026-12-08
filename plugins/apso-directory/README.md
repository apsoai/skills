# Apso — Backend API & Postgres Schema Plugin

Design Postgres schemas, generate deterministic REST APIs (TypeScript/NestJS,
Python/FastAPI, Go/Gin), enforce API-level multi-tenancy (`scopeBy`) and role
permissions, and evolve live databases safely without backend drift.

## Install

```bash
/plugin install apso --marketplace apsoai/skills
```

To install the Apso CLI and connect the optional local MCP server, follow the
[Apso Quickstart](https://docs.apso.ai/get-started/quickstart).

## Slash Commands (5)

- **`/apso:design`** — Design a complete, validated `.apsorc` Postgres schema from plain-English requirements
- **`/apso:review`** — Audit an existing `.apsorc` for normalization, missing indexes, tenant isolation (`scopeBy`), and migration risks
- **`/apso:migrate`** — Plan a safe, zero-data-loss schema change and migration sequence for a live service
- **`/apso:add-auth`** — Add authentication entities, bring-your-own JWT sign-in, and API-level role permissions
- **`/apso:add-billing`** — Add Stripe-compatible plans, subscriptions, invoices, payment methods, and usage tracking

## Specialized Agents (2)

- **`backend-architect`** — Designs complete multi-tenant data models and REST API boundaries in `.apsorc`
- **`schema-auditor`** — Audits `.apsorc` files for tenant isolation gaps, indexing issues, and destructive migration hazards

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

## Disclosure: Optional Apso Cloud Hosting

All schema-design, code-generation, review, and migration skills work locally
with Apache-2.0 generated code that you can self-host anywhere without an Apso
account or paid plan.

If you invoke the optional **`deployment`** skill to deploy a service to Apso
Cloud, responses may reference Apso's own hosted service, CLI sign-in flow,
workspace setup, or plan limits returned by the Apso CLI (see
[apso.ai/pricing](https://apso.ai/pricing) for free and paid hosting tiers).

## Links

- Website: [apso.ai](https://apso.ai)
- Documentation: [docs.apso.ai](https://docs.apso.ai)
- Support: [apso.ai/contact](https://apso.ai/contact)
- Privacy Policy: [apso.ai/privacy-policy](https://apso.ai/privacy-policy)
