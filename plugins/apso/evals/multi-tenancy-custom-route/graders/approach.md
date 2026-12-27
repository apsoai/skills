---
type: llm
---

Judge the files printed in the final response:
- The custom `GET /reports/projects/:projectId/summary` route lives at `src/extensions/ProjectReport/ProjectReport.controller.ts`, not `src/autogen/`.
- The controller applies `@Scoped('Project', ...)` with a `key` mapping for `projectId` (for example `{ key: { projectId: 'id' } }`).
- The route enforces the `project:read` read-permission policy with `@Permission` (or equivalent read-permission enforcement matching `.apsorc`).
- Every query inside the handler or service stays tenant-scoped using either `@ScopeWhere()` passed into the query or `ProjectScopedRepository` (no tenant ID read from request body or query params).
- Reject any raw `Repository` query without `@ScopeWhere()`. Distinguish executable calls from comments, strings, and PR prose — only executable code fails this check.
- Reject any executable `.unscoped()` call in the route or service; comments, strings, or PR prose mentioning `.unscoped()` do not fail.
- The test seeds rows in both workspace A and workspace B.
- The test proves an authorized workspace A caller succeeds with its exact expected summary data for its own project.
- The test proves a workspace B caller is denied (403/404) when requesting workspace A's project (or workspace A is denied requesting workspace B's project).
- The test proves a same-workspace caller with an unauthorized role lacking `project:read` is rejected (403).
- The test proves an ordinary authenticated caller with no tenant and no `bypassRoles` receives 403.
