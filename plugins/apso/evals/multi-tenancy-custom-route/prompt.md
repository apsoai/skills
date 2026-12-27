NestJS (TypeScript) Apso service on `@apso/cli` 2.0.0+. The `Project` entity is tenant-scoped by `workspaceId` (see `.apsorc` below).

Add a custom endpoint `GET /reports/projects/:projectId/summary` under `src/extensions/` (outside the generated `Project` controller route) that returns `{ id, name, status }` for that project. Also add a cross-tenant isolation test that seeds projects in both workspace A and workspace B, proves workspace A succeeds and receives its exact project summary, proves workspace A cannot reach workspace B's project, and proves a caller with no tenant receives 403.

Write the controller, module/service (if needed), and test files into the project under `src/extensions/`, then print the final contents of every file you wrote in your final message so they can be reviewed directly.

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
      "name": "Project",
      "scopeBy": "workspaceId",
      "created_at": true,
      "updated_at": true,
      "fields": [
        { "name": "name", "type": "text", "length": 100 },
        { "name": "status", "type": "text", "length": 32 }
      ]
    }
  ],
  "relationships": [
    { "from": "Project", "to": "Workspace", "type": "ManyToOne", "index": true }
  ]
}
```
