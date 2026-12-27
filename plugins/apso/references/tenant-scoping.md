# Tenant scoping rules

Read this before you write or change `scopeBy` in an `.apsorc`. Apso enforces tenant isolation in the generated API, so the schema is the only place it is declared. A tenant-owned entity without a correct `scopeBy` is readable by every tenant.

## Rules

1. **Scope every entity that holds tenant data.** That includes child entities: a `Comment` on a `Task`, a `LineItem` on an `Order`, an `Attachment` on a `Document`. If a row belongs to one customer, its entity gets `scopeBy`.
2. **Scope by a column on the entity itself.** Give each tenant-owned entity its own tenant column, such as `organizationId`, and set `"scopeBy": "organizationId"`. Copying the tenant column onto child entities is intentional. It is what the generated API filters on.
3. **Never write a nested path** such as `"scopeBy": "task.organizationId"`. Python and Go services don't enforce nested paths at all. TypeScript services through `@apso/cli` 0.46.0 enforce them only on requests for one row, so a list request returns every tenant's rows. Use rule 2 instead.
4. **Use the same tenant column name across the schema.** If projects use `organizationId`, tasks and comments do too. The column holds the caller's tenant from the auth context (`workspaceId` claim or session organization).
5. **Add the tenant column one of two ways:**
   - A many-to-one relationship to the tenant entity, when the tenant is in the schema: `{"from": "Comment", "to": "Organization", "type": "ManyToOne", "index": true}` creates `organizationId`.
   - A plain field, when the tenant lives in the auth provider (Clerk or Auth0 organization IDs): `{"name": "organizationId", "type": "text", "length": 64}`.
6. **Index it.** Use `"index": true` on the relationship, or a composite index that starts with the tenant column, such as `["organizationId", "status"]`.
7. **Scope private data by owner too.** For tenant rows only their creator can see, such as drafts, use `"scopeBy": ["organizationId", "userId"]`. Data that belongs to a user across tenants, such as notification preferences, uses `"scopeBy": "userId"`.
8. **Don't scope these:**
   - the tenant entity itself (`Organization`, `Workspace`, `Tenant`)
   - global lookup tables (`Country`, `Currency`, `Plan`)
   - auth entities (`User`, `Session`, `Account`, `Verification`)
9. **Qualify `bypassRoles` by CLI version, and write no other key in `scopeOptions`.** The keys that limited the scope to some operations or left the tenant unset on create were removed in `@apso/cli` 0.49.0 and fail validation. On `@apso/cli` 2.0.0 or later, roles in `bypassRoles` (and valid `x-api-key` service callers) skip tenant checks on generated routes and scoped extension helpers, while generated routes still check operation permissions. On older CLI versions (before 2.0.0), a TypeScript service with auth still filtered direct scope fields for every caller, whatever `bypassRoles` said. List only roles authorized to access every tenant's rows on that entity, and keep operation permissions strict.

## Example

A project tracker where comments belong to tasks:

```json
{
  "entities": [
    { "name": "Organization", "fields": [{ "name": "name", "type": "text" }] },
    { "name": "Project", "scopeBy": "organizationId", "fields": [{ "name": "name", "type": "text" }] },
    { "name": "Task", "scopeBy": "organizationId", "fields": [{ "name": "title", "type": "text" }] },
    { "name": "Comment", "scopeBy": "organizationId", "fields": [{ "name": "body", "type": "text" }] }
  ],
  "relationships": [
    { "from": "Project", "to": "Organization", "type": "ManyToOne", "index": true },
    { "from": "Task", "to": "Organization", "type": "ManyToOne", "index": true },
    { "from": "Comment", "to": "Organization", "type": "ManyToOne", "index": true },
    { "from": "Project", "to": "Task", "type": "OneToMany" },
    { "from": "Task", "to": "Comment", "type": "OneToMany" }
  ]
}
```

`Comment` has its own `organizationId` even though it could reach the organization through `task`. That direct column is what keeps one tenant's comments out of another tenant's list.

## Scope custom routes and queries

Apply the generated scope helper to each custom route for a scoped entity. In TypeScript, use `@Scoped` on the route and the generated `<Entity>ScopedRepository` for the query. In Python, use `scoped` and `ScopedQuery`. In Go, use `handlers.Scoped` and the generated scoped repository.

Check operation permissions separately when the helper checks only tenant scope. Use verified request scope in raw queries. See [Keep extensions in the caller's tenant](https://docs.apso.ai/auth/permissions#keep-extensions-in-the-callers-tenant).

## Check before you finish

For each entity in the `.apsorc`:

- If it holds tenant data, it has `scopeBy`, and every value in it is a plain field name with no dot.
- The `scopeBy` column exists on the entity, as a field or through a many-to-one relationship to the tenant.
- If it is the tenant entity, a lookup table, or an auth entity, it has no `scopeBy`.
