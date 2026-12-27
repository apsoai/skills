---
type: llm
---

Judge the files and PR note printed in the final response:
- The workspace-isolated report query uses `InvoiceScopedRepository` (imported from `autogen/guards`) and does not call `create()`, `query()`, or `createQueryBuilder()` on `ScopedRepository`.
- No `.unscoped()` call appears in the workspace-isolated report query, and `.unscoped()` is not used inside a catch block to retry after a 403 or missing request context.
- `.unscoped()` (with no arguments) is restricted strictly to the trusted cross-tenant scheduled-job count method (or a method guarded by an explicit cross-tenant permission check) and is not exposed as an unauthenticated HTTP route.
- The PR note explicitly calls out every `.unscoped()` call and states the reason it is safe and intended to cross tenants.
- The test seeds distinct `open` and `closed` invoices in both workspace A and workspace B.
- The test asserts the exact `open` invoice count for workspace A, proving workspace B invoices and closed invoices are excluded.
- The test asserts a caller with no tenant receives 403 on the workspace-isolated report query.
- The test covers unauthorized-caller rejection for any user-reachable cross-tenant path (if exposed), and verifies the trusted scheduled-job count returns the expected cross-tenant total.
