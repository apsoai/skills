@issue-3
Feature: Python wiring for the domain-events skill
  As an agent that adds domain events to a Python Apso service
  I want the domain-events skill to tell me how to install and wire apso-domain-events
  So that I use the library and do not write the outbox engine by hand

  Background:
    Given the file "plugins/apso/skills/domain-events/SKILL.md"

  @e2e @smoke @positive
  Scenario: [3.1] The skill has a "Wire it up (Python)" section that installs apso-domain-events
    When I read the section "### Step 8: Wire it up (Python)"
    Then the section comes after "### Step 7: Wire it up (TypeScript)"
    And it contains a bash block with the command "pip install 'apso-domain-events~=0.1.0'"
    And it names the extras "[kafka]", "[aws]" and "[fastapi]"
    And it tells the agent to add "apso-domain-events~=0.1.0" and "psycopg[binary]" to the "dependencies" list in "pyproject.toml"

  @e2e @critical @positive
  Scenario: [3.2] The Python section calls register_domain_events with the opted-in entities
    When I read the section "### Step 8: Wire it up (Python)"
    Then it contains a python block that calls "register_domain_events(" with "entities=EVENT_EMITTING_ENTITIES"
    And it imports "EVENT_EMITTING_ENTITIES" from "app.autogen.events.event_emitting_entities"
    And it says "apso generate" writes "app/autogen/events/event_emitting_entities.py" from the ".apsorc" "emitEvents" flags
    And it says to create the "events" table from "apso_domain_events.Base.metadata" or an Alembic migration
    And the Alembic path names "target_metadata", "alembic revision --autogenerate" and "alembic upgrade head"
    And it says the "events" table must exist before the relay starts

  @e2e @critical @positive
  Scenario: [3.3] The Python section gives the relay a sync engine and starts it in the lifespan
    When I read the section "### Step 8: Wire it up (Python)"
    Then it says the relay uses a sync "Session", so "register_domain_events" gets a sync "Engine" or "sessionmaker" and not the template's "AsyncEngine"
    And it shows the sync URL made from "DATABASE_URL" with "+asyncpg" changed to "+psycopg"
    And its python block starts the poller with "events.relay.start()" and stops it with "await events.relay.stop()" inside the FastAPI "lifespan"
    And it says FastAPI does not call "app=" startup handlers when the app sets "lifespan"
    And the block calls "await events.relay.stop()" before "await engine.dispose()"

  @e2e @critical @positive
  Scenario: [3.4] The Python section says bulk Query.update(), Query.delete() and Core execute() skip ORM events
    When I read the section "### Step 8: Wire it up (Python)"
    Then it says "Query.update()", "Query.delete()" and Core "execute()" skip the "before_flush" hook and write no event
    And it says "session.execute(update(...))" and "session.execute(delete(...))" skip the hook too
    And it tells the agent to change those rows through the ORM session or to add the event explicitly in the same transaction

  @e2e @critical @negative
  Scenario: [3.5] The Python section has no hand-written outbox model, session listener or relay stub
    When I read the section "### Step 8: Wire it up (Python)"
    Then it does not contain "__tablename__"
    And it does not contain "event.listen("
    And it does not contain "def process_pending"
    And it does not contain "class DomainEventRelay"

  @e2e @critical @positive
  Scenario: [3.6] The Python section configures delivery and the contract
    When I read the section "### Step 8: Wire it up (Python)"
    Then it contains "EVENTS_DESTINATION=webhook", "EVENTS_WEBHOOK_URL" and "EVENTS_WEBHOOK_SECRET"
    And it shows a mapper that subclasses "DefaultDomainEventMapper" and passes it as "mapper="
    And it shows a semantic event written with "session.add(DomainEvent(" in the same session as the state change
    And the example does the state change and the "session.add(DomainEvent(" before one "commit()"
    And it says the generated service methods commit inside, so a semantic event goes in "app/extensions/" code that owns the commit

  @e2e @regression @negative
  Scenario: [3.7] The "Wire it up (TypeScript)" section stays without change
    When I compare the section "### Step 7: Wire it up (TypeScript)" with the same section on "origin/main"
    Then the two sections are identical

  @e2e @regression @edge-case
  Scenario: [3.8] The Related Work entry for Python points to the new section
    When I read the section "## Related Work"
    Then the "Python / SQLAlchemy" entry names the PyPI package "apso-domain-events" and points to "Step 8"
    And the introduction does not send Python readers only to "Related Work"

  @e2e @critical @positive
  Scenario: [3.9] The Python wiring code compiles and imports names the library exports
    Given a temporary virtual environment with "apso-domain-events==0.1.0" installed from PyPI
    When I extract each python block of the section "### Step 8: Wire it up (Python)"
    Then "python3 -m py_compile" succeeds on each block
    And each name the blocks import from "apso_domain_events" exists in that installed package

  @e2e @regression @positive
  Scenario: [3.10] The TypeScript domain-events eval still passes
    When I run "sh scripts/pre-commit-evals.sh domain-events-orders"
    Then the command exits 0

  @e2e @critical @positive
  Scenario: [3.11] The plugin version is the same in every manifest and higher than 0.9.2
    Given the repo after the change
    When I read the version in "plugins/apso/.claude-plugin/plugin.json", "plugins/apso/.cursor-plugin/plugin.json", "plugins/apso/package.json" and the "apso" entry of ".claude-plugin/marketplace.json"
    Then each version is the same X.Y.Z value
    And that value is a higher semver than "0.9.2"
    And "python3 -m json.tool" succeeds on each of those files

  @e2e @critical @positive
  Scenario: [3.12] The documented wiring writes one event in the same transaction and the relay publishes it
    Given a temporary virtual environment with "apso-domain-events==0.1.0" installed from PyPI
    And a sync SQLite engine with an "Order" model and the "events" table
    And "register_domain_events" is called with that engine, "entities=[Order]" and the section's mapper subclass
    When I add an "Order" and commit the session
    Then the "events" table has 1 row with "type" "order.created" and "status" "pending"
    When I add a second "Order" and roll back the session
    Then the "events" table still has 1 row
    When I call "events.relay.process_pending()" with a test destination
    Then the row has "status" "published"
    And the test removes the listener with "unregister_capture(events.capture_listener)"

  @e2e @regression @edge-case
  Scenario: [3.13] The Python section states the limits of before_flush capture
    When I read the section "### Step 8: Wire it up (Python)"
    Then it says to call "register_domain_events" one time for each process, because each call adds one more global listener
    And it says "to_payload" runs before the INSERT, so a "created" payload has no database-generated "id" or server default
    And it tells the agent to set ids in Python, for example with "uuid.uuid4()", when consumers need the id in the payload
