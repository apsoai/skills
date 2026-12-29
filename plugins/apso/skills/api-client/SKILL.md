---
name: api-client
category: integrations
description: Connect applications and server workers to generated Apso APIs with @apso/sdk, PostgREST filters and server-side credentials. Triggers on "call the Apso API", "connect frontend to Apso", "query Apso from a worker", "use @apso/sdk".
---

# API Client

Use this skill when consuming an existing Apso service. Use [api-builder](../api-builder/SKILL.md) to generate the service and [custom-endpoints](../custom-endpoints/SKILL.md) to implement routes beyond generated CRUD.

## Choose the transport

For generated CRUD, install and use `@apso/sdk`. Use raw `fetch` for direct Apso calls only when calling a custom route implemented in `src/extensions/`. Browser calls to your own backend proxy can use fetch.

```bash
npm install @apso/sdk
```

The example below was verified against the published `@apso/sdk@2.0.0`. Check your installed version before adapting it. Use the project's actual generated entity route, preserving casing and pluralization. The example uses `WebhookEvents`. Do not convert it to `/webhook-events`. A schema with a lowercase generated route keeps that lowercase route.

## Credentials and request scope

Do not manually configure `APSO_API_KEY` on an Apso Cloud service. Cloud provisions service credentials and `APSO_SERVICE_TOKEN_JWKS_URL` for platform gateway validation of the `x-api-key` service token. Obtain the provisioned service API key from the platform API Keys page. Configure it privately on the calling server or worker using your deployment's secret manager or server-only environment variables. Never put it in a public environment variable, browser bundle or browser request.

Local and self-hosted service configuration is separate. Follow that deployment's API-key configuration rather than applying the hosted provisioning rule to it.

This skill's service-key integration uses the application's authenticated backend proxy for browsers. The proxy must authenticate the user and enforce authorization and tenant scope before issuing SDK calls. Use fixed operations and allowlisted inputs. Never forward an arbitrary browser-supplied route, filter, tenant ID or service key. A service key does not grant an end user permission to every row. Apply the verified user's tenant scope on every operation. The existing end-user Bearer-token model remains available where configured. See [auth-setup](../auth-setup/SKILL.md) for that model.

## Server worker CRUD

Save this JavaScript module on the server. Pass the service base URL and provisioned key from private configuration. This example assumes a service-owned `WebhookEvents` queue with `id` and `decision` fields and a worker authorized to process it. For tenant-owned entities, add the verified tenant scope to each operation and verify record ownership before ID-based access.

Use a fresh entity builder for each operation. `where({ id })` selects an ID for `findOne`, `update` and `remove`. These ID methods target the ID route, so additional filters are not an authorization boundary.

```javascript
import { ApsoClient } from '@apso/sdk';

export async function runCrud(baseURL, apiKey) {
  const client = new ApsoClient({ baseURL, apiKey });
  try {
    const page = await client.entity('WebhookEvents')
      .where({ decision: 'pending' }).limit(10).offset(20).findMany();
    // PostgREST arrays with Content-Range become a page envelope.
    // A server without that header can return a bare array.
    const rows = Array.isArray(page) ? page : page.data;
    const total = Array.isArray(page) ? undefined : page.total;
    const record = await client.entity('WebhookEvents').where({ id: 42 }).findOne();
    const created = await client.entity('WebhookEvents').create({ decision: 'pending' });
    const updated = await client.entity('WebhookEvents')
      .where({ id: 42 }).update({ decision: 'accepted' });
    await client.entity('WebhookEvents').where({ id: 42 }).remove();
    return { rows, total, record, created, updated };
  } catch (error) {
    // Propagate failure to the job runner. Do not log credentials.
    throw new Error('Apso request failed', { cause: error });
  }
}
```

This demonstration mutates and deletes ID 42. Adapt the operations to the job's lifecycle before running it against real data. Lists use `findMany`, single ID reads use `findOne`, writes use `create` and `update`, and deletion uses `remove`. The builder throws on HTTP errors. Read returned data after success and let the worker handle retries according to the operation's idempotency.

## HTTP protocol reference

These URLs illustrate the generated PostgREST request format. They are protocol references for debugging SDK requests.

```text
GET /WebhookEvents?decision=eq.pending&limit=10&offset=20
GET /WebhookEvents/42
POST /WebhookEvents
PUT /WebhookEvents/42
DELETE /WebhookEvents/42
```

Equality uses `column=eq.value`, so use `decision=eq.pending`. Bare `decision=pending` is invalid here. Pagination uses `limit=10` and `offset=20`. Do not send a `page` query parameter. An SDK response's page metadata does not change that wire contract.

## Custom extension route

For a custom `GET /reports/pending-events` route implemented in `src/extensions/`, raw fetch is appropriate on the server. Preserve the custom controller's actual route. Check errors before reading data.

```javascript
export async function readPendingReport(baseURL, apiKey) {
  const response = await fetch(new URL('/reports/pending-events', baseURL), {
    headers: { 'x-api-key': apiKey },
  });
  if (!response.ok) throw new Error('Report request failed');
  return response.json();
}
```

## Browser integration

Implement `GET /api/pending-events` on your application backend. Authenticate its caller, derive their tenant from verified session context, enforce read permission, and use the SDK with the server-held service key. Return only authorized fields and rows. ID-based operations must verify ownership on the server before calling the ID route.

The browser calls that backend proxy using its session. It never receives the service key.

```javascript
// Browser
export async function loadPendingEvents() {
  const response = await fetch('/api/pending-events', { credentials: 'same-origin' });
  if (!response.ok) throw new Error('Unable to load pending events');
  return response.json();
}
```

## Verify the integration

Run the SDK examples against a local HTTP fixture or a disposable test service. Assert the exact route, method, filters, pagination, authentication header and write bodies. Verify rejected requests propagate failures. For a browser integration, test unauthenticated, unauthorized and cross-tenant requests against the proxy and confirm none exposes the service key.
