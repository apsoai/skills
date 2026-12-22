@issue-52
Feature: Close the case and rootFolder gaps in the autogen guard
  As an agent that works on an Apso service with the apso plugin
  I want the guard to block case variants of generated paths and to read a rootFolder value on the next line
  So that my edit to a generated file is not lost at the next apso generate

  Background:
    Given the hook script "plugins/apso/hooks/guard-autogen.sh"
    And a temporary project directory that holds a file ".apsorc"

  @api @critical @negative
  Scenario: [52.1] Block Edit on a case variant of src/autogen on a case-insensitive filesystem
    Given the temporary project directory is on a case-insensitive filesystem
    When I send the hook a PreToolUse input with tool_name "Edit" and file_path "<project>/src/Autogen/User/User.service.ts"
    Then the hook exits with code 2
    And stderr contains "src/Autogen/User/User.service.ts"
    And stderr contains "apso generate"
    When I send the hook a PreToolUse input with tool_name "Edit" and file_path "<project>/SRC/AUTOGEN/x.ts"
    Then the hook exits with code 2
    And stderr contains "SRC/AUTOGEN/x.ts"
    And stderr contains "src/extensions/"

  @api @regression @negative
  Scenario: [52.2] Block Write on a case variant of a custom rootFolder autogen directory on a case-insensitive filesystem
    Given the temporary project directory is on a case-insensitive filesystem
    And the ".apsorc" file sets "rootFolder" to "Lib"
    When I send the hook a PreToolUse input with tool_name "Write" and file_path "<project>/lib/AUTOGEN/User/User.entity.ts"
    Then the hook exits with code 2
    And stderr contains "lib/AUTOGEN/User/User.entity.ts"
    And stderr contains "Lib/extensions/"

  @api @regression @edge-case
  Scenario: [52.3] Allow Edit on a case variant path that is a different directory on a case-sensitive filesystem
    Given the temporary project directory is on a case-sensitive filesystem
    When I send the hook a PreToolUse input with tool_name "Edit" and file_path "<project>/src/Autogen/User/User.service.ts"
    Then the hook exits with code 0
    And stderr is empty

  @api @critical @negative
  Scenario: [52.4] Block Edit under a custom rootFolder when the rootFolder value starts on the next line
    Given the ".apsorc" file holds the "rootFolder" key on one line and the value "lib" on the next line
    When I send the hook a PreToolUse input with tool_name "Edit" and file_path "<project>/lib/autogen/User/User.entity.ts"
    Then the hook exits with code 2
    And stderr contains "lib/autogen/User/User.entity.ts"
    And stderr contains "lib/extensions/"
    When the ".apsorc" file holds the "rootFolder" key, the colon and the value "lib" on three separate lines with CRLF line ends
    And I send the hook the same input again
    Then the hook exits with code 2

  @api @regression @positive
  Scenario: [52.5] Allow Edit under lib/extensions when the rootFolder value starts on the next line
    Given the ".apsorc" file holds the "rootFolder" key on one line and the value "lib" on the next line
    When I send the hook a PreToolUse input with tool_name "Edit" and file_path "<project>/lib/extensions/billing/billing.service.ts"
    Then the hook exits with code 0
    And stderr is empty

  @api @regression @edge-case
  Scenario: [52.6] Allow Edit under a custom folder when rootFolder is not a top-level string
    Given one run for each ".apsorc" content: "rootFolder" set to the number 5, to null, to the list ["lib"], to the object {"path": "lib"}, and "rootFolder" "lib" only inside an entity object
    When I send the hook a PreToolUse input with tool_name "Edit" and file_path "<project>/lib/autogen/x.ts" in each run
    Then the hook exits with code 0 for each input
    When I send the hook a PreToolUse input with tool_name "Edit" and file_path "<project>/src/autogen/x.ts" in each run
    Then the hook exits with code 2 for each input

  @api @regression @positive
  Scenario: [52.7] The plugin version is higher than before and the same in every manifest
    Given the repo after the change
    When I read the version in "plugins/apso/.claude-plugin/plugin.json", "plugins/apso/.cursor-plugin/plugin.json", "plugins/apso/package.json" and the "apso" entry of ".claude-plugin/marketplace.json"
    Then each version is the same X.Y.Z value
    And that value is "0.9.1" or a higher semver by numeric comparison of each field
    And "python3 -m json.tool" succeeds on each of those files

  @api @regression @positive
  Scenario: [52.8] The checks for issue 49 still pass
    Given the repo after the change
    When I run "sh features/49.test.sh" from the repo root
    Then the command exits with code 0
    And no output line starts with "FAIL"
