---
name: auth-setup
category: auth
description: Add authentication and multi-tenancy to an API. Configures user management, sessions, and organization-scoped data isolation. Triggers on "add authentication", "set up auth", "add login", "add sign up", "configure BetterAuth".
---

# Auth Setup

Add authentication to an existing API. Handles user registration, login, sessions, and organization-scoped data isolation.

## Prerequisites

- An API project created with `api-builder` (or `apso init` + `apso generate`)
- PostgreSQL running (`apso dev` or `npm run compose`)

## Setup Process

### Step 1: Add Auth Entities to Schema

Add the BetterAuth entities to your `.apsorc`. See the `auth-entities` skill for complete patterns.

The minimum BetterAuth setup requires these entities. `auth.url` is required: Better Auth's base URL, the app that runs Better Auth, ending in `/api/auth`. The generated service verifies the JWTs Better Auth issues, so turn on Better Auth's JWT plugin and send its token as `Authorization: Bearer`.

```json
{
  "auth": {
    "provider": "better-auth",
    "url": "https://app.example.com/api/auth"
  },
  "entities": [
    {
      "name": "User",
      "created_at": true,
      "updated_at": true,
      "fields": [
        { "name": "email", "type": "text", "length": 255, "is_email": true },
        { "name": "name", "type": "text", "length": 100, "nullable": true },
        { "name": "avatar_url", "type": "text", "nullable": true },
        { "name": "email_verified", "type": "boolean", "default": "false" }
      ]
    },
    {
      "name": "account",
      "created_at": true,
      "updated_at": true,
      "fields": [
        { "name": "providerId", "type": "text", "length": 50 },
        { "name": "accountId", "type": "text", "length": 255 },
        { "name": "password", "type": "text", "nullable": true }
      ]
    },
    {
      "name": "session",
      "created_at": true,
      "updated_at": true,
      "fields": [
        { "name": "token", "type": "text", "length": 255, "unique": true },
        { "name": "expiresAt", "type": "timestamptz" },
        { "name": "ipAddress", "type": "text", "length": 45, "nullable": true },
        { "name": "userAgent", "type": "text", "nullable": true }
      ]
    },
    {
      "name": "verification",
      "created_at": true,
      "updated_at": true,
      "fields": [
        { "name": "identifier", "type": "text", "length": 255 },
        { "name": "value", "type": "text", "length": 255 },
        { "name": "expiresAt", "type": "timestamptz" }
      ]
    }
  ]
}
```

### Step 2: Regenerate Code

```bash
apso generate
```

This produces auth and scope guards in `src/autogen/guards/` and entity modules for all auth tables.

### Step 3: Fix Known Issues

After generation, apply these fixes:

**Add `id` to Create DTOs** (BetterAuth sends its own UUIDs):
```typescript
// src/autogen/User/dtos/User.dto.ts
export class UserCreate {
  @ApiProperty()
  @IsUUID()
  id: string;  // Add this field
  // ...
}
```

Apply the same fix to `accountCreate` and `sessionCreate` DTOs.

**Verify nullable fields** in entity files:
```typescript
// src/autogen/User/User.entity.ts
@Column({ nullable: true })
avatar_url: string;

@Column({ nullable: true })
password_hash: string;
```

### Step 4: Configure Environment

Add to `.env`:
```bash
BETTER_AUTH_SECRET=your-secret-min-32-characters-long
BETTER_AUTH_URL=http://localhost:3001
ALLOWED_ORIGINS=http://localhost:3000,http://localhost:3003
```

### Step 5: Provision Database

```bash
npm run provision
```

This creates the `user`, `account`, `session`, and `verification` tables.

### Step 6: Verify

```bash
# Test user creation
curl -X POST http://localhost:3001/Users \
  -H "Content-Type: application/json" \
  -d '{
    "id": "'$(uuidgen)'",
    "email": "test@example.com",
    "name": "Test User",
    "email_verified": false
  }'

# Verify all endpoints
curl http://localhost:3001/Users
curl http://localhost:3001/accounts
curl http://localhost:3001/sessions
curl http://localhost:3001/verifications
```

Then prove the access rules (who may call, `scopeBy`, `permissions`, API keys and MCP tools) on this project's own schema. The command builds the service, starts it on a free port and runs the cases:

```bash
apso test access
```

A passing run looks like this (rule lines trimmed; R0 to R29 come from the CLI's rule list):

```
ok   build
ok   start

R0   pass     6 cases
R1   pass     12 cases
R4   pending  Not built yet (apsoai/cli#206).
R6   pass     48 cases
R11  pass     8 cases
R21  pass     4 cases

Access rules passed. Rule text: https://github.com/apsoai/cli/issues/208
```

The command exits 1 when any rule fails and prints `Access rules FAILED.` after a `Failed cases:` list. Fix each case listed under `Failed cases:` and run `apso test access` again until it exits 0; do not report access work done before that. A step line starting `FAIL` (such as `FAIL build` or `FAIL start`) with no `Failed cases:` section means no case ran: it is a build, start or database problem to fix first.

- `apso test access` needs `@apso/cli` 0.49.0 or later (check `apso --version`). If `apso` is older, run `npx -y @apso/cli@^0.59 test access`.
- `--json` prints the result as JSON; `--verbose` prints every case, not only the failures.
- TypeScript services run on a local PGlite database. Python and Go services use the database in `DATABASE_URL`. The run creates and deletes rows for two test tenants, so `DATABASE_URL` must point at a local database, never a shared or production one.

## How BetterAuth Stores Credentials

Passwords live in the `account` table, not the `User` table:

```
User table          account table
┌──────────────┐    ┌─────────────────────┐
│ id           │    │ id                  │
│ email        │────│ userId              │
│ name         │ 1:N│ providerId          │ ← "credential"
│ email_verified│   │ password (bcrypt)   │ ← Password here
└──────────────┘    └─────────────────────┘
```

The sign-in flow:
1. BetterAuth finds user by email
2. Loads associated accounts
3. Finds account where `providerId = "credential"`
4. Compares bcrypt hash in `account.password`

If `providerId` is null or missing, login always fails.

## Frontend Integration

Install BetterAuth in your frontend:

```bash
npm install better-auth @apso/better-auth-adapter@latest
```

Configure the auth client:

```typescript
import { betterAuth } from 'better-auth';
import { createApsoAdapter } from '@apso/better-auth-adapter';

export const auth = betterAuth({
  database: createApsoAdapter({
    baseUrl: process.env.NEXT_PUBLIC_BACKEND_URL || 'http://localhost:3001',
  }),
  emailAndPassword: { enabled: true },
});
```

## Alternative Auth Providers

BetterAuth is the default. Other supported providers:

| Provider | Config key | Use case |
|----------|-----------|----------|
| `better-auth` | `provider: "better-auth"` | Self-hosted, full control (TypeScript only) |
| `auth0` | `provider: "auth0"` | Enterprise SSO, managed service |
| `clerk` | `provider: "clerk"` | Drop-in UI components |
| `cognito` | `provider: "cognito"` | AWS-native apps |
| `jwt` | `provider: "jwt"` | Any issuer with a JWKS: Supabase Auth, Firebase, Okta, WorkOS, Better Auth's JWT plugin |
| `custom-db-session` | `provider: "custom-db-session"` | Custom session table (TypeScript only) |

Token checks need `@apso/cli` 0.45.0 or later and work in TypeScript, Go, and Python. For a Go or Python service with Better Auth, turn on Better Auth's JWT plugin and use `jwt`.

The `auth` block is for user sign-in only. Do not use `provider: "api-key"`: it was removed in 0.49.0, and every service has a built-in key check instead (`APSO_API_KEY`, sent in `x-api-key`). An API key is a server-side secret and never goes in browser code. See `${CLAUDE_PLUGIN_ROOT}/references/mcp-and-permissions.md`.

## Roles, permissions and agent access

Once auth is in place, an entity can restrict operations to roles (`"permissions": { "delete": ["owner"] }`) and serve its routes to the users' own agents as MCP tools (`"mcp": ["read"]`). Both need `@apso/cli` 0.49.0 or later. End users' agents call `/mcp`; the team's own agents call `/mcp/internal` with the API key. Read `${CLAUDE_PLUGIN_ROOT}/references/mcp-and-permissions.md` before you write either key. After setting `permissions`, `scopeBy` or `mcp`, run `apso test access` (see Step 6) and fix every failed case before you call the work done.

See `auth-entities` skill for schema patterns for each provider.


## When you're done

After editing `.apsorc`, run `apso schema validate --local` (or the `validate_schema` MCP tool), fix every error, and run it again until it passes. If `apso` is missing or older than 0.50, run `npx -y @apso/cli@^0.59 schema validate --local`. If no check could run, say so in your report instead of calling the schema valid.
