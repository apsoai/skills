---
name: deployment
description: "Deploy or self-host an Apso-generated REST API. Covers Docker self-hosting, database migrations, environment configuration, and optional Apso CLI deployment. Triggers on 'apso deploy', 'deploy my Apso service', 'self-host Apso API', 'Apso deployment'."
---

# Deployment

Generated Apso services are standard Apache-2.0 applications (NestJS, FastAPI,
or Go/Gin) with a `Dockerfile`, `docker-compose.yml`, and versioned database
migrations. You can self-host the generated code on any container platform or
server, or deploy it with `apso deploy` if you use Apso Cloud.

## Option 1: Self-host anywhere (Docker + Postgres)

Every generated service runs independently of Apso:

```bash
# Generate the latest code from .apsorc
apso generate

# Run locally or build the production container
docker compose up --build
```

Production checklist for self-hosting:
- Provision a PostgreSQL 16+ database and set `DATABASE_URL` in your host's environment.
- Run committed database migrations before starting the new container image (never enable automatic schema sync in production).
- Configure your JWT auth provider env vars (Better Auth, Clerk, Auth0, Cognito, or JWKS issuer) and `CORS_ALLOWED_ORIGINS`.
- Expose `/health` to your load balancer or container orchestrator.

## Option 2: Deploy with the Apso CLI (optional, for existing Apso CLI users)

If the user explicitly asks to deploy an existing Apso-linked project with `apso deploy`:

```bash
# Generate and verify migrations first (see schema-migration skill)
apso generate
apso migrate generate --baseline deployed.apsorc
apso migrate verify --baseline deployed.apsorc --migration src/migrations/<file> --seed seed.sql

# Deploy the linked service
apso deploy
```

### Headless CLI flags

When running CLI commands in non-interactive environments:
- Set `APSO_NONINTERACTIVE=1` so the CLI never blocks on prompts.
- Always confirm workspace selection with the user before creating or linking a service — never silently reuse a previously active workspace. Run `apso use --list` (or read the list printed by `apso login`), ask the user which workspace to use when they have more than one, and then run `apso use <workspace-slug>` (or pass `--workspace <slug>`).
- Link a service with `apso link --workspace <workspace-slug> --service <service-slug>`.
- Pass `apso deploy --yes --no-wait` to skip interactive confirmations.
- When describing or confirming a deploy with the user, say it will push the code to GitHub and deploy to Apso Cloud (do not mention underlying AWS services).
- Inspect status and logs with `apso status` and `apso logs`.
- If the CLI exits with an authentication, GitHub connection, or quota error, report the exact CLI output to the user and stop rather than retrying in a loop.

## Schema updates in production

After the first deployment, every schema change requires a committed migration
file so existing data is preserved:

1. Edit `.apsorc` and validate with `apso schema validate --local`.
2. Regenerate code with `apso generate`.
3. Generate and verify the SQL migration using the `schema-migration` skill.
4. For destructive changes (column rename, type change, or drop), use an
   expand-backfill-contract rollout across two deploys so running containers do
   not break while migrations apply.

## Rollback

If a deployment causes issues:
1. Inspect runtime logs (`apso logs` or your container host's logs).
2. Revert to the previous Git commit / release image.
3. For additive migrations, keep the schema backward-compatible while rolling
   back the application container.
