@issue-12
Feature: Layer naming conventions for an Apso service
  As an agent that adds custom code to a generated Apso service
  I want the custom-endpoints skill to name each layer and its naming rule
  So that the word "service" has one meaning in code and in conversation

  @e2e @smoke @positive
  Scenario: [12.1] The custom-endpoints skill has a layer table for autogen, domain and extensions
    Given the file "plugins/apso/skills/custom-endpoints/SKILL.md"
    When I read the section "## Layers and Naming"
    Then it contains a Markdown table with the header columns "Layer", "What lives here", "How to name it" and "Litmus test"
    And the table has one row for each of "`autogen/`", "`domain/`" and "`extensions/`"
    And the "`autogen/`" row says the files are regenerated from ".apsorc" and never edited by hand
    And the "`extensions/`" row names controllers, modules, guards, interceptors, filters and mappers

  @e2e @critical @positive
  Scenario: [12.2] The skill reserves "service" for the NestJS provider sense
    Given the file "plugins/apso/skills/custom-endpoints/SKILL.md"
    When I read the section "## Layers and Naming"
    Then it says "*.service.ts" is reserved for a NestJS "@Injectable()" provider
    And it lists the three meanings of "service": generated data services, domain services and any NestJS provider
    And it names the domain role suffixes "Connector", "Router", "Port", "Policy" and "Gateway"
    And it says a file in "domain/" is never named with the suffix "Service", except the cross-entity domain service in scenario 12.4
    And it gives "PaymentConnector" as the port name and "PaymentService" as the name to avoid

  @e2e @critical @negative
  Scenario: [12.3] The skill forbids framework imports in the domain layer
    Given the file "plugins/apso/skills/custom-endpoints/SKILL.md"
    When I read the "`domain/`" row of the layer table
    Then it says code in "domain/" imports nothing from "@nestjs/*" and uses no request or response object
    And it says a port in "domain/" is an interface and its concrete adapter lives in "extensions/"
    And the litmus test asks "could this run without Nest/HTTP?"
    And it says code that needs Nest or HTTP goes in "extensions/"

  @e2e @regression @edge-case
  Scenario: [12.4] The skill states the allowed cross-entity domain service exception
    Given the file "plugins/apso/skills/custom-endpoints/SKILL.md"
    When I read the section "## Layers and Naming"
    Then it says a cross-entity domain service is allowed in "domain/" and may use the suffix "Service"
    And it gives one permitted example with its class name and file path, such as "CheckoutService" in "src/domain/checkout.service.ts"
    And it says the path "domain/" tells it apart from a generated data service
    And it says to prefer a role name when one is clearer

  @e2e @critical @positive
  Scenario: [12.5] An architecture reference defines the layers and the skill links to it
    Given the file "plugins/apso/references/architecture/layer-naming.md"
    When I read the file
    Then it defines "autogen/", "domain/" and "extensions/" with the same naming rules as the skill table
    And it explains why the generator forces "*.service.ts" in the data layer
    And "plugins/apso/skills/custom-endpoints/SKILL.md" links to "../../references/architecture/layer-naming.md"
    And the linked path resolves to an existing file from the skill directory

  @e2e @critical @negative
  Scenario: [12.6] No example in the skill puts a Service file or a Nest import in domain/
    Given the file "plugins/apso/skills/custom-endpoints/SKILL.md"
    When I read the directory tree in the section "## Extension Structure"
    Then the tree shows "src/domain/" next to "src/autogen/" and "src/extensions/"
    And the tree shows at least one role-named port file under "src/domain/", such as "payment.connector.ts"
    And no line under "src/domain/" in that tree ends with ".service.ts"
    And no code block whose path comment starts with "// src/domain/" contains "@nestjs/"

  @e2e @regression @positive
  Scenario: [12.7] The skill description triggers on layer and naming questions
    Given the file "plugins/apso/skills/custom-endpoints/SKILL.md"
    When I read the "description" value in the YAML frontmatter
    Then it contains the trigger phrases "layer naming", "domain layer" and "where does this code go"
    And the frontmatter keeps "name: custom-endpoints" and "category: api"

  @e2e @critical @positive
  Scenario: [12.8] The plugin version is higher than before and the same in every manifest
    Given the repo after the change
    When I read the version in "plugins/apso/.claude-plugin/plugin.json", "plugins/apso/.cursor-plugin/plugin.json", "plugins/apso/package.json" and the "apso" entry of ".claude-plugin/marketplace.json"
    Then each version is the same X.Y.Z value
    And that value is "0.10.0" or a higher semver by numeric comparison of each field
    And "python3 -m json.tool" succeeds on each of those files

  @e2e @regression @positive
  Scenario: [12.9] The custom-endpoints eval still passes
    Given the "claude" CLI is on PATH and signed in
    When I run "sh scripts/pre-commit-evals.sh custom-endpoints-override" from the repo root with CLAUDECODE=1
    Then the command exits with code 0
    And if the "claude" CLI is not on PATH the check prints "SKIP 12.9: claude CLI unavailable" instead of passing
    And if the eval fails or the CLI is not signed in the check prints a line that starts with "FAIL 12.9"

  @e2e @critical @negative
  Scenario: [12.10] The skill introduction agrees with the three-layer model
    Given the file "plugins/apso/skills/custom-endpoints/SKILL.md"
    When I read the text before the section "## Layers and Naming"
    Then it does not say that all custom code lives in "src/extensions/"
    And it says Nest adapters go in "src/extensions/" and framework-free business logic and ports go in "src/domain/"
    And it says "apso generate" overwrites only "autogen/" and preserves "extensions/" and "domain/"
