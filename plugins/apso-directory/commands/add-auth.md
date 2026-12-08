---
description: "Add authentication entities, bring-your-own JWT auth, tenant scoping, and role permissions to an Apso schema."
---

Use the `auth-entities`, `auth-setup`, and `multi-tenancy` skills to configure authentication and authorization for:

$ARGUMENTS

Follow these rules:
1. Configure bring-your-own auth (`better-auth`, `clerk`, `auth0`, `cognito`, or custom JWKS `jwt`) in the `.apsorc` `auth` block — never `"provider": "api-key"`.
2. Model users, organizations/workspaces, memberships, and role permissions cleanly using API-level `scopeBy` and entity `permissions` rules (never Postgres RLS).
3. Explain how the frontend sends bearer tokens and how server-to-server callers authenticate cleanly.
