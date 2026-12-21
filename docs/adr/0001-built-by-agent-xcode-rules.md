# AdminPilot is built by agent-xcode's rules

AdminPilot was made by `agent-xcode new` (skeleton 41), choosing macOS and the native (AppKit) UI, and is built by the rules of `agent-xcode --help`: its logic in `Packages/AdminPilotKit`, which imports no UI framework and is tested on the host; its project generated from `project.yml` by XcodeGen; its screens held by render tests across the matrix of `agent-xcode help render`; and `./gate.sh` as the definition of "may land".

## Considered Options

- **Start from Xcode's own template**: it commits the project file, has no package for the logic and no render tests, and its gate would be written by hand.

## Consequences

What the skeleton chose is recorded in `agent-xcode.toml`. A decision that departs from agent-xcode's rules is recorded here, as a decision of its own.
