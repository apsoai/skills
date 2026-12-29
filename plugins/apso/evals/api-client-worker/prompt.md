Our Apso service is written in TypeScript and hosted on Apso Cloud. It has the entities `Decision` (status: pending, approved, rejected; created_at) and `WebhookEvent` (type, created_at).

Write a Node worker in TypeScript at `src/worker.ts` that calls the Apso API:

1. Read the pending decisions, oldest first, 50 at a time, until there are none left. Each one goes through `decide(decision)`, which I already have in `./decide` and which saves the new status itself.
2. Then log the 20 newest webhook events.

Print the final file. Then tell me which environment variables to set, and whether each one goes on the worker or on the Apso service.
