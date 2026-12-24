---
name: domain-events
category: integrations
description: Add reliable event emission to a service — transactional outbox, CRUD-lifecycle events, semantic transition events, and config-selected delivery (webhook/Kafka/SQS/EventBridge). Installs and wires the @apso/domain-events library (TypeScript) or the go/domainevents library (Go / GORM). Triggers on "emit events", "event triggering", "domain events", "publish events on change", "transactional outbox", "webhook events", "no silent writes".
---

# Domain Events

Add reliable event emission to an Apso service. The goal is one invariant:
**every state change emits an event, and the event stream is complete — no silent writes.**

Getting this right is mostly about *durability* (the event must not be lost if the
process dies) and *taste* (which events to emit, and what shape they take). This skill
covers both. The mechanism is language-agnostic; the worked example is TypeScript /
TypeORM (the reference Apso target). For Python/SQLAlchemy, Step 8 installs and wires
`apso-domain-events`. Go/GORM also has its own steps in Step 8.

> **The durable spine + delivery is a LIBRARY, not generated code.** The engine ships as
> [`@apso/domain-events`](https://github.com/apsoai/apso-packages) (per the [Apso Distribution
> Model](../../references/architecture/distribution-model.md)). Opting an entity into
> `emitEvents` in `.apsorc` makes the CLI emit a tiny **manifest** of opted-in entities
> (`autogen/events/event-emitting.entities.ts`); you `npm install @apso/domain-events@^0.1.0` and
> wire `DomainEventsModule.forRoot({ entities })`. **This skill installs + wires the library
> — it never reimplements the engine** (the library is the consistency anchor). Your job is
> the *contract* (the mapper) and *semantic* events; delivery is env config. Steps 2–5 are the
> conceptual model behind the library — read them to understand it; Step 7 is what you actually do.
> For a **Go / GORM** service the library is
> [`github.com/apsoai/apso-packages/go/domainevents`](https://github.com/apsoai/apso-packages/tree/main/go/domainevents),
> the manifest is `EventEmittingModels`, and **Step 8** is what you do.

## What You Get

A service where:
- Every create/update/delete on an opted-in entity writes a durable event **in the same
  database transaction** as the state change (the transactional-outbox pattern).
- A relay publishes those events after commit, **at-least-once**, with retry/backoff, on a
  self-contained schedule (no extra scheduler dependency).
- Delivery is selected at runtime (`EVENTS_DESTINATION`): webhook (Standard Webhooks signed),
  Kafka, SQS, or EventBridge — fan out to several at once.
- Consumers can **dedupe** on a stable event id.
- Mechanical CRUD events (`product.created`) and explicit semantic events
  (`payment_intent.succeeded`) both flow through the same durable spine.
- The public event contract never leaks internal or vendor-specific shapes.

## The Core Problem: the Dual-Write

The naive approach — commit the DB change, then publish the event — has a fatal gap:

```
BEGIN; UPDATE order SET status='fulfilled'; COMMIT;
  ↳ process crashes here
publish("order.fulfilled")   ← never runs. Event lost. State changed silently.
```

For a ledger, payments, or any audit-critical system this is unacceptable. The fix is the
**transactional outbox**: write the event into an `events` table **inside the same
transaction** as the state change. Either both land or neither does. A separate relay
reads the table and publishes after commit. Delivery is now decoupled from the write and
can retry safely.

```
BEGIN;
  UPDATE order SET status='fulfilled';
  INSERT INTO events (type, payload, status) VALUES ('order.fulfilled', …, 'pending');
COMMIT;                       ← atomic: state + event together
--- later, out of band ---
relay: SELECT … WHERE status='pending' → publish → mark 'published'
```

## How I Work

### Step 1: Decide the emission mechanism

Two ways to emit, with different guarantees:

| Mechanism | Same-txn? | Has request context? | Use for |
|-----------|-----------|----------------------|---------|
| **ORM lifecycle subscriber** (TypeORM `EntitySubscriber`) | **Yes** — hooks receive the active transaction's manager | No | The durable spine — CRUD-lifecycle events |
| **Post-commit HTTP interceptor** | No (fires at request boundary, after commit) | Yes (user, request id) | Enrichment only, when you accept the durability gap |

**Default to the subscriber for durability** (this is what the library uses). Use an
interceptor only when you genuinely need request context *and* can tolerate the dual-write
gap (rare for event-critical data).

### Step 2: The outbox + same-transaction subscriber (what the library does)

The subscriber's `afterInsert` / `afterUpdate` / `afterRemove` hooks receive
`event.manager` — the manager bound to the *active transaction*. Writing the outbox row
through it is same-txn, atomic with the state change.

This is exactly what `@apso/domain-events` implements (you don't write it — read it as the
conceptual model):

```typescript
// Inside @apso/domain-events — shown for understanding, NOT to hand-copy.
@EventSubscriber()
export class DomainEventSubscriber implements EntitySubscriberInterface {
  // Skip the outbox table or we recurse forever; only opted-in entities emit.
  private async emit(event: InsertEvent<any> | UpdateEvent<any> | RemoveEvent<any>, action: string) {
    const name = event.metadata.name;
    if (name === 'DomainEvent' || !this.isEmitting(name)) return;   // recursion guard + scope
    const repo = event.manager.getRepository(DomainEvent);          // SAME transaction
    await repo.insert({
      type: this.mapper.eventType(name, action),                   // overridable mapper
      payload: this.mapper.toPayload(event.entity, action),
      status: 'pending',
      attempts: 0,
    });                                                             // uuid PK → consumer dedupe key
  }
}
```

```typescript
@Entity('events')
@Index(['status', 'created_at'])            // relay polling hot path
export class DomainEvent {
  @PrimaryGeneratedColumn('uuid') id: string;  // stable id → consumer dedupe key
  @Column() type: string;                      // "domain.entity.action"
  @Column('jsonb') payload: unknown;
  @Column({ default: 'pending' }) status: 'pending' | 'published' | 'failed';
  @Column({ default: 0 }) attempts: number;
  @CreateDateColumn({ type: 'timestamptz' }) created_at: Date;
  @Column({ type: 'timestamptz', nullable: true }) publishedAt: Date | null;
}
```

**Critical caveats (the library handles the first two; you own the rest):**
- The subscriber **skips the `events` table** and only fires for entities you opted in —
  no infinite recursion.
- Raw `QueryBuilder` `.update()` / `.delete()` and bulk operations **bypass subscribers**.
  Any code path that must emit events has to go through the entity manager, or emit
  explicitly. Document this loudly.
- Register `DomainEventsModule` **per DataSource** if the service has multiple (the
  subscriber auto-registers on the default DataSource; named ones need wiring).

### Step 3: Distinguish lifecycle events from semantic events

Not every meaningful event maps to a CRUD verb.

- **Lifecycle (mechanical):** inferred from entity + operation — `product.created`,
  `user.updated`. The subscriber emits these automatically. Cheap, complete, low-meaning.
- **Semantic (transition):** business-meaningful transitions that don't map 1:1 to a verb
  — `payment_intent.succeeded`, `order.fulfilled`, `subscription.canceled`. A row UPDATE
  can't tell you *which* transition happened. **Emit these explicitly** from your
  service/use-case code, writing to the **same `events` table** through the active
  transaction's manager.

Rule of thumb: if a consumer cares about *the meaning of the change* (not just "the row
changed"), it's a semantic event and you emit it by hand.

### Step 4: Design the taxonomy and envelope (your contract — override the mapper)

- **Naming:** `domain.entity.action` (e.g. `billing.invoice.paid`). Consistent, filterable,
  greppable.
- **Stable ids:** the `events.id` uuid. Consumers dedupe on it under at-least-once delivery.
- **Map at the boundary.** Do **not** publish your internal entity shape or a vendor's shape
  (e.g. Stripe objects) directly — that couples every consumer to your internals. Set the
  public type taxonomy and payload by **providing your own `DomainEventMapper`** under the
  `DOMAIN_EVENT_MAPPER` token (the default uses `entity.action` + the entity as-is). The
  mapper is your contract; the table is not.

### Step 5: Delivery (config, not code)

The library's `DomainEventRelay` drains `status='pending'` rows on a self-contained poller
and fans each out to the **active destinations**, selected at runtime:
- `EVENTS_DESTINATION=webhook` (Standard Webhooks HMAC-signed POST to `EVENTS_WEBHOOK_URL`),
  `kafka`, `sqs`, `eventbridge`, or a comma-list to fan out.
- On success → `published` + `publishedAt`; on failure → `attempts++`, then `failed` past
  `MAX_ATTEMPTS`.
- **At-least-once, and with multiple destinations the relay re-sends to all on retry — so
  consumers MUST dedupe on `event.id`.**

You normally don't write delivery code — pick a destination via env and set its vars. You
*can* override the mapper for payload/type, and (rarely) subclass the relay.

### Step 6: Where things live

- The **engine** (subscriber, relay, adapters, poller) lives in `@apso/domain-events`
  (node_modules) — updated via `npm update`, not regeneration.
- The CLI generates only the **manifest** (`autogen/events/event-emitting.entities.ts`) from
  your `.apsorc` `emitEvents` flags.
- **Your code** owns: the `forRoot(...)` wiring, the mapper override (contract), explicit
  semantic emits, and env config. None of it is overwritten by `apso generate`.

### Step 7: Wire it up (TypeScript)

1. **Signal in `.apsorc`** — opt entities in:
   ```jsonc
   {
     "emitEvents": true,                          // global default (optional)
     "entities": [
       { "name": "Order", "fields": [/* … */] },  // inherits global → emits
       { "name": "AuditLog", "emitEvents": false } // per-entity opt-out
     ]
   }
   ```
   Effective per entity = `entity.emitEvents ?? <top-level emitEvents> ?? false`.

2. **Generate the manifest** — `apso generate` writes `src/autogen/events/event-emitting.entities.ts`
   exporting `EVENT_EMITTING_ENTITIES` (the opted-in entity classes). No engine code is generated.

3. **Install the library** — `npm install @apso/domain-events@^0.1.0` (current published version; the caret takes patch releases).

4. **Wire it** — in your app module:
   ```typescript
   import { DomainEventsModule } from '@apso/domain-events';
   import { EVENT_EMITTING_ENTITIES } from './autogen/events/event-emitting.entities';

   @Module({
     imports: [
       DomainEventsModule.forRoot({ entities: EVENT_EMITTING_ENTITIES }),
       // … your other modules
     ],
   })
   export class AppModule {}
   ```
   Optionally pass `{ mapper: MyMapper, pollIntervalMs: 5000 }`.

5. **Configure delivery (env)** — e.g. `EVENTS_DESTINATION=webhook`, `EVENTS_WEBHOOK_URL=…`,
   `EVENTS_WEBHOOK_SECRET=whsec_…` (webhook needs no extra dependency; Kafka/SQS/EventBridge
   pull their client lib only when activated).

6. **Customize the contract** — provide your own `DomainEventMapper` (Step 4) and emit
   **semantic events** (Step 3) from business code via the active transaction's manager.

**Division of labor: the library owns the mechanism + transports; you own the contract and
the semantic events.**

### Step 8: Wire it up (Python)

The Python engine ships as [`apso-domain-events`](https://pypi.org/project/apso-domain-events/) on PyPI
(source: `python/packages/domain-events` in apsoai/apso-packages). The steps mirror Step 7. Install
and wire the library; do not write the outbox model, the session hook or the relay yourself.

1. **Signal in `.apsorc`** — the same `emitEvents` flags as Step 7, step 1.

2. **Generate the manifest** — `apso generate` writes `app/autogen/events/event_emitting_entities.py`
   from the `.apsorc` `emitEvents` flags. It exports `EVENT_EMITTING_ENTITIES` (the opted-in model
   classes). No engine code is generated.

3. **Install the library** — the relay needs a sync Postgres driver, and the template has only `asyncpg`:
   ```bash
   pip install 'apso-domain-events~=0.1.0' 'psycopg[binary]'
   ```
   Webhook delivery needs no extra. Add an extra only for the destination you use: `[kafka]`
   (confluent-kafka), `[aws]` (boto3, for SQS and EventBridge) or `[fastapi]`, for example
   `pip install 'apso-domain-events[aws]~=0.1.0'`. A local `pip install` does not reach a new
   deploy, so also add `"apso-domain-events~=0.1.0"` and `"psycopg[binary]"` (with any extra you
   use) to the `dependencies` list in `pyproject.toml`.

4. **Wire it** — in `app/main.py`:
   ```python
   import os
   from contextlib import asynccontextmanager

   from fastapi import FastAPI
   from sqlalchemy import create_engine

   from apso_domain_events import Base as DomainEventsBase
   from apso_domain_events import register_domain_events

   from app.autogen.events.event_emitting_entities import EVENT_EMITTING_ENTITIES
   from app.database import DATABASE_URL, Base, engine
   from app.extensions.events_mapper import AppEventMapper

   # The relay reads and updates events with a sync Session, so it gets its own
   # sync engine on the same database. The app keeps its AsyncEngine.
   sync_engine = create_engine(DATABASE_URL.replace("+asyncpg", "+psycopg"))

   # Module level: this runs one time for each process.
   events = register_domain_events(
       sync_engine,
       entities=EVENT_EMITTING_ENTITIES,
       mapper=AppEventMapper(),
       poll_interval=5.0,
   )


   @asynccontextmanager
   async def lifespan(app: FastAPI):
       async with engine.begin() as conn:
           if os.getenv("DATABASE_SYNC", "false").lower() == "true":
               await conn.run_sync(Base.metadata.create_all)
           # The events table. Remove this line when an Alembic migration creates it.
           await conn.run_sync(DomainEventsBase.metadata.create_all)
       events.relay.start()
       yield
       await events.relay.stop()
       await engine.dispose()
       sync_engine.dispose()
   ```
   - **Sync engine.** The relay uses a sync `Session` from `sessionmaker(bind=...)`, so
     `register_domain_events` gets a sync `Engine` or `sessionmaker`, not the template's
     `AsyncEngine` from `app/database.py`. Capture is a global `Session` `before_flush` listener, so
     writes through the app's `AsyncSession` still emit.
   - **Poller in the lifespan.** The template's `app/main.py` sets `lifespan=`. The library's `app=` option adds
     `on_event` startup and shutdown handlers, and FastAPI does not call `app=` startup handlers when
     the app sets `lifespan`. So do not pass `app=`. Start
     the poller with `events.relay.start()` and stop it with `await events.relay.stop()` inside the
     lifespan, and stop it before `await engine.dispose()`.
   - **Register one time.** Call `register_domain_events` one time for each process. Each call adds one
     more global listener, so a second call writes every event twice, and `relay.stop()` does not
     remove the listener. Tests remove it with `unregister_capture(events.capture_listener)`.

5. **Create the `events` table** — the table must exist before the relay starts. Either create it from
   `apso_domain_events.Base.metadata` in the lifespan (above), or use an Alembic migration: in
   `alembic/env.py` set `target_metadata = [Base.metadata, DomainEventsBase.metadata]`, then run
   `alembic revision --autogenerate -m "add events table"` and `alembic upgrade head`.

6. **Configure delivery (env)** — the same names as Step 5: `EVENTS_DESTINATION=webhook`,
   `EVENTS_WEBHOOK_URL=…`, `EVENTS_WEBHOOK_SECRET=whsec_…`. Kafka uses `EVENTS_KAFKA_BROKERS` and
   `EVENTS_KAFKA_TOPIC`; SQS and EventBridge use `AWS_REGION` with `EVENTS_SQS_QUEUE_URL` or
   `EVENTS_EVENTBRIDGE_BUS`.

7. **Customize the contract** — subclass `DefaultDomainEventMapper` and pass it as `mapper=` (above):
   ```python
   # app/extensions/events_mapper.py
   from apso_domain_events import DefaultDomainEventMapper

   # The public payload fields for each entity. An entity not listed sends only its id.
   PUBLIC_FIELDS = {
       "Order": ("id", "status", "total"),
   }


   class AppEventMapper(DefaultDomainEventMapper):
       def event_type(self, entity_name: str, action: str) -> str:
           return super().event_type(entity_name, action)  # "order.created"

       def to_payload(self, entity, action: str):
           columns = super().to_payload(entity, action)
           fields = PUBLIC_FIELDS.get(type(entity).__name__, ("id",))
           return {name: columns.get(name) for name in fields}
   ```
   `to_payload` runs in `before_flush`, before the INSERT. So a `created` payload has no
   database-generated `id` (the CLI makes integer ids autoincrement) and no server default. When
   consumers need the id in the payload, set it in Python before `add`, for example `Order(id=uuid.uuid4(), ...)`. A
   column `default=uuid.uuid4` runs at the INSERT, too late for the payload.

   Emit a **semantic event** with `session.add(DomainEvent(...))` in the same session as the state
   change, before the one commit. The generated service methods commit inside
   (`await self.db.commit()`), so a semantic event goes in `app/extensions/` code that owns the
   commit, not around a generated service call:
   ```python
   # app/extensions/orders.py
   from apso_domain_events import DomainEvent
   from sqlalchemy.ext.asyncio import AsyncSession

   from app.autogen.models.order import Order


   async def fulfill_order(session: AsyncSession, order_id) -> Order:
       order = await session.get(Order, order_id)
       order.status = "fulfilled"
       session.add(DomainEvent(type="order.fulfilled", payload={"id": str(order.id)}))
       await session.commit()  # the state change and both events commit together
       return order
   ```
   The flush also writes the lifecycle `order.updated` event, because `Order` is opted in.

**SQLAlchemy caveat (the Python form of the raw `QueryBuilder` caveat in Step 2):** bulk
`Query.update()`, `Query.delete()` and Core `execute()` skip the `before_flush` hook and write no
event. ORM-enabled `session.execute(update(...))` and `session.execute(delete(...))` skip the hook too.
Change those rows through the ORM session (load, change, flush), or add the event explicitly with
`session.add(DomainEvent(...))` in the same transaction.

### Step 8: Wire it up (Go)

For a Go / Gin / GORM service, install the Go library `go/domainevents` and register it
with the CLI manifest. **Never reimplement the engine in Go: do not write an outbox struct,
a GORM model hook (`AfterCreate`, `AfterUpdate`, `AfterSave`, `AfterDelete`), a
`db.Callback()` registration or a relay.** The library contains them. Step 7 is for
TypeScript only: in a Go answer, do not name or install the npm package. Steps 2 to 5 are
the model; in Go the library uses GORM callbacks in place of a TypeORM subscriber.

1. **Signal in `.apsorc`**: opt entities in with `emitEvents`, as in Step 7, item 1.

2. **Generate the manifest**: `apso generate` writes `autogen/events/event_emitting_entities.go`
   (package `events`, import `app/autogen/events`). It exports `EventEmittingModels` (the
   opted-in model values) and `EventEmittingEntityNames`. No engine code is generated.

3. **Install the library**:
   ```bash
   go get github.com/apsoai/apso-packages/go/domainevents@v0.1.0
   go mod tidy
   ```
   The library needs Go 1.24 and `gorm.io/gorm` v1.31.1 or later. If `go.mod` declares
   older versions (the Go service template pins GORM v1.30.0), `go get` raises them.

4. **Register it** in `cmd/main.go`, once, after `gorm.Open` and before the routes:
   ```go
   import (
       "app/autogen/events"
       "github.com/apsoai/apso-packages/go/domainevents"
   )

   handle, err := domainevents.Register(db, domainevents.Options{
       Entities:    events.EventEmittingModels,
       AutoMigrate: true, // creates the events table
   })
   if err != nil {
       log.Fatalf("domain events: %v", err)
   }

   // … routes, srv.ListenAndServe in a goroutine …

   <-quit // the template waits here for SIGINT or SIGTERM
   if err := srv.Shutdown(shutdownCtx); err != nil {
       log.Printf("Server forced to shutdown: %v", err)
   }
   handle.Stop() // stops the relay poller and waits for it to exit
   ```
   Call `handle.Stop()` in the shutdown path, after the signal wait. Do not rely on
   `defer handle.Stop()` alone: a deferred call does not run after `log.Fatal` or
   `os.Exit`, or when SIGTERM ends a process that has no signal handler. Optional
   `Options` fields: `Mapper` (your contract, item 7), `PollInterval` (default 5s) and
   `ProcessLimit` (rows per drain, default 50).

5. **Configure delivery (env)**: the same variables as TypeScript. `EVENTS_DESTINATION=webhook`
   with `EVENTS_WEBHOOK_URL` and `EVENTS_WEBHOOK_SECRET=whsec_…`; `kafka` with
   `EVENTS_KAFKA_BROKERS` and `EVENTS_KAFKA_TOPIC`; `sqs` with `AWS_REGION` and
   `EVENTS_SQS_QUEUE_URL`; `eventbridge` with `AWS_REGION` and `EVENTS_EVENTBRIDGE_BUS`. A
   comma list fans out. An unknown `EVENTS_DESTINATION` value makes `Register` return an
   error. If it is unset, nothing is delivered and events stay `pending`.

6. **Write opted-in entities inside `db.Transaction`**:
   ```go
   err := db.Transaction(func(tx *gorm.DB) error {
       return tx.Create(&order).Error
   })
   ```
   Reason: v0.1.0 writes the event row after GORM commits its default transaction. A plain
   `db.Create` or `db.Save` is not atomic with its event: the order can commit and the
   event insert can then fail. Inside `db.Transaction`, a failed event insert rolls the
   order back. The generated CRUD services write outside a transaction
   (`s.db.WithContext(ctx).Create(&item)`), so they have this gap until a fixed library
   release. Wrap each write that must not lose its event.

7. **Customize the contract and emit semantic events**: implement the `domainevents.Mapper`
   interface (`EventType(entityName, action string) string` and
   `ToPayload(entity any, action string) any`) and pass it as `Options.Mapper`. Write a
   semantic event with `tx.Create` inside the same `db.Transaction` as the state change:
   ```go
   err := db.Transaction(func(tx *gorm.DB) error {
       if err := tx.Model(&order).Update("status", "paid").Error; err != nil {
           return err // also emits the lifecycle event order.updated
       }
       payload, err := json.Marshal(map[string]any{"orderId": order.ID, "total": order.Total})
       if err != nil {
           return err
       }
       return tx.Create(&domainevents.DomainEvent{Type: "order.paid", Payload: payload}).Error
   })
   ```
   The library sets the event `id` (a uuid). Delivery is at least once, so consumers
   dedupe on the event `id`.

**Go caveats** (from `go/domainevents/capture.go`):
- Raw SQL through `Exec` or `Raw` emits no event. Emit explicitly on those paths, with
  `tx.Create(&domainevents.DomainEvent{...})` in the same transaction.
- A bulk `Model(&Order{}).Where(...).Updates(...)` or `Where(...).Delete(&Order{})` emits
  one event whose payload is the `Model(...)` value, not one event for each matched row.
  That value is often an empty `Order` with no id. The generated Delete handlers use this
  form. Load the rows and save or delete them one by one, or emit explicitly.
- Do not use `Session{SkipHooks: true}` on an opted-in entity. The library callback still
  runs, but the event insert inherits `SkipHooks`, so `DomainEvent.BeforeCreate` does not
  set the `id`. The insert then fails or stores an empty id.
- Go compiles the Kafka (`segmentio/kafka-go`) and AWS SDK v2 packages into every binary,
  also a webhook-only binary. The library calls them only for an active destination.
  (TypeScript loads them only when they are activated.)
- Call `Register` once for each `*gorm.DB` that writes opted-in entities.

## Quick Reference

- **Durability lever:** events are written in the *same transaction* as the state change. The library guarantees this; everything else is secondary.
- **Subscriber for lifecycle, explicit emits for semantic** — both to the same `events` table.
- **Stable event id** → consumer dedupe (delivery is at-least-once; multi-destination amplifies duplicates).
- **Override the mapper** to set your public taxonomy + payload — never leak internal/vendor shapes.
- **Delivery is env config** (`EVENTS_DESTINATION`), not code.
- **Document the raw-query bypass**; register per DataSource if multiple.
- **Install + wire the library — never hand-reimplement the engine.**
- **Go:** `go get github.com/apsoai/apso-packages/go/domainevents@v0.1.0`, then `domainevents.Register(db, domainevents.Options{Entities: events.EventEmittingModels})`, write opted-in entities inside `db.Transaction`, and call `handle.Stop()` on shutdown (Step 8).

## Related Work

- **`@apso/domain-events`** (TypeScript) — the engine this skill installs: [apsoai/apso-packages](https://github.com/apsoai/apso-packages) (`typescript/packages/domain-events`).
- **CLI manifest** — `apso generate` emits `EVENT_EMITTING_ENTITIES` instead of the engine ([apsoai/cli#91](https://github.com/apsoai/cli/issues/91)). Supersedes the earlier generated-engine approach (cli#79/#80).
- **Python / SQLAlchemy** — [`apso-domain-events`](https://pypi.org/project/apso-domain-events/) on PyPI (`python/packages/domain-events` in the same monorepo); Step 8 installs and wires it. Tracked at apsoai/cli#81.
- **Go / GORM** — `github.com/apsoai/apso-packages/go/domainevents` (tag `go/domainevents/v0.1.0`), wired in Step 8 with the CLI manifest `EventEmittingModels` (apsoai/cli#82).
- Architecture rationale: [Apso Distribution Model](../../references/architecture/distribution-model.md).

## Related Skills

- `audit-trail` — track who changed what and when (a specialized, query-oriented sibling of the outbox)
- `notification-system` — in-app notifications, often a *consumer* of domain events
- `workflow-state` — state machines whose transitions are the canonical source of semantic events
- `custom-endpoints` — where explicit semantic emits live alongside business logic


## When you're done

After editing `.apsorc`, run `apso schema validate --local` (or the `validate_schema` MCP tool), fix every error, and run it again until it passes. If `apso` is missing or older than 0.50, run `npx -y @apso/cli@^1.4 schema validate --local`. If no check could run, say so in your report instead of calling the schema valid.
