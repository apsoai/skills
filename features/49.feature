@issue-49
Feature: Block Edit and Write on generated autogen paths
  As an agent that works on an Apso service with the apso plugin
  I want a PreToolUse hook to block my Edit and Write calls on generated files
  So that I change .apsorc and run apso generate, and my change is not lost at the next generate

  Background:
    Given the hook script "plugins/apso/hooks/guard-autogen.sh"
    And a temporary project directory that holds a file ".apsorc"

  @api @smoke @negative
  Scenario: [49.1] Block Edit on a file under src/autogen
    When I send the hook a PreToolUse input with tool_name "Edit" and file_path "<project>/src/autogen/User/User.service.ts"
    Then the hook exits with code 2
    And stderr contains "src/autogen/User/User.service.ts"
    And stderr does not contain "<project>"

  @api @critical @negative
  Scenario: [49.2] Block Write on a file under app/autogen in a Python project
    When I send the hook a PreToolUse input with tool_name "Write" and file_path "<project>/app/autogen/models/user.py"
    Then the hook exits with code 2
    And stderr contains "app/autogen/models/user.py"
    And stderr contains "app/extensions/"

  @api @critical @negative
  Scenario: [49.3] Block Write on a file under autogen in a Go project
    When I send the hook a PreToolUse input with tool_name "Write" and file_path "<project>/autogen/handlers/user.go"
    Then the hook exits with code 2
    And stderr contains "autogen/handlers/user.go"

  @api @critical @positive
  Scenario: [49.4] Allow Edit on a file under src/extensions
    When I send the hook a PreToolUse input with tool_name "Edit" and file_path "<project>/src/extensions/billing/billing.service.ts"
    Then the hook exits with code 0
    And stderr is empty

  @api @critical @positive
  Scenario: [49.5] Allow Write on a file outside the generated directories
    When I send the hook a PreToolUse input with tool_name "Write" and file_path "<project>/README.md"
    Then the hook exits with code 0
    And stderr is empty

  @api @regression @positive
  Scenario: [49.6] Block message names .apsorc, apso generate and the extensions directory
    When I send the hook a PreToolUse input with tool_name "Edit" and file_path "<project>/src/autogen/User/User.entity.ts"
    Then the hook exits with code 2
    And stderr contains ".apsorc"
    And stderr contains "apso generate"
    And stderr contains "overwrites"
    And stderr contains "src/extensions/"

  @api @regression @edge-case
  Scenario: [49.7] Allow Edit under autogen in a project with no .apsorc
    Given a second temporary project directory with no file ".apsorc" in it or above it
    When I send the hook a PreToolUse input with tool_name "Edit" and file_path "<second project>/src/autogen/x.ts"
    Then the hook exits with code 0

  @api @critical @positive
  Scenario: [49.8] hooks.json registers the guard for Edit and Write
    Given the file "plugins/apso/hooks/hooks.json"
    When I read the "PreToolUse" entries
    Then one entry has the matcher "Edit|Write" and a "hooks" list with one item of "type" "command" and "command" "sh \"${CLAUDE_PLUGIN_ROOT}/hooks/guard-autogen.sh\""
    And the "SessionStart" entry for "check-cli.sh" is unchanged
    And "python3 -m json.tool" succeeds on the file

  @api @critical @positive
  Scenario: [49.9] The plugin version is 0.9.0 or later and the same in every manifest
    Given the repo after the change
    When I read the version in "plugins/apso/.claude-plugin/plugin.json", "plugins/apso/.cursor-plugin/plugin.json", "plugins/apso/package.json" and the "apso" entry of ".claude-plugin/marketplace.json"
    Then each version is the same X.Y.Z value
    And that value is "0.9.0" or a higher semver
    And "python3 -m json.tool" succeeds on each of those files

  @api @critical @negative
  Scenario: [49.10] Block a generated file in a worktree whose parent directory is named autogen
    Given the project directory is "<tmp>/autogen/worktree" and holds a file ".apsorc"
    When I send the hook a PreToolUse input with tool_name "Edit" and file_path "<tmp>/autogen/worktree/src/autogen/x.ts"
    Then the hook exits with code 2
    And stderr contains "src/autogen/x.ts"

  @api @regression @edge-case
  Scenario: [49.11] Allow paths that only look like a generated directory
    When I send the hook a PreToolUse input with tool_name "Edit" and each file_path "<project>/src/extensions/autogen/helper.ts", "<project>/src/autogen-helpers/x.ts" and "<project>/src/autogen.ts"
    Then the hook exits with code 0 for each input

  @api @regression @negative
  Scenario: [49.12] Block a path that reaches src/autogen through dot segments
    When I send the hook a PreToolUse input with tool_name "Write" and file_path "<project>/src/extensions/../autogen/new/x.ts"
    Then the hook exits with code 2
    And stderr contains "src/autogen/new/x.ts"

  @api @regression @negative
  Scenario: [49.13] Block a generated directory under a custom rootFolder
    Given the ".apsorc" file sets "rootFolder" to "lib"
    When I send the hook a PreToolUse input with tool_name "Edit" and file_path "<project>/lib/autogen/User/User.entity.ts"
    Then the hook exits with code 2
    And stderr contains "lib/extensions/"

  @api @regression @edge-case
  Scenario: [49.14] Read the right fields from a multi-line input with text that looks like a field
    When I send the hook a multi-line PreToolUse input with "tool_input" before "tool_name", file_path "<project>/src/extensions/my file.ts" and content that holds the text "\"file_path\": \"<project>/src/autogen/x.ts\""
    Then the hook exits with code 0
    When I send the hook a multi-line PreToolUse input with tool_name "Write", file_path "<project>/src/autogen/x.ts" and content that holds the text "\"file_path\": \"<project>/README.md\""
    Then the hook exits with code 2

  @api @regression @edge-case
  Scenario: [49.15] Fail open on other tools and on input the hook cannot read
    When I send the hook a PreToolUse input with tool_name "Read" and file_path "<project>/src/autogen/x.ts"
    Then the hook exits with code 0
    When I send the hook an empty input
    Then the hook exits with code 0
    When I send the hook the input "not json"
    Then the hook exits with code 0
