# Apso Agent Reference

> Canonical reference for AI coding agents. All types, commands, and formats are derived from CLI source code.
> Last verified against: `packages/apso-cli/src/lib/types/` and `src/commands/`

---

## CLI Commands

### Project Lifecycle

```bash
apso init                              # Create new project or clone existing
apso init --name my-app --language typescript --skip-platform
apso generate                          # Generate code from .apsorc schema
apso generate --language typescript    # Specify language explicitly
apso generate --skip-format            # Skip prettier formatting
apso dev                               # Start local dev server (Docker Compose)
apso dev --build --detach              # Rebuild images, run in background
apso deploy                            # Deploy to Apso platform
apso deploy --yes --skip-migrate       # Skip confirmation and migration check
apso deploy --no-wait                  # Trigger without waiting for completion
```

### Schema Management

```bash
apso migrate generate --baseline deployed.apsorc   # TypeORM migration from the deployed schema (TypeScript)
apso migrate verify --baseline deployed.apsorc --migration <file> --seed seed.sql   # Run it on seeded rows, check data loss and drift
apso migrate --sql            # Print the DDL for the current .apsorc
apso schema validate          # Validate local .apsorc
apso schema validate --local  # Skip server-side validation
apso schema diff              # Diff local vs remote schema
apso schema push              # Push local schema to platform
apso schema pull              # Pull remote schema to local .apsorc
```

### Authentication and Linking

```bash
apso login                    # Authenticate with Apso platform
apso logout                   # Sign out
apso whoami                   # Display current user info
apso link                     # Link project to a platform service
apso unlink                   # Remove platform link
apso projects                 # List services in a workspace
apso status                   # Show service and build status
apso logs                     # View build logs
apso open                     # Open service dashboard in browser
apso config                   # View or modify CLI configuration
```

### Installation

```bash
# npm
npm install -g @apso/cli

# Homebrew
brew tap apsoai/tap && brew install apso
```

### Deprecated Commands (do not use)

| Old Command | Replacement |
|---|---|
| `apso server new` | `apso init` |
| `apso server scaffold` | `apso generate` |

---

## .apsorc File Format (Version 2)

The `.apsorc` file is a JSON file in the project root. The CLI finds it by searching upward from the current directory.

### Top-Level Structure

```json
{
  "version": 2,
  "rootFolder": "src",
  "apiType": "Rest",
  "language": "typescript",
  "entities": [],
  "relationships": [],
  "auth": {}
}
```

| Key | Type | Default | Description |
|-----|------|---------|-------------|
| `version` | `number` | `1` | Schema format version. Use `2`. |
| `rootFolder` | `string` | `"src"` | Source code root directory. |
| `apiType` | `"Rest" \| "Graphql"` | `"Rest"` | API type. GraphQL requires version 2. |
| `language` | `"typescript" \| "python" \| "go"` | _(prompt)_ | Target language. Can also pass via `--language` flag. |
| `entities` | `Entity[]` | `[]` | Array of entity definitions. |
| `relationships` | `Relationship[]` | `[]` | Array of relationship definitions (v2 only). |
| `auth` | `AuthConfig` | _(none)_ | Optional authentication configuration. |

---

## Entity Definition

```json
{
  "name": "Project",
  "created_at": true,
  "updated_at": true,
  "primaryKeyType": "serial",
  "scopeBy": "organizationId",
  "scopeOptions": {
    "bypassRoles": ["admin"]
  },
  "fields": [],
  "indexes": [],
  "uniques": []
}
```

| Key | Type | Default | Description |
|-----|------|---------|-------------|
| `name` | `string` | _(required)_ | Entity name in PascalCase. |
| `created_at` | `boolean` | `false` | Add `created_at` timestamp column. |
| `updated_at` | `boolean` | `false` | Add `updated_at` timestamp column. |
| `appendOnly` | `boolean` | `false` | Generate create and read operations only. Omit update and delete routes (`PATCH`, `PUT`, `DELETE`) and service methods. |
| `primaryKeyType` | `"serial" \| "uuid"` | `"serial"` | Primary key generation strategy. |
| `fields` | `Field[]` | `[]` | Array of field definitions. |
| `indexes` | `Index[]` | `[]` | Composite indexes. |
| `uniques` | `Unique[]` | `[]` | Composite unique constraints. |
| `scopeBy` | `string \| string[]` | _(none)_ | Multi-tenancy scope field(s). |
| `scopeOptions` | `ScopeOptions` | _(defaults)_ | Scope enforcement behavior. |
| `permissions` | `{ read?, create?, update?, delete?: string[] }` | _(none)_ | Roles allowed per operation. See `mcp-and-permissions.md`. |
| `mcp` | `true \| ("read" \| "create" \| "update" \| "delete")[]` | _(off)_ | Serve the entity's routes as MCP tools. See `mcp-and-permissions.md`. |

### Write-once entities

Set `appendOnly: true` for audit logs, signed records, and ledger entries. Keep `created_at` and omit `updated_at`. Keep `scopeBy` and the direct tenant column on each tenant-owned entity.

Run `apso schema validate` and `apso schema lint`. Lint accepts an append-only entity without `updated_at`. It warns if you set `"updated_at": true`. For SQL-level protection, give the runtime role read and insert privileges on the table. See [Create a write-once entity](https://docs.apso.ai/schema/entities#create-a-write-once-entity).

### ScopeBy

The `scopeBy` property enables automatic multi-tenant data isolation. When set, Apso generates guards that filter queries, verify access, and auto-inject scope values.

```json
// Single scope
"scopeBy": "organizationId"

// Multiple scopes
"scopeBy": ["organizationId", "projectId"]
```

Every value is a column on the entity itself. Don't write a nested path such as `task.organizationId`: give the child entity its own tenant column instead. For the full rules, see `tenant-scoping.md` in this directory.

### ScopeOptions

| Key | Type | Default | Description |
|-----|------|---------|-------------|
| `bypassRoles` | `string[]` | `[]` | Roles authorized to skip tenant scope on this entity. Generated routes still check operation permissions. |

`bypassRoles` is the only key `scopeOptions` takes. The keys that used to limit the scope to some operations, or to leave the tenant unset on create, were removed in `@apso/cli` 0.49.0, and `apso generate` and `apso schema validate` refuse a schema that sets them. The tenant on a write always comes from the caller, and the scope covers every operation.

---

## Field Definition

```json
{
  "name": "email",
  "type": "text",
  "length": 255,
  "nullable": false,
  "unique": true,
  "index": true,
  "is_email": true,
  "default": null
}
```

| Key | Type | Default | Description |
|-----|------|---------|-------------|
| `name` | `string` | _(required)_ | Field name in camelCase or snake_case. |
| `type` | `FieldType` | _(required)_ | Data type (see table below). |
| `nullable` | `boolean` | `false` | Allow NULL values. |
| `unique` | `boolean` | `false` | Unique constraint on this field. |
| `index` | `boolean` | `false` | Create index on this field. |
| `primary` | `boolean` | `false` | Mark as primary key. |
| `default` | `string \| null` | _(none)_ | Default value. |
| `length` | `number` | _(none)_ | Max length for text fields. |
| `precision` | `number` | _(none)_ | Total digits for decimal fields. |
| `scale` | `number` | _(none)_ | Decimal places for decimal fields. |
| `values` | `string[]` | _(none)_ | Allowed labels for an enum or allowed strings on a text field. |
| `min`, `max` | `number` | _(none)_ | Inclusive bounds on `integer`, `float`, `decimal`, and `numeric`. |
| `minLength`, `maxLength` | `integer` | _(none)_ | Length bounds on `text`, `varchar`, and `string`. |
| `checkName` | `string` | Generated | Name of the database check for a field with one or more shorthands. |

Field shorthands add database checks and validate create and update requests. Use a named entity `checks` entry for SQL rules that compare columns. Run `apso schema lint` to check column references. See [Add check constraints](https://docs.apso.ai/schema/entities#add-check-constraints).
| `is_email` | `boolean` | `false` | Email validation hint. |

### Field Types

| Type | Description | Relevant Options |
|------|-------------|-----------------|
| `text` | Unlimited-length string | |
| `varchar` | String with a length limit (255 unless set) | `length` |
| `integer` | Integer number | `default` |
| `float` | Floating point number | `default` |
| `decimal` | Fixed-precision decimal. Use for money. | `precision`, `scale` |
| `numeric` | Numeric (alias for decimal) | `precision`, `scale` |
| `boolean` | True/false | `default` |
| `date` | Calendar date, no time of day | `default` |
| `timestamptz` | Moment in time with time zone. Use for `*At` fields. | |
| `timestamp` | Date and time without time zone | |
| `uuid` | UUID value (not for the primary key; use `primaryKeyType`) | |
| `enum` | Enumerated values | `values` (required) |
| `json` | JSON column, stored as Postgres `jsonb` | |
| `json-plain` | JSON column, stored as Postgres `json` | |
| `array` | Postgres array (`text[]` unless `elementType` is set). Needs `@apso/cli` 0.48.0 or later; older versions refuse it, so use `json` for lists there. | `elementType` |

---

## Index Definition

```json
{
  "fields": ["organizationId", "status"],
  "unique": false
}
```

| Key | Type | Default | Description |
|-----|------|---------|-------------|
| `fields` | `string[]` | _(required)_ | Field names in the composite index. |
| `unique` | `boolean` | `false` | Whether this is a unique index. |

## Unique Constraint Definition

```json
{
  "fields": ["organizationId", "email"],
  "name": "UQ_org_email"
}
```

| Key | Type | Default | Description |
|-----|------|---------|-------------|
| `fields` | `string[]` | _(required)_ | Field names in the unique constraint. |
| `name` | `string` | _(auto)_ | Optional constraint name. |

---

## Relationship Definition (Version 2)

Relationships are defined in a separate top-level `relationships` array.

```json
{
  "from": "Project",
  "to": "Organization",
  "type": "ManyToOne",
  "to_name": "organization",
  "nullable": false,
  "index": true
}
```

| Key | Type | Default | Description |
|-----|------|---------|-------------|
| `from` | `string` | _(required)_ | Source entity name. |
| `to` | `string` | _(required)_ | Target entity name. |
| `type` | `RelationshipType` | _(required)_ | See relationship types below. |
| `to_name` | `string` | _(auto)_ | Property name on the source entity for the target. Used when multiple relationships exist to the same entity. |
| `nullable` | `boolean` | `false` | Whether the FK column allows NULL. |
| `bi_directional` | `boolean` | `true` for OneToMany/ManyToOne, `false` otherwise | Whether to generate inverse navigation. Self-references are always one-directional. |
| `cascadeDelete` | `boolean` | `false` | CASCADE on delete. |
| `cascadeInsert` | `boolean` | `false` | Create a child and a new parent in one REST request. Set it on the ManyToOne or its OneToMany inverse. |

Enable `cascadeInsert` only for callers authorized to create both records. The child route authorizes both inserts. Use an existing parent if that parent has tenant scope or permissions. See [Create a child and a new parent](https://docs.apso.ai/schema/relationships#create-a-child-and-a-new-parent-in-one-request).
| `index` | `boolean` | `false` | Index the FK column. |
| `joinTableName` | `string` | _(auto)_ | Custom join table name for ManyToMany. |
| `joinColumnName` | `string` | _(auto)_ | ManyToMany: custom FK column name in the join table. ManyToOne, OneToMany, OneToOne: the foreign key column's own name, such as `project_id`; the property stays `projectId`. TypeScript only for a foreign key. |
| `inverseJoinColumnName` | `string` | _(auto)_ | Custom inverse FK column name in join table. |

### Relationship Types

| Type | Description | FK Column |
|------|-------------|-----------|
| `OneToMany` | Parent has many children. | FK on the child (the `to` entity). |
| `ManyToOne` | Child belongs to parent. | FK on `from` entity pointing to `to` entity. |
| `OneToOne` | One-to-one link. | FK on `from` entity. |
| `ManyToMany` | Join table between two entities. | Auto-generated join table. |

### Relationship Patterns

**Declare each relationship once.** A `ManyToOne` and a `OneToMany` each generate the foreign key and the inverse property, so declaring `Project ManyToOne Organization` and also `Organization OneToMany Project` is redundant. When the two name the collection differently (a `to_name` on the `OneToMany`), Organization gets two collections for the same foreign key, and `apso schema validate` does not catch it. Declare the `ManyToOne` from the child, since it carries `nullable`, `index` and `cascadeDelete`.

**One-to-Many / Many-to-One (most common):**
```json
{
  "relationships": [
    {"from": "Project", "to": "Organization", "type": "ManyToOne", "index": true}
  ]
}
```

**Multiple relationships to same entity (use `to_name`):**
```json
{
  "relationships": [
    {"from": "Service", "to": "Stack", "type": "ManyToOne", "to_name": "networkStack", "nullable": true, "index": true},
    {"from": "Service", "to": "Stack", "type": "ManyToOne", "to_name": "databaseStack", "nullable": true, "index": true}
  ]
}
```

**Many-to-Many:**
```json
{
  "relationships": [
    { "from": "User", "to": "Role", "type": "ManyToMany", "bi_directional": true }
  ]
}
```

**Self-referencing:**
```json
{
  "relationships": [
    {"from": "Category", "to": "Category", "type": "ManyToOne", "to_name": "parent", "nullable": true, "index": true}
  ]
}
```

### Keys `apso import` Writes

`apso import` reads an existing Postgres database and writes `.apsorc` with the keys below, so the generated service builds the same tables: the same column names, constraint names, defaults and foreign key rules. Keep them when you edit an imported file. Removing one changes the database at the next `apso migrate`. A schema written from scratch rarely needs them.

| Key | On | Meaning |
|-----|----|---------|
| `primaryKeyName` | entity | Name of the primary key constraint. TypeScript only. |
| `primaryKeyType: "bigserial"` | entity | The id is a `bigint` with a sequence. The API sends and returns it as a string. |
| `primaryKeyDefault` | entity | SQL expression that fills a `uuid` id, such as `gen_random_uuid()`. `null` gives the column no default: every create request sends the `id`. |
| `timestampType` | entity | `timestamp` (default) or `timestamptz` for `created_at` and `updated_at`: one value, or `{ "created_at": ..., "updated_at": ... }`. |
| `timestampNullable`, `timestampDefault` | entity | Whether those columns accept NULL, and whether they have `DEFAULT now()`. One boolean, or one per column. |
| `checks` | entity | CHECK constraints: `{ "name"?, "expression", "validate"? }`. `validate: false` keeps one NOT VALID in migrations. |
| `sqlIndexes` | entity | Indexes whose column list is SQL: `{ "name", "columns", "unique"?, "where"? }`, such as `lower(email)`. TypeScript and Go. |
| `name`, `where` | index | The index name, and the condition of a partial index. |
| `foreignKeys` | entity | A second foreign key on a column a relationship already covers: `{ "name", "column", "to", "onDelete"?, "onUpdate"?, "deferrable"?, "validate"? }`. A constraint only, with no property. TypeScript only. |
| `default: { "sql": "<expression>" }` | field | A default the database computes, such as `now()`. |
| `enumName` | field | Name of the Postgres enum type of an `enum` field. Fields that share a name share the type and must list the same values. |
| `noDefault` | field | The column has no default. A boolean field otherwise defaults to `false`. |
| `generated` | field | SQL expression of a stored generated column. Requests cannot set the field. TypeScript only. |
| `foreignKeyName` | relationship | Name of the foreign key constraint. TypeScript only. |
| `onDelete`, `onUpdate` | relationship | `CASCADE`, `SET NULL`, `SET DEFAULT`, `RESTRICT` or `NO ACTION`. `cascadeDelete: true` is `onDelete: "CASCADE"`. `onUpdate` and `SET DEFAULT` are TypeScript only. |
| `deferrable` | relationship | `INITIALLY DEFERRED` or `INITIALLY IMMEDIATE`. TypeScript only. |
| `joinColumnDefault` | relationship | DEFAULT of the foreign key column, as a SQL expression. TypeScript only. |
| `validate` | relationship | `false` keeps the foreign key NOT VALID in migrations. TypeScript only. |
| `primary` | relationship | The foreign key column is the entity's primary key, or part of it. No `id` is generated. |

An entity whose key is not a single `id` is addressed by every key column in key order: a `RateLimit` keyed on `bucket` and `window_start` is read, updated and deleted at `/RateLimits/:bucket/:window_start`.

The import sets `"language": "typescript"`. `apso generate` refuses the TypeScript-only keys for Python and Go and names the key in the error. Imported entity names are the table names (`organizations`); keep them until `apso import data` has copied the rows, because the copy matches tables by name.

---

## Auth Configuration

Auth is optional. When configured, `apso generate` produces auth and scope guards in `src/autogen/guards/`.

### BetterAuth

`auth.url` is required: Better Auth's base URL, the app that runs Better Auth, ending in `/api/auth`. The generated service verifies the JWTs Better Auth issues, so turn on Better Auth's JWT plugin and send its token as `Authorization: Bearer`.

```json
{
  "auth": {
    "provider": "better-auth",
    "url": "https://app.example.com/api/auth",
    "sessionEntity": "session",
    "userEntity": "User",
    "accountUserEntity": "AccountUser",
    "organizationField": "organizationId",
    "roleField": "role"
  }
}
```

### JWT Providers (Auth0, Clerk, Cognito, any JWKS issuer)

```json
{
  "auth": {
    "provider": "auth0",
    "jwt": {
      "issuer": "https://your-tenant.auth0.com/",
      "audience": "https://api.yourapp.com"
    },
    "claims": {
      "workspaceId": "org_id",
      "roles": "https://yourapp.com/roles"
    }
  }
}
```

The service verifies each token's signature against the issuer's JWKS (`issuer` + `/.well-known/jwks.json` unless `jwt.jwksUri` is set), plus issuer, expiry, and `audience` when set. Needs `@apso/cli` 0.45.0 or later; older versions generated no check for these providers. Works in TypeScript, Go, and Python.

- `clerk`: no `audience` (Clerk tokens have no `aud`); defaults map `o.id` to `workspaceId` and `o.rol` to roles. Set `jwt.authorizedParties` to the frontend origins.
- `cognito`: set `audience` to the app client ID (checked against `client_id` on access tokens); groups map to roles.
- `jwt`: any other issuer with a JWKS (Supabase Auth, Firebase, Better Auth's JWT plugin with `"algorithms": ["EdDSA"]`, Okta, WorkOS). Set `jwksUri` from the provider's `/.well-known/openid-configuration`.
- Claim names match an exact key first (`https://yourapp.com/roles`), then a dotted path (`o.id`, `app_metadata.org_id`).
- `workspaceId` is the tenant that `scopeBy` filters on. TypeScript, Go and Python (CLI 0.46.0+) enforce `scopeBy` on the entity's own fields. Don't use nested paths such as `task.workspaceId`: Python and Go ignore them, and TypeScript through 0.46.0 doesn't apply them to list requests. Give each tenant-owned entity its own tenant column.

Supported providers: `better-auth`, `custom-db-session` (TypeScript only), `auth0`, `clerk`, `cognito`, `jwt` (TypeScript, Go, Python). The `auth` block is for user sign-in only. Do not use `"provider": "api-key"`: it is being removed (apsoai/cli#207).

### Role permissions and MCP tools

An entity can restrict operations to roles with `permissions`, and serve its routes to agents as MCP tools with `mcp`:

```json
{
  "name": "Invoice",
  "scopeBy": "organizationId",
  "permissions": { "read": ["owner", "billing"], "delete": ["owner"] },
  "mcp": ["read"]
}
```

Both need an `auth` block, a TypeScript service and an `@apso/cli` release later than 0.48.0. Read `mcp-and-permissions.md` in this folder before you write either key: it covers runtime grants, the checks the CLI enforces, `@McpTool` on hand-written routes and the rules for API keys.

---

## Generated Code Structure

Running `apso generate` produces files in `{rootFolder}/autogen/`:

```
src/
  autogen/                      # NEVER MODIFY - overwritten on every generate
    {EntityName}/
      {EntityName}.entity.ts    # TypeORM entity
      {EntityName}.service.ts   # CRUD service
      {EntityName}.controller.ts # REST controller
      {EntityName}.module.ts    # NestJS module
      dtos/
        {EntityName}.dto.ts     # Create/Update DTOs
    guards/                     # Generated when auth or scopeBy is configured
      auth.guard.ts
      scope.guard.ts
      guards.module.ts
      index.ts
    enums/                      # Enum type definitions
    index.ts                    # Root module tying everything together
  extensions/                   # Safe to modify - custom business logic
    {EntityName}/
      {EntityName}.service.ts
      {EntityName}.controller.ts
```

---

## Complete Working Example

A task management API with organizations, projects, and tasks:

```json
{
  "version": 2,
  "rootFolder": "src",
  "language": "typescript",
  "auth": {
    "provider": "better-auth",
    "url": "https://app.example.com/api/auth"
  },
  "entities": [
    {
      "name": "Organization",
      "created_at": true,
      "updated_at": true,
      "fields": [
        { "name": "name", "type": "text", "length": 100 },
        { "name": "slug", "type": "text", "length": 50, "unique": true },
        { "name": "billing_email", "type": "text", "length": 255, "is_email": true, "nullable": true }
      ]
    },
    {
      "name": "User",
      "created_at": true,
      "updated_at": true,
      "fields": [
        { "name": "email", "type": "text", "length": 255, "is_email": true },
        { "name": "fullName", "type": "text", "nullable": true },
        { "name": "role", "type": "enum", "values": ["admin", "member", "viewer"], "default": "member" },
        { "name": "status", "type": "enum", "values": ["active", "suspended", "pending"], "default": "pending" }
      ],
      "indexes": [
        { "fields": ["email"], "unique": true }
      ]
    },
    {
      "name": "Project",
      "created_at": true,
      "updated_at": true,
      "scopeBy": "organizationId",
      "fields": [
        { "name": "name", "type": "text", "length": 100 },
        { "name": "description", "type": "text", "nullable": true },
        { "name": "status", "type": "enum", "values": ["active", "archived", "completed"], "default": "active" }
      ],
      "indexes": [
        { "fields": ["organizationId", "name"], "unique": true }
      ]
    },
    {
      "name": "Task",
      "created_at": true,
      "updated_at": true,
      "scopeBy": "organizationId",
      "fields": [
        { "name": "title", "type": "text", "length": 200 },
        { "name": "description", "type": "text", "nullable": true },
        { "name": "status", "type": "enum", "values": ["todo", "in_progress", "done"], "default": "todo" },
        { "name": "priority", "type": "enum", "values": ["low", "medium", "high"], "default": "medium" },
        { "name": "due_date", "type": "date", "nullable": true },
        { "name": "organizationId", "type": "text", "length": 50 }
      ],
      "indexes": [
        { "fields": ["projectId", "status"] }
      ]
    }
  ],
  "relationships": [
    {"from": "User", "to": "Organization", "type": "ManyToOne", "index": true},
    {"from": "Project", "to": "Organization", "type": "ManyToOne", "index": true},
    {"from": "Task", "to": "Project", "type": "ManyToOne", "index": true},
    {"from": "Task", "to": "User", "type": "ManyToOne", "to_name": "assignee", "nullable": true, "index": true}
  ]
}
```

---

## End-to-End Workflow

### New Project (Offline)

```bash
apso init --name my-api --language typescript --skip-platform
cd my-api
# Edit .apsorc with your schema
apso generate
apso dev                    # Starts PostgreSQL + NestJS via Docker Compose
# API available at http://localhost:3001
# Swagger docs at http://localhost:3001/api/docs
```

### New Project (Platform-Linked)

```bash
apso login
apso init --name my-api --language typescript
cd my-api
# Edit .apsorc with your schema
apso generate
apso dev                    # Local development
apso deploy                 # Push to GitHub and deploy to Apso Cloud
apso status                 # Check deployment status
apso open                   # Open dashboard in browser
```

### Modify Existing Schema

```bash
# Edit .apsorc (add entities, fields, relationships)
apso generate               # Regenerate code
apso migrate generate --baseline deployed.apsorc   # TypeORM writes src/migrations/<ts>-SchemaUpdate-migration.ts
# Review and patch it, then verify on seeded rows (schema-migration skill)
apso migrate verify --baseline deployed.apsorc --migration src/migrations/<file> --seed seed.sql
apso deploy                 # Runs the committed migrations, then deploys
```

Once a service is deployed, the deploy only changes the database through committed migration files. TypeORM generates them, but its output drops data on type changes, fails on removed enum values, and builds a renamed entity as an empty table. See the `schema-migration` skill.

---

## Template Repositories

`apso init` clones from these templates:

| Language | Repository |
|----------|-----------|
| TypeScript | `https://github.com/apsoai/service-template.git` |
| Python | `https://github.com/apsoai/service-template-python.git` |
| Go | `https://github.com/apsoai/service-template-go.git` |

TypeScript is the primary and fully supported language. Python and Go are in development.
