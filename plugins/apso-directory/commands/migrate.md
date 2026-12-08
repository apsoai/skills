---
description: "Plan a safe, zero-data-loss schema evolution and migration for an existing Apso service."
---

Use the `schema-migration` skill to plan and execute a safe schema change for:

$ARGUMENTS

Follow this workflow:
1. Inspect the current `.apsorc` and identify whether the requested change is additive, a rename, a type change, a split/merge, or a destructive drop.
2. Flag any operation that risks data loss, lock contention, or breaking existing rows (making nullable columns required, removing enum values, adding unique constraints on dirty data).
3. Produce the updated `.apsorc` changes and the safe expand-backfill-contract migration sequence using `apso migrate`.
4. List verification queries to confirm row counts and data integrity after running the migration.
