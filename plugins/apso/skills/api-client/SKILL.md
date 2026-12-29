---
name: api-client
category: api
description: Connect an app, worker, backend, script or frontend to an Apso service with `@apso/sdk`, or with plain HTTP and PostgREST query syntax. Covers list, filter, pagination, create, update, delete, route names per language, API keys on Apso Cloud, and user tokens in a browser. Use before you write any fetch, axios or curl call to an Apso API, and when such a call returns 400, 401 or 404. Triggers on "call the Apso API", "connect frontend to Apso", "query Apso from a worker", "use @apso/sdk", "fetch from my Apso service", "Apso API client", "expected op.value", "x-api-key".
---

# API Client

Call a generated Apso service from other code. In TypeScript or JavaScript, use `@apso/sdk` 2.x for every generated CRUD route. Write a raw HTTP call only for a custom route in `src/extensions/`, for a partial update, or from another language.

## Create the client

```bash
npm install @apso/sdk@^2.0.0
```

```typescript
// src/apso.ts (server only)
import { createClient } from '@apso/sdk';

export const apso = createClient({
  baseURL: process.env.APSO_API_URL!,
  apiKey: process.env.APSO_API_KEY!,
});
```

## Use the exact route name

The name you pass to `entity()` is the route path. Do not guess it: read it in the service's OpenAPI page (`/_docs`) or in the generated controller or router.

| Service language | Route for entity `WebhookEvent` | `baseURL` | `entity()` name |
|---|---|---|---|
| TypeScript | `/WebhookEvents` | `https://host` | `WebhookEvents` |
| Python | `/api/webhookevents` | `https://host/api` | `webhookevents` |
| Go | `/api/webhook-events` | `https://host/api` | `webhook-events` |

## CRUD with the SDK

```typescript
// List: returns { data, count, total, page, pageCount }
const page = await apso
  .entity('Decisions')
  .select(['id', 'status', 'created_at'])
  .where({ status: 'pending', score: { $gte: 50 } })
  .orderBy({ created_at: 'ASC' })
  .limit(50)
  .page(1)
  .findMany<{ data: Decision[]; total: number; pageCount: number }>();

const one = await apso.entity('Decisions').where({ id: 42 }).findOne<Decision>();
const created = await apso.entity('Decisions').create<Decision>({ status: 'pending', score: 70 });
await apso.entity('Decisions').where({ id: 42 }).update({ status: 'approved', score: 70 });
await apso.entity('Decisions').where({ id: 42 }).remove();
```

- `update()` sends `PUT`. On TypeScript and Python services this replaces the record, so send every required field. To change some fields only, send a `PATCH` (see below).
- `update()` and `remove()` need `where({ id })`. Generated services have no bulk update or delete by filter, so do not use `from().update()` or `from().delete()`.
- `page()` needs `limit()`. The default limit is 25. The maximum is 100 on TypeScript services and 200 on Python and Go services.
- If a loop changes the field it filters on, read page 1 again each time. A higher page skips rows, because the changed rows leave the list.
- Load a relation with `join(['author'])`. A filter on `author.name` needs that join.
- `apso.from('Decisions').select('id').eq('status', 'pending')` is the Supabase-style form. It returns `{ data, error }` and does not throw.
- A 401 or 403 throws `ApsoAuthError` with `status`, `message` and `requestId`.

## Plain HTTP: PostgREST syntax

Generated services accept PostgREST queries. The common wrong forms return 400.

| Goal | Send | Do not send |
|---|---|---|
| Filter | `?status=eq.pending` | `?status=pending` |
| Page | `?limit=50&offset=100` | `?page=3&limit=50` |
| Sort | `?order=created_at.desc` | `?sort=created_at&order=desc` |
| Any of several values | `?status=in.(pending,failed)` | `?status=pending,failed` |
| Text search | `?title=ilike.*launch*` | `?search=launch` |
| Either condition | `?or=(status.eq.open,score.gte.50)` | `?filter=...` |
| Load a relation | `?select=*,author(id,name)` | `?include=author` |

A list response is a bare JSON array. To get the total, send `Prefer: count=exact` and read `Content-Range` (`0-49/120`). A partial page then has status 206, which is a success.

```typescript
// Partial update of a generated route
const res = await fetch(`${process.env.APSO_API_URL}/Decisions/42`, {
  method: 'PATCH',
  headers: { 'content-type': 'application/json', 'x-api-key': process.env.APSO_API_KEY! },
  body: JSON.stringify({ status: 'approved' }),
});
if (!res.ok) throw new Error(`Apso ${res.status}: ${await res.text()}`);
```

## Custom routes

Call a hand-written route in `src/extensions/` with `fetch`. Its path and query parameters are what the controller declares, so PostgREST syntax does not apply. Do not use `apso.get(path, params)` for custom routes: it encodes `params` as PostgREST filters (`batchId=eq.123`), sends `X-Crud-Dialect: postgrest`, and accepts no per-request headers or `RequestInit` options such as Next.js `cache: 'no-store'`. See the `custom-endpoints` skill to write one.

## Credentials

| Caller | Credential |
|---|---|
| Worker, backend, scheduled job | The service's API key as `apiKey`, from a server environment variable or secret manager |
| Browser or mobile app | The signed-in user's token as `accessToken: () => getToken()`, or a call to your own backend that holds the key |

An API key is a service caller: it reads and writes the rows of every tenant and skips role checks. Never put it in a browser or mobile bundle, which includes `NEXT_PUBLIC_*`, `VITE_*` and `EXPO_PUBLIC_*` variables. A backend that uses the key must check the user and filter by tenant itself.

### Where the key comes from

- **Apso Cloud:** create the key on the service's **API Keys** page and set it in the app that calls the service. **Never set `APSO_API_KEY` as a variable of the hosted service.** The gateway checks each key and passes a signed token that the service verifies with `APSO_SERVICE_TOKEN_JWKS_URL`. If the service has its own `APSO_API_KEY`, it checks that value first, and it refuses the keys from the API Keys page.
- **Local or self-hosted:** set `APSO_API_KEY` in the service's environment, and give callers the same value. `apso dev` creates one in `.env`.

In the calling app, `APSO_API_KEY` is only a variable name for the key it sends. That use is correct.

## When a call fails

| Response | Likely cause |
|---|---|
| 400 `expected op.value` | A filter without an operator: write `status=eq.pending` |
| 400 on `page`, `sort`, `filter` or `join` | Old query syntax: use `offset`, `order`, `column=op.value` and `select` |
| 401 on Apso Cloud with a new key | `APSO_API_KEY` is set on the hosted service, or the call skips the gateway URL |
| 403 | The user's role or tenant does not permit the request |
| 404 on a list | Wrong route name: see the table above |

## When you're done

1. Call `GET /health`, then one list with `limit=1`, against the real service.
2. Search the client code for `page=`, `sort=` and filters without an operator.
3. Confirm that no browser code contains the API key.
