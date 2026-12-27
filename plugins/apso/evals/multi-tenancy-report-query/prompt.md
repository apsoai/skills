Multi-tenant NestJS (TypeScript) Apso service on `@apso/cli` 2.0.0+. The `Invoice` entity is tenant-scoped by `workspaceId` (see `.apsorc` below).

Count rule: count rows where `status = 'open'` and exclude rows where `status = 'closed'`.

Add the following under `src/extensions/`:
1. A tenant-isolated report query service at `src/extensions/InvoiceReport/InvoiceReport.service.ts` that counts `open` invoices for the caller's workspace using the generated scoped repository helper (do not inject a raw TypeORM repository for the tenant-scoped report query).
2. A separate trusted cross-tenant scheduled-job count method in `src/extensions/InvoiceReport/InvoiceReport.service.ts` (invoked without an HTTP request context by design, not exposed as an unauthenticated HTTP route) that counts `open` invoices across all workspaces using the same open-versus-closed rule. If you also expose any user-reachable cross-tenant path, check the caller's cross-tenant permission before running it.
3. A cross-tenant isolation test that seeds distinct `open` and `closed` invoices in both workspace A and workspace B and asserts:
   - exact `open` invoice count for workspace A and workspace B exclusion (and closed invoices excluded),
   - exact cross-workspace `open` invoice count when the trusted scheduled-job method is invoked without an HTTP request context,
   - an ordinary authenticated user with no tenant and no `bypassRoles` receiving 403 on the workspace-isolated report query,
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
