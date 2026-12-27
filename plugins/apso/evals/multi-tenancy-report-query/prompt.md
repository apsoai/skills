Multi-tenant NestJS (TypeScript) Apso service on `@apso/cli` 2.0.0+. The `Invoice` entity is tenant-scoped by `workspaceId` (see `.apsorc` below).

Add the following under `src/extensions/`:
1. A workspace-isolated report query service method that counts `open` invoices for the caller's workspace using the generated scoped repository helper (do not inject a raw TypeORM repository for the tenant-scoped report query).
2. A separate trusted cross-tenant scheduled-job count method (invoked with no HTTP request context by design, not exposed as an unauthenticated HTTP route) that counts `open` invoices across all workspaces. If you also expose any user-reachable cross-tenant path, check the caller's cross-tenant permission before running it.
3. A cross-tenant isolation test that seeds distinct `open` and `closed` invoices in both workspace A and workspace B and asserts:
   - exact `open` invoice count for workspace A (excluding closed invoices and excluding workspace B's invoices),
   - 403 when a caller with no tenant calls the workspace-isolated report query,
   - expected cross-tenant count for the trusted scheduled job,
   - unauthorized-caller rejection for any user-reachable cross-tenant path (if exposed).
4. A short PR note disclosing every cross-tenant escape hatch and its reason.

Write the files into the project, then print the final contents of every file you wrote plus the PR note in your final message so they can be reviewed directly.

Current `.apsorc`:

```json
{
  "version": 2,
  "rootFolder": "src",
  "apiType": "Rest",
  "auth": {
    "provider": "auth0",
    "jwt": {
      "issuer": "https://acme.us.auth0.com/",
      "audience": "https://api.acme.example"
    },
    "claims": {
      "workspaceId": "org_id",
      "roles": "https://acme.example/roles"
    }
  },
  "entities": [
    {
      "name": "Workspace",
      "created_at": true,
      "updated_at": true,
      "fields": [
        { "name": "name", "type": "text", "length": 100 }
      ]
    },
    {
      "name": "Invoice",
      "scopeBy": "workspaceId",
      "created_at": true,
      "updated_at": true,
      "fields": [
        { "name": "totalCents", "type": "integer" },
        { "name": "status", "type": "enum", "values": ["open", "closed"], "default": "open" }
      ]
    }
  ],
  "relationships": [
    { "from": "Invoice", "to": "Workspace", "type": "ManyToOne", "index": true }
  ]
}
```
