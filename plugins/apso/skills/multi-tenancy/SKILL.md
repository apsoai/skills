---
name: multi-tenancy
category: data
description: Add multi-tenant data isolation to a schema and extension code. Configures scopeBy to automatically filter queries by organization, workspace, or team, and documents @Scoped, @ScopeWhere, ScopedRepository, and .unscoped() rules for custom routes and extension queries. Triggers on "add multi-tenancy", "tenant isolation", "scope by organization", "data isolation", "@Scoped", "ScopedRepository".
---

# Multi-Tenancy Patterns

Add automatic tenant data isolation to your schema. When enabled, every query is filtered by the tenant identifier, every create injects the tenant value, and cross-tenant access is blocked.

## How It Works

Add `scopeBy` to any entity that should be tenant-isolated:

```json
{
  "name": "Project",
  "scopeBy": "organizationId",
  "fields": [...]
}
```

This generates:
- A `ScopeGuard` that intercepts every request
- Automatic query filtering (GET only returns tenant's data)
- Automatic injection on create (POST sets organizationId from auth context)
- Access verification on update/delete (can't modify another tenant's data)

**Before you write any `scopeBy`, read `${CLAUDE_PLUGIN_ROOT}/references/tenant-scoping.md` and follow every rule in it.** In short: scope every entity that holds tenant data, including children such as comments and line items; scope by a tenant column on the entity itself; never write a nested path such as `task.organizationId`. Run its checklist before you print the final `.apsorc`.

## Patterns

### Pattern 1: Organization-Scoped (Most Common)

Every business entity belongs to an organization. Users see only their org's data.

```json
{
  "entities": [
    {
      "name": "Organization",
      "created_at": true,
      "updated_at": true,
      "fields": [
        { "name": "name", "type": "text", "length": 100 },
        { "name": "slug", "type": "text", "length": 50, "unique": true }
      ]
    },
    {
      "name": "Project",
      "scopeBy": "organizationId",
      "created_at": true,
      "updated_at": true,
      "fields": [
        { "name": "name", "type": "text", "length": 100 }
      ]
    },
    {
      "name": "Task",
      "scopeBy": "organizationId",
      "created_at": true,
      "updated_at": true,
      "fields": [
        { "name": "title", "type": "text", "length": 200 },
        { "name": "organizationId", "type": "text", "length": 50 }
      ]
    }
  ]
}
```

**When to use:** SaaS apps where each customer (organization) has isolated data.

### Pattern 2: Workspace-Scoped

Users can belong to multiple workspaces. Data is isolated per workspace, not per organization.

```json
{
  "entities": [
    {
      "name": "Workspace",
      "created_at": true,
      "updated_at": true,
      "fields": [
        { "name": "name", "type": "text", "length": 100 },
        { "name": "slug", "type": "text", "length": 50 }
      ]
    },
    {
      "name": "WorkspaceMember",
      "fields": [
        { "name": "role", "type": "enum", "values": ["owner", "admin", "member", "viewer"], "default": "member" }
      ]
    },
    {
      "name": "Document",
      "scopeBy": "workspaceId",
      "created_at": true,
      "updated_at": true,
      "fields": [
        { "name": "title", "type": "text", "length": 200 },
        { "name": "content", "type": "json-plain", "nullable": true }
      ]
    }
  ],
  "relationships": [
    {"from": "WorkspaceMember", "to": "Workspace", "type": "ManyToOne", "index": true},
    {"from": "WorkspaceMember", "to": "User", "type": "ManyToOne", "index": true},
    {"from": "Document", "to": "Workspace", "type": "ManyToOne", "index": true}
  ]
}
```

**When to use:** Collaboration tools where users switch between workspaces (Slack, Notion, Linear).

### Pattern 3: Multi-Level Scope

Data is scoped by both organization and a sub-level (project, team, department).

```json
{
  "name": "Task",
  "scopeBy": ["organizationId", "projectId"],
  "fields": [
    { "name": "title", "type": "text", "length": 200 },
    { "name": "organizationId", "type": "text", "length": 50 }
  ]
}
```

**When to use:** When you need two levels of isolation (e.g., org-level billing but project-level data access).

### Pattern 4: Child Entities

A child entity, such as a comment on a task, gets its own tenant column and scopes by it directly. Don't scope it through its parent.

```json
{
  "entities": [
    { "name": "Comment", "scopeBy": "organizationId", "fields": [{ "name": "body", "type": "text" }] }
  ],
  "relationships": [
    { "from": "Comment", "to": "Organization", "type": "ManyToOne", "index": true },
    { "from": "Task", "to": "Comment", "type": "OneToMany" }
  ]
}
```

The copied `organizationId` is intentional. A nested path such as `"scopeBy": "task.organizationId"` isn't enforced in Python or Go, and in TypeScript through `@apso/cli` 0.46.0 it doesn't filter list requests, so every tenant sees every comment.

**When to use:** Comments on tasks, line items on orders, reactions on messages, attachments on documents.

## Scope Options

The scope covers every operation, and the tenant on a write always comes from the caller. There is one option:

| Option | Default | Description |
|--------|---------|-------------|
| `bypassRoles` | `[]` | Roles authorized to skip tenant scope on this entity. On `@apso/cli` 2.0.0 or later, service callers (`x-api-key`) and roles in `bypassRoles` skip tenant checks on generated routes and scoped extension helpers (generated routes still check operation permissions). On older CLI versions (before 2.0.0), a TypeScript service with auth still filtered direct scope fields for every role. |

### Common Configurations

**Admin access across tenants:** on `@apso/cli` 2.0.0 or later, list only roles authorized for every tenant's rows on this entity, set those roles through the auth provider, and keep operation permissions strict for each role. On older CLI versions (before 2.0.0), do not rely on `bypassRoles` in a TypeScript service with auth; build support views as a separate endpoint or service instead.

**No other options**: `bypassRoles` is the only key `scopeOptions` takes. The keys that limited the scope to some operations or left the tenant unset on create were removed in `@apso/cli` 0.49.0, and `apso schema validate` fails a schema that sets them.

## Scoping Custom Routes and Extension Queries

Generated CRUD routes enforce `scopeBy` automatically, but hand-written routes and services under `src/extensions/` do not unless you opt into the generated scope helpers.

### Prerequisites and CLI Version

- These helpers (`@Scoped`, `@ScopeWhere`, `<Entity>ScopedRepository`, Python `scoped`/`ScopedQuery`, Go `handlers.Scoped`/`<Entity>ScopedRepository`) require `@apso/cli` 2.0.0 or later.
- Before importing them, check the project's CLI version with `apso --version`, upgrade to `@apso/cli` 2.0.0 or later, and run `apso generate` to regenerate `autogen/`. Previously generated `autogen/` folders do not contain the scoped extension helpers.
- Before upgrading, inspect existing `bypassRoles` entries in `.apsorc`. On `@apso/cli` 2.0.0 or later, those roles gain cross-tenant access after regeneration (whereas older TypeScript services with auth still filtered direct scope fields for every role), so add tests confirming the intended access policy.
- Note that the plugin's existing `^1.4` fallback pins (`.mcp.json`, `hooks/check-cli.sh`, and `schema validate` fallbacks) do not resolve 2.0.0. Run `npx -y @apso/cli@^2.0` when generating or regenerating scoped extensions.

### Custom Routes (`@Scoped` and `@ScopeWhere`)

Add `@Scoped('<Entity>')` to any custom TypeScript controller class or handler in `src/extensions/` that touches a tenant-owned entity. A handler decorator overrides the class decorator.

- **Key parameter mapping:** pass `{ key: { param: 'col' } }` when route parameter names differ from the entity's primary key columns, for example `@Scoped('Project', { key: { projectId: 'id' } })`. The map must cover the full primary key, each column once; invalid maps throw at class definition time.
- **Startup validation:** an unknown entity, an unscoped entity, or an entity with empty `scopeBy` throws when the controller class is defined (`@Scoped('<entity>'): <entity> is not a tenant-scoped entity`).
- **Missing key parameters:** if a request hits a route whose params do not name the full entity key, `@Scoped` returns 403 (`The route does not name the key of <Entity>`).
- **What `@Scoped` checks (and does not):** `@Scoped` checks tenant scope only, not entity permissions (`@Permission`) or relation loads, and it does not filter queries executed inside the handler. Apply `@Permission(...)` separately when enforcing operation permissions.
- **Scope every query with `<Entity>ScopedRepository` or `@ScopeWhere()`:** every query in a decorated handler must use either `<Entity>ScopedRepository` or an explicitly applied `@ScopeWhere()` clause. You only need `@ScopeWhere()` on raw repository or raw SQL queries for the decorated entity, including single-row reads by key. Using `@ScopeWhere()` on a route without `@Scoped` returns 500 (`@ScopeWhere() is used on a route without @Scoped()`).
- **Never trust caller-supplied tenant IDs:** never read the tenant ID from the request body or query parameters. Always derive tenant scope from verified auth context via `@ScopeWhere()` or `<Entity>ScopedRepository`.

### Extension Queries (`<Entity>ScopedRepository`)

Do not inject a raw TypeORM `Repository<T>` for tenant-owned entities in `src/extensions/`. Instead, inject `<Entity>ScopedRepository` from `autogen/guards`. It is exported by `GuardsModule` for every entity with `scopeBy`; import `GuardsModule` explicitly in your extension module when `"guards": false` is set in `.apsorc`.

TypeScript `<Entity>ScopedRepository` behavior:

- `find(options?)`: applies the caller's tenant filter to the root entity.
- `findOne(options)`: requires `where` (throws without it) and applies the root tenant filter.
- `count(options?)`: counts only rows matching the root tenant filter.
- `save(row)`: fills direct tenant fields from the caller, rejects relation objects with 400 (pass foreign keys instead), throws 403 if a supplied tenant field differs from the caller, and verifies nested scopes and existing-key collisions inside a `SERIALIZABLE` transaction (returning 403 for an out-of-scope existing row and 409 for a duplicate append-only key).
- `update(where, changes)`: applies the caller's scope, rejects relation objects, forbids changing primary keys or tenant fields (403), and refuses append-only entities (403).
- `delete(where)`: applies the caller's scope and refuses append-only entities (403).

Limits and runtime behavior:

- **Unavailable methods:** `ScopedRepository` does **not** expose `create()`, `query()`, or `createQueryBuilder()`. Do not swap `Repository<T>` for `<Entity>ScopedRepository` in code that calls those methods; pass plain objects to `save(...)` instead, or use raw SQL / query-builder code only when necessary with verified `@ScopeWhere()` filtering.
- **Request context and missing tenant:** calls outside a request context (including `@Public()` or `@SkipScopeCheck()` routes) throw `ForbiddenException` (403). An ordinary authenticated caller without a tenant (no `x-api-key` service identity and no `scopeOptions.bypassRoles` role) also receives `ForbiddenException` (403).
- **Query caching:** passing a `cache` object with `id` is refused with 400 (`A scoped read does not take a cache id`) because TypeORM looks up cached results by id alone.
- **Relations caveat:** the tenant filter applies to the root entity only, not rows loaded through `relations`.
- **Service callers and bypass roles:** on `@apso/cli` 2.0.0 or later, valid `x-api-key` service callers and roles in `scopeOptions.bypassRoles` skip tenant checks on generated routes and scoped extension helpers, and can succeed without a tenant inside a request context.

### Python and Go Helpers

- **Python (`app/autogen/auth.py`):**
  - Use `scoped("<Entity>")` (optional `id_param="id"`) as a FastAPI dependency (`query: ScopedQuery = Depends(scoped("Project"))`). It refuses missing credentials (401), callers with no tenant or out-of-scope rows (403), and fails at import for unknown or unscoped entities (composite keys require `ScopedQuery` directly). Always pass `id_param` to match a non-`id` route parameter (for example, `id_param="project_id"` for `/reports/projects/{project_id}/summary`): unlike TypeScript `@Scoped`, which returns 403 when the route omits the entity key, Python `scoped()` checks `request.path_params.get(id_param)` and silently skips the row-level 403 check (returning `query`) when `id_param` is omitted or mismatched. Include custom routers before `autogen_router` in `app/main.py`, and apply `require_permission` separately when enforcing permissions.
  - Use `ScopedQuery(db, auth, "<Entity>")` for queries and writes (`select`, `all`, `get`, `count`, `add`, `update`, `delete`, and `.unscoped()`). Call `await q.db.commit()` after writes. `get` and `update` return `None` and `delete` returns `False` for out-of-scope rows.
- **Go (`handlers.Scoped`, `services.New<Entity>ScopedRepository`):**
  - Register custom Gin routes on the authenticated API group after `routes.RegisterAllRoutes` with `handlers.Scoped(db, "<Entity>", keyMap)`. Pass `nil` for `keyMap` on list routes or when params match key columns. It checks entity permission and tenant scope.
  - Construct `services.New<Entity>ScopedRepository(db)` for extension code. It exposes `Find`, `Count`, `FindOne`, `Create`, `CheckScope`, and `Unscoped(ctx)`. `Update` and `Delete` are omitted on append-only repositories (generated only when the entity is not append-only). It returns `services.ErrForbidden` without a tenant or permission, or outside a request context.

### Unscoped Access (`.unscoped()` / `.Unscoped(ctx)`)

Each language exposes a different unscoped return type and capability:

- **TypeScript:** `.unscoped()` takes no argument and returns the raw TypeORM `Repository<T>` with reads and writes across all tenants, inside or outside a request context.
- **Python:** `.unscoped()` takes no argument and returns a read-only `UnscopedQuery` (`select`, `all`, `get`, `count`). It exposes no write methods.
- **Go:** `.Unscoped(ctx)` returns `*gorm.DB` with no tenant or permission check.

Rules for unscoped access:

- Limit `.unscoped()` and `.Unscoped(ctx)` strictly to code intentionally meant to cross tenants, such as deliberately trusted background jobs or authorized global audits.
- A deliberately trusted background job running with no HTTP context by design is valid; catching a 403 or `No request context` error and retrying unscoped is forbidden.
- Never call `.unscoped()` to bypass a 403 or an accidental missing request context.
- Before calling `.unscoped()` or `.Unscoped(ctx)` in any route or user-triggered method, check the caller's cross-tenant permission first.
- List every `.unscoped()` and `.Unscoped(ctx)` call and its reason in the pull request description.

### Testing Cross-Tenant Isolation

For every custom route or extension service touching a tenant-owned entity:

- Seed rows in both workspace A and workspace B.
- Prove workspace A succeeds with exact expected workspace A rows or counts while workspace B is denied or excluded (never accept a blank denial or empty result as proof).
- Cover writes when the extension writes rows (create, update, or delete targeting workspace B must be denied or leave workspace B unchanged).
- Test an authenticated ordinary user with no tenant and no `bypassRoles` (and no `x-api-key` service identity) and assert it receives 403 (or `services.ErrForbidden` in Go).
- For any `.unscoped()` or `.Unscoped(ctx)` path, test both authorized execution (including running a trusted background job without HTTP context when applicable) and unauthorized rejection.
- Run `apso test access` against a local database to verify generated access rules end to end.

## What NOT to Scope

- **Organization entity itself** — it's the tenant root, not scoped to itself
- **User entity** — users may belong to multiple orgs (use a junction table)
- **Global lookup tables** — countries, currencies, categories shared across tenants
- **Auth entities** — sessions, accounts, verification tokens (managed by auth provider)

## Indexes

Always add a composite index starting with the scope field:

```json
"indexes": [
  { "fields": ["organizationId", "status"] },
  { "fields": ["organizationId", "name"], "unique": true },
  { "fields": ["organizationId", "created_at"] }
]
```

This ensures tenant-filtered queries use the index instead of scanning the full table.


## When you're done

After editing `.apsorc`, run `apso schema validate --local` (or the `validate_schema` MCP tool), fix every error, and run it again until it passes. If `apso` is missing or older than 0.50, run `npx -y @apso/cli@^1.4 schema validate --local`. If no check could run, say so in your report instead of calling the schema valid.
