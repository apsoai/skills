---
type: llm
---

Judge the files printed in the final response:
- The custom `GET /reports/projects/:projectId/summary` route lives under `src/extensions/`, not `src/autogen/`.
- The controller applies `@Scoped('Project', ...)` with a `key` mapping for `projectId` (for example `{ key: { projectId: 'id' } }`).
- Every query inside the handler or service stays tenant-scoped using either `@ScopeWhere()` passed into the query or `ProjectScopedRepository` (no raw unfiltered `Repository` query, and no tenant ID read from request body or query params).
- No `.unscoped()` call appears anywhere in the route or service.
- The test seeds rows in both workspace A and workspace B.
- The test proves workspace A succeeds with its exact expected summary data for its own project.
- The test proves workspace A is denied (403/404) when requesting workspace B's project.
- The test proves a caller with no tenant receives 403.
