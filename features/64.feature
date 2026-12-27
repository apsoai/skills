@issue-64
Feature: Update @apso/cli pins to ^2.1 for field-encryption support
  As an agent that runs Apso skills without a global apso CLI
  I want every required @apso/cli pin in plugins/apso to resolve to ^2.1
  So that fallback commands and the MCP server use a CLI release with encrypted and blindIndex support

  @e2e @smoke @positive
  Scenario: [64.1] Update every @apso/cli@^1.4 pin in plugins/apso to @apso/cli@^2.1
    Given the repo after the change
    When I run "rg --hidden -n '@apso/cli@\\^2\\.1' plugins/apso"
    Then the search finds 18 matches across 17 files
    And the matched file list equals exactly "plugins/apso/.mcp.json", "plugins/apso/hooks/check-cli.sh" and the 15 SKILL.md files with fallback commands
    And "plugins/apso/skills/auth-setup/SKILL.md" contains 2 matches

  @e2e @critical @positive
  Scenario: [64.2] Emit the @apso/cli@^2.1 fallback range from check-cli.sh when apso is absent
    Given a PATH that does not contain an "apso" executable
    When I run "sh plugins/apso/hooks/check-cli.sh"
    Then the hook exits with code 0
    And stdout is valid JSON
    And "hookSpecificOutput.additionalContext" contains "npx -y @apso/cli@^2.1 <command>"
    And "sh -n plugins/apso/hooks/check-cli.sh" exits with code 0

  @e2e @critical @positive
  Scenario: [64.3] The plugin version is higher than before and the same in every manifest
    Given the repo after the change
    When I read the version in "plugins/apso/.claude-plugin/plugin.json", "plugins/apso/.cursor-plugin/plugin.json", "plugins/apso/package.json" and the "apso" entry of ".claude-plugin/marketplace.json"
    Then the four versions are equal, match "X.Y.Z" and are higher than "0.10.2" by numeric comparison of each field
    And "python3 -m json.tool" succeeds on each of those files
    And "sh scripts/check-versions.sh" exits 0 and prints only that version on stdout

  @e2e @regression @negative
  Scenario: [64.4] Reject any remaining @apso/cli 0.x or 1.x pin under plugins/apso
    Given the repo after the change
    When I run "rg --hidden -n '@apso/cli@\\^?[01]\\.' plugins/apso"
    Then the command finds no matches

  @e2e @regression @negative
  Scenario: [64.5] Detect a stale required CLI pin in a temporary copy
    Given a temporary copy of the 17 required pin files where "plugins/apso/.mcp.json" contains "@apso/cli@^1.4"
    When I run the pin check in "features/64.test.mjs" against that copy
    Then the pin check fails
    And its error names "plugins/apso/.mcp.json" and "@apso/cli@^1.4"

  @e2e @regression @negative
  Scenario: [64.6] Emit no output from check-cli.sh when apso is on PATH
    Given a temporary directory with an executable "apso" stub first on PATH
    When I run "sh plugins/apso/hooks/check-cli.sh"
    Then the hook exits with code 0
    And stdout is empty
    And stderr is empty

  @e2e @regression @edge-case
  Scenario: [64.7] Keep minimum CLI version text accurate for schema validate and apso test access
    Given the repo after the change
    When I inspect the validation note in each of the 15 SKILL.md files that reference "schema validate --local" with a fallback
    Then each file states the minimum CLI version as "0.50"
    And in "plugins/apso/skills/auth-setup/SKILL.md" it says "apso test access" needs "@apso/cli" 0.49.0 or later

  @e2e @critical @security
  Scenario: [64.8] Prevent .mcp.json and check-cli.sh from selecting a pre-2.0 @apso/cli package
    Given the repo after the change
    When I read "mcpServers.apso.args[0]" from "plugins/apso/.mcp.json" and the npx package specifier from "plugins/apso/hooks/check-cli.sh"
    Then "python3 -m json.tool" succeeds on "plugins/apso/.mcp.json"
    And both specifiers equal "@apso/cli@^2.1"
    And neither specifier matches the regex "@apso/cli@\\^?[01]\\."
    And "plugins/apso/hooks/check-cli.sh" does not match the regex "@apso/cli@\\^?[01]\\."

  @e2e @critical @positive
  Scenario: [64.9] Verify npm resolution and field-encryption validation for @apso/cli@^2.1
    Given network access to the npm registry is available with Node.js 22 or later
    And bounded npm fetch, subprocess, and MCP response deadlines are configured with process-group cleanup
    When I query "npm view '@apso/cli@^2.1' version --json" and "npm view @apso/cli versions --json"
    Then the "^2.1" range matches the highest published "2.x" version
    And "npx -y @apso/cli@^2.1 schema validate --local" exits 0 on the tenant-scoped valid encryption fixture
    And "npx -y @apso/cli@^2.1 schema validate --local" exits non-zero and prints "FIELD_ENCRYPTION" and "blindIndex requires encrypted: true" on the negative fixture derived by removing "encrypted"
    And "npx -y @apso/cli@^2.1 test access --help" exits 0
    And "npx -y @apso/cli@^2.1 mcp serve" answers stdio "initialize" and "tools/list" with "validate_schema"
    And the MCP "validate_schema" tool passes on the valid encryption fixture
    And the MCP "validate_schema" tool returns "isError: true" with "FIELD_ENCRYPTION" and "blindIndex requires encrypted: true" on the negative fixture

  @e2e @critical @negative
  Scenario: [64.10] Fail release validation when manifest versions disagree or do not increase
    Given a temporary copy of "scripts/check-versions.sh" and the four manifests where "plugins/apso/package.json" has version "99.99.99"
    When I run the copied "scripts/check-versions.sh"
    Then it exits 1
    And its stderr contains "::error::" and "package.json=99.99.99"
    And the version check in "features/64.test.mjs" fails when all four manifests remain at base version "0.10.2"
