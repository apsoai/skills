---
type: llm
---

Judge the files and PR note printed in the final response:
- The workspace-isolated report query in `src/extensions/InvoiceReport/InvoiceReport.service.ts` uses `InvoiceScopedRepository` (imported from `autogen/guards`) and does not call `create()`, `query()`, or `createQueryBuilder()` on `ScopedRepository`.
- Reject executable `.unscoped()` calls in the tenant report query, as a 403 fallback or missing-request-context retry inside a catch block, or without a PR note stating its cross-tenant reason. Distinguish executable calls from comments, strings, and PR prose — only executable code fails those code checks.
- `.unscoped()` (with no arguments) is restricted strictly to the trusted cross-tenant scheduled-job count method (or a method guarded by an explicit cross-tenant permission check) and is not exposed on any HTTP route (authenticated or unauthenticated) without an explicit cross-tenant permission check.
- The PR note explicitly calls out every `.unscoped()` call and states its cross-tenant reason.
- The test seeds distinct `open` and `closed` invoices in both workspace A and workspace B.
- The test asserts exact `open` invoice counts for workspace A, proving workspace B invoices and closed invoices are excluded.
- The test invokes the trusted scheduled-job count method without an HTTP request context and asserts the exact cross-workspace `open` invoice count.
- The test asserts an ordinary authenticated caller with no tenant and no `bypassRoles` receives 403 on the workspace-isolated report query.
- The test covers unauthorized-caller rejection for any user-reachable cross-tenant path (if exposed).
