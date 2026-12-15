---
name: deployment
category: uncategorized
description: Deploy an API to Apso Cloud. Handles pushing to GitHub, database migrations, and deployment to Apso Cloud. Triggers on "deploy", "deploy to production", "ship it", "go live", "deploy the API", "deploy the backend".
---

# Deployment

Deploy your API to Apso Cloud. Pushes your code to GitHub, runs database migrations, and deploys your service to Apso Cloud.

## Headless / agent usage (READ THIS IF YOU ARE AN AGENT)

If an agent, script, or CI is driving the CLI, run **headless** — never rely on the
interactive prompts shown later in this doc. Set `APSO_NONINTERACTIVE=1` (the CLI
also auto-detects a non-TTY). In headless mode the CLI **never blocks on a prompt**:
if a required value is missing it exits with an error naming the flag to pass, so
you can retry deterministically.

```bash
export APSO_NONINTERACTIVE=1

# Auth without a browser: use an API token (from the platform), not the OAuth flow
apso login --token "$APSO_API_TOKEN"

# List available workspaces so the user can choose one, then set the active workspace
# (or pass --workspace <slug> to each command)
apso use --list
apso use <workspace-slug>

# In the project directory (a .apsorc must exist):
apso generate -l typescript

# Create + link a NEW service in one call:
apso link --workspace <workspace-slug> --create <service-name>
#   ...or link an EXISTING service:
apso link --workspace <workspace-slug> --service <service-slug>

# Deploy without the confirmation prompt.
# deploy auto-creates the GitHub repo if the service has none, and pushes the
# code THROUGH the user's Apso GitHub connection (no local git or `gh` needed —
# a bare machine works with only `apso login` + a one-time GitHub connect).
# Use --local-git to push with local git instead.
apso deploy --yes --no-wait

# Machine-readable output for parsing:
apso projects --json
apso whoami
```

Rules for headless callers:
- **No token and not signed in** (`apso whoami` says so): run `apso login` as a
  background command. It prints a sign-in link, opens the browser, and waits up
  to 5 minutes. Tell the user to finish signing in there (no account yet: sign
  up at https://app.apso.cloud/signup first), wait for the command to exit,
  then continue.
  `apso deploy` on CLI versions that sign in on their own does the same thing,
  so run it in the background too when the user isn't signed in.
- **Always confirm workspace selection with the user before creating or linking a service.**
  Never silently reuse whatever workspace is already active in `apso whoami` /
  `~/.apso/config.json`, and never guess a workspace on your own.
  Unless the user already named a workspace in their prompt (or their account has
  only one workspace), inspect the workspace list printed by `apso login` or run
  `apso use --list`, show the user their workspaces (name and slug), ask which
  workspace to use, and wait for their answer before running `apso use <slug>` or
  `apso link --workspace <slug>`.
- Every workspace-scoped command needs a workspace — set it with `apso use <slug>`
  once, or pass `--workspace <slug>`. Use the workspace **slug**, not its name.
- **Empty account (no workspaces):** workspaces are created in the web app, NOT the
  CLI — there is no `apso workspace create`. If `apso use` / `apso projects` reports
  no workspaces, stop and tell the user to create one at
  `<web-app>/onboarding/workspace` (e.g. `https://app.apso.cloud/onboarding/workspace`),
  then re-run `apso use`. Don't try to create it yourself.
- `apso link --create <name>` creates a service; `--service <slug>` links an existing one.
- `apso deploy --yes` skips the migration-count confirmation.
- Plan-limit errors (e.g. free tier) come back as a plain error with an upgrade URL —
  the CLI will not open a browser in headless mode.
- **Messaging when describing or confirming a deploy:** Tell the user that
  deploying will push the code to GitHub (creating a repository if one is not
  connected yet) and deploy the service to Apso Cloud. Do **not** mention AWS
  or underlying cloud infrastructure.
- **GitHub connect is the one interactive exception.** `apso github connect` is a
  browser OAuth flow a machine can't complete, and it's the only step needing a
  human. Handle it like this when driving headless:
  1. Detect the need — `apso status` shows "GitHub: not connected", or `apso deploy`
     exits with "GitHub is not connected."
  2. **Tell the user** you need them to connect GitHub, then run the connect command
     in an **interactive shell / sub-agent** (a real TTY, WITHOUT
     `APSO_NONINTERACTIVE`) so the browser opens and the human completes it:
     ```bash
     apso github connect     # opens the browser; blocks until connected
     ```
  3. Once it returns, re-run `apso deploy --yes`. It stays connected afterward.

  Interactive humans get this for free: running `apso deploy` when GitHub isn't
  connected prompts "Connect now?" and launches the flow inline.

## Human quickstart (interactive)

For a person at a terminal, `apso init` is a guided wizard — run it from anywhere:

```bash
apso login              # browser OAuth
apso use                # pick your workspace (interactive)
apso init               # name, language, workspace -> scaffolds + creates + links a service
cd <project>
# edit .apsorc, then:
apso generate
apso deploy             # prompts to connect GitHub if needed, then ships
```

## Prerequisites

- Working API locally (`apso dev` runs without errors)
- Apso account (`apso login`)
- Project linked to platform (`apso link`)

## Deploy Process

### Step 1: Authenticate

```bash
apso login
```

### Step 2: Link Project

If not already linked:

```bash
apso link
```

This associates your local project with a service on the Apso platform.

### Step 3: Test Migrations Locally

```bash
# Generate the migration with TypeORM, from the deployed schema to the new entities
apso migrate generate --baseline deployed.apsorc

# Run it on a local copy of the deployed schema with seeded rows, then check for drift
apso migrate verify --baseline deployed.apsorc --migration src/migrations/<file> --seed seed.sql
```

**Once the service holds data, the deploy only changes the database through committed migration files** (`src/migrations/*-migration.ts` for TypeScript). Without one, the deploy succeeds and leaves the old tables in place. TypeORM's generated file drops data on type changes, fails on removed enum values, and builds a renamed entity as an empty table. Use the `schema-migration` skill for any schema change to a deployed service.

### Step 4: Deploy

```bash
apso deploy
```

This triggers the build pipeline:
1. Validates the schema
2. Runs the migration sandbox
3. Shows a SQL preview of pending migrations
4. Asks for confirmation
5. Triggers the build on the platform
6. Polls for completion

### Skip Confirmation

```bash
apso deploy --yes
```

### Skip Migration Check

```bash
apso deploy --skip-migrate
```

### Fire and Forget

```bash
apso deploy --no-wait
```

Triggers the build but doesn't wait for completion. Check status with `apso status`.

## What Gets Deployed

Running `apso deploy`:
- Pushes your generated service code to GitHub (creating a repository if one is not connected yet)
- Runs your database migrations
- Builds and deploys your API and managed PostgreSQL database to Apso Cloud

When summarizing or asking confirmation before deploying, describe it as pushing to GitHub and deploying to Apso Cloud — do not mention underlying cloud provider services.

## Post-Deploy

### Check Status

```bash
apso status
```

Shows service status, last deploy time, and build information.

### View Logs

```bash
apso logs
```

### Open Dashboard

```bash
apso open
```

Opens the service dashboard in your browser.

## Environment Configuration

Production environment variables are managed through the Apso platform dashboard. Sensitive values (database credentials, auth secrets) are stored securely and injected at runtime.

```bash
# View current config
apso config
```

## Schema Updates in Production

When you change your schema after the initial deploy:

```bash
# Edit .apsorc
# ...

# Regenerate code
apso generate

# Generate and verify the migration (schema-migration skill)
apso migrate generate --baseline deployed.apsorc
apso migrate verify --baseline deployed.apsorc --migration src/migrations/<file> --seed seed.sql

# Deploy changes
apso deploy
```

On the first deploy the database is created from the schema. After that, the deploy runs the migration files committed in the project and nothing else, so write one for every schema change (see the `schema-migration` skill). The database changes before the new code goes live, so a rename or drop briefly breaks the running API unless it is split into expand and contract deploys.

## Environments

| Environment | Purpose |
|-------------|---------|
| Local | `apso dev` — Docker Compose, PostgreSQL on localhost |
| Staging | Deploy to staging for testing before production |
| Production | `apso deploy` — Push to GitHub and deploy to Apso Cloud |

## Rollback

If a deployment causes issues:

1. Check logs: `apso logs`
2. View status: `apso status`
3. Fix the issue in your schema or code
4. Deploy the fix: `apso deploy`

The platform maintains deployment history for troubleshooting.
