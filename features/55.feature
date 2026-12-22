@issue-55
Feature: Update @apso/cli fallback ranges from ^0.59 to ^1.4
  As an agent that runs Apso skills without a global apso CLI
  I want every @apso/cli fallback range in plugins/apso to match the current npm release
  So that fallback commands and the MCP server run @apso/cli 1.x instead of 0.59.x

  @e2e @smoke @positive
  Scenario: [55.1] Update every @apso/cli@^0.59 pin in plugins/apso to @apso/cli@^1.4
    Given the repo after the change
    When I run "rg --hidden -n '@apso/cli@\\^1\\.4' plugins/apso"
    Then the search finds 18 matches across 17 files
    And the matched file list equals exactly "plugins/apso/.mcp.json", "plugins/apso/hooks/check-cli.sh" and the 15 SKILL.md files with fallback commands
    And "plugins/apso/skills/auth-setup/SKILL.md" contains 2 matches

  @e2e @critical @positive
  Scenario: [55.2] Emit the @apso/cli@^1.4 fallback range from check-cli.sh when apso is absent
    Given a PATH that does not contain an "apso" executable
    When I run "sh plugins/apso/hooks/check-cli.sh"
    Then the hook exits with code 0
    And stdout is valid JSON
    And "hookSpecificOutput.additionalContext" contains "npx -y @apso/cli@^1.4 <command>"
    And "sh -n plugins/apso/hooks/check-cli.sh" exits with code 0

  @e2e @critical @positive
  Scenario: [55.3] The plugin version is higher than before and the same in every manifest
    Given the repo after the change
    When I read the version in "plugins/apso/.claude-plugin/plugin.json", "plugins/apso/.cursor-plugin/plugin.json", "plugins/apso/package.json" and the "apso" entry of ".claude-plugin/marketplace.json"
    Then each version is the same X.Y.Z value
    And that value is "0.9.2" or a higher semver by numeric comparison of each field
    And "python3 -m json.tool" succeeds on each of those files

  @e2e @critical @negative
  Scenario: [55.4] Reject any remaining @apso/cli 0.x pin under plugins/apso
    Given the repo after the change
    When I run "rg --hidden -n '@apso/cli@\\^?0\\.' plugins/apso"
    Then the command finds no matches

  @e2e @regression @negative
  Scenario: [55.5] Emit no output from check-cli.sh when apso is on PATH
    Given a temporary directory with an executable "apso" stub first on PATH
    When I run "sh plugins/apso/hooks/check-cli.sh"
    Then the hook exits with code 0
    And stdout is empty
    And stderr is empty

  @e2e @regression @edge-case
  Scenario: [55.6] Keep minimum CLI version text accurate for schema validate and apso test access
    Given the repo after the change
    When I inspect the validation note in each of the 15 SKILL.md files that reference "schema validate --local" with a fallback
    Then each file states the minimum CLI version as "0.50"
    And in "plugins/apso/skills/auth-setup/SKILL.md" it says "apso test access" needs "@apso/cli" 0.49.0 or later

  @e2e @critical @security
  Scenario: [55.7] Prevent .mcp.json and check-cli.sh from selecting a 0.x @apso/cli package
    Given the repo after the change
    When I read "mcpServers.apso.args[0]" from "plugins/apso/.mcp.json" and the npx package specifier from "plugins/apso/hooks/check-cli.sh"
    Then "python3 -m json.tool" succeeds on "plugins/apso/.mcp.json"
    And both specifiers equal "@apso/cli@^1.4"
    And neither specifier matches the regex "@apso/cli@\\^?0\\."

  @e2e @critical @positive
  Scenario: [55.8] Verify npm resolution and published CLI commands for @apso/cli@^1.4
    Given network access to the npm registry is available
    When I query "npm view '@apso/cli@^1.4' version --json" and "npm view @apso/cli versions --json"
    Then the "^1.4" range matches the highest published "1.x" version
    And "npx -y @apso/cli@^1.4 schema validate --local" exits 0 on a valid fixture and non-zero on an invalid fixture
    And "npx -y @apso/cli@^1.4 test access --help" exits 0
    And "npx -y @apso/cli@^1.4 mcp serve" answers stdio "initialize" and "tools/list"
    And if the npm registry is unavailable the check prints "SKIP 55.8: npm registry unavailable" instead of passing
