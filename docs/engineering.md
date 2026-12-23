# Engineering rules

Nap Time's project rules. The project rules win over the `swift-ios` profile and the shared rules.

## Logging

- **One log subsystem.** Each `Logger` uses the subsystem `nl.clearblocks.naptime` and a category for its area, such as `FamilyStore` or `SleepTimer`. Source: `Store/FamilyStore.swift`, `App/SleepTimerController.swift`.

## Store and CloudKit

- **Debug-only schema run.** Each CloudKit write of the schema run, such as `initializeCloudKitSchema` and the save and delete of the throwaway share, sits inside `#if DEBUG`. Source: `docs/adr/0011-cloudkit-schema-only-grows.md`, `scripts/test_debug_only_schema_calls.py`.

## Tests and CI

- **Test mode is the same on every run.** Test mode uses an in-memory store, seed data, a fixed clock, and every `…Enabled` flag of `AppMode` false. A new system integration gets its own flag in `AppMode`, off in test mode. Source: `docs/adr/0003-ci-screenshots.md`, `Packages/Core/Sources/Core/AppMode.swift`.
- **A screenshot per entry point.** A new screen or entry point gets a screenshot from `NapTimeUITests`. A view that a UI test cannot open is rendered to PNG with `ImageRenderer`. Source: `docs/adr/0003-ci-screenshots.md`, `UITests/EntryPointTests.swift`.
- **Keep the Screenshots skip list true.** A script that the `Screenshots` job runs is in `JOB_SCRIPTS` of `scripts/ci_changes.py`, with a test. Source: `docs/adr/0003-ci-screenshots.md`, `scripts/ci_changes.py`.
- **CI pins its actions and tools.** Each remote `uses:` in `.github/` names a full commit SHA with its version in a comment. Each tool that CI downloads, such as Swift, SwiftLint, XcodeGen, and jscpd, takes its version from the repo. System packages come from the fixed runner image. Source: `scripts/test_ci_workflow.py`, `.xcodegen-version`, `.swiftlint-version`.
- **One installer for pinned release tools.** A script in `scripts/` that downloads a pinned release asset fetches it and checks its SHA-256 through one shared helper in `scripts/`, and does not repeat the download and checksum steps. Source: lesson, https://github.com/vanoostrum/nap-time/pull/48
- **Python scripts use the standard library.** A Python script in `scripts/` imports only the Python standard library and other scripts in `scripts/`, and its tests are `test_*.py` files in `scripts/` that `python3 -m unittest discover -s scripts` runs. Source: `scripts/ci_changes.py`, `scripts/test_ci_changes.py`, `scripts/verify.sh`.
- **One git helper for scripts.** A script in `scripts/` runs git and turns paths repo-relative through the helpers in `scripts/git_files.py`, and does not define its own `git()` or path helper. A test helper that only adds the test identity to `git_files.git` meets this rule. One exception runs git directly: `test_release_workflow.py`, whose test sets `user.useConfigOnly` on purpose to show that the release step must set its own identity. Source: lesson, https://github.com/vanoostrum/nap-time/pull/35
- **One home for shared test helpers.** A helper that two Core test files need lives in `Packages/Core/Tests/CoreTests/Sleep+Fixtures.swift`, not as a private copy in each file. Source: lesson, https://github.com/vanoostrum/nap-time/pull/40
- **Scan Swift through swift_names.** A script or script test in `scripts/` that reads Swift source scans it with `scripts/swift_names.py`, and does not count brackets or match declarations with its own regex. Source: Findings log #3, https://github.com/vanoostrum/nap-time/pull/50
- **Build test sleeps with the shared fixtures.** A Core test that builds a sleep from an ISO 8601 string uses `ended` or `runningSleep` from `Packages/Core/Tests/CoreTests/Sleep+Fixtures.swift`, not an inline `Sleep(...)` or a private builder. A sleep that is built from a `Date` value or with a fixed id is not covered. Source: Findings log #8, https://github.com/vanoostrum/nap-time/pull/53

## In CLAUDE.md

These rules are in `CLAUDE.md`. Each bullet links its line.

- **Unknown skills.** [CLAUDE.md line 7](../CLAUDE.md?plain=1#L7)
- **Every change through craft.** [CLAUDE.md line 9](../CLAUDE.md?plain=1#L9)
- **XcodeGen project.** [CLAUDE.md line 13](../CLAUDE.md?plain=1#L13)
- **Logic in Core.** [CLAUDE.md line 14](../CLAUDE.md?plain=1#L14)
- **Store in NapTimeStore.** [CLAUDE.md line 15](../CLAUDE.md?plain=1#L15)
- **Test seam:** [CLAUDE.md line 16](../CLAUDE.md?plain=1#L16)
- **swift format lint.** [CLAUDE.md line 17](../CLAUDE.md?plain=1#L17)
- **No third-party Swift packages.** [CLAUDE.md line 18](../CLAUDE.md?plain=1#L18)
- **Xcode and Swift versions together.** [CLAUDE.md line 19](../CLAUDE.md?plain=1#L19)
- **No personal data.** [CLAUDE.md line 20](../CLAUDE.md?plain=1#L20)
