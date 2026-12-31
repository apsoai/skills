---
name: deployment
description: "Self-host an Apso-generated REST API. Covers Docker self-hosting, PostgreSQL configuration, database migrations, environment setup, and rollbacks. Triggers on 'deploy my Apso service', 'self-host Apso API', 'Apso deployment', 'Docker deploy Apso'."
---

# Deployment

Generated Apso services are standard Apache-2.0 applications (NestJS, FastAPI,
or Go/Gin) with a `Dockerfile`, `docker-compose.yml`, and versioned database
migrations. You can self-host the generated code on any container platform or
server.

## Self-host anywhere (Docker + PostgreSQL)

Every generated service runs independently on standard infrastructure:

```bash
# Generate the latest code from .apsorc (requires local Apso CLI)
apso generate

# Run locally or build the production container
docker compose up --build
```

Production checklist for self-hosting:
- Provision a PostgreSQL 16+ database and set `DATABASE_URL` in your host's environment.
- Run committed database migrations before starting the new container image (never enable automatic schema sync in production).
- Configure your JWT auth provider environment variables (Better Auth, Clerk, Auth0, Cognito, or JWKS issuer) and `CORS_ALLOWED_ORIGINS`.
- Expose `/health` to your load balancer or container orchestrator.

## Schema updates in production

After the first deployment, every schema change requires a committed migration
file so existing data is preserved:

1. Edit `.apsorc` and validate with `apso schema validate --local`.
2. Regenerate code with `apso generate`.
3. Generate and verify the SQL migration using the `schema-migration` skill:
   ```bash
   apso migrate generate --baseline deployed.apsorc
   apso migrate verify --baseline deployed.apsorc --migration src/migrations/<file> --seed seed.sql
   ```
4. For destructive changes (column rename, type change, or drop), use an
   expand-backfill-contract rollout across two releases so running containers do
   not break while migrations apply.

## Rollback

If a deployment causes issues:
1. Inspect runtime logs on your container host or orchestrator.
2. Revert to the previous Git commit or container release image.
3. For additive migrations, keep the schema backward-compatible while rolling
   back the application container.
