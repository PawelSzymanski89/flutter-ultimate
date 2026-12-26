# Flutter Ultimate

[![CI](https://github.com/PawelSzymanski89/flutter-ultimate/actions/workflows/ci.yml/badge.svg)](https://github.com/PawelSzymanski89/flutter-ultimate/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)
[![Flutter](https://img.shields.io/badge/Flutter-3.x%2B-02569B?logo=flutter)](https://flutter.dev)
[![Dart](https://img.shields.io/badge/Dart-3.x%2B-0175C2?logo=dart)](https://dart.dev)
[![Agent Skills](https://img.shields.io/badge/Format-Agent%20Skills-blue.svg)](https://agentskills.io)
[![Buy Me a Coffee](https://img.shields.io/badge/Buy%20Me%20a%20Coffee-cygan-FFDD00?logo=buymeacoffee&logoColor=black)](https://buymeacoffee.com/cygan)

Not a widget library and not an app starter. Flutter Ultimate is three things in one repository:

- a set of Flutter / Dart rules for an AI coding agent (Claude Code plugin, also usable as an [Agent Skills](https://agentskills.io) skill): frame budget, resource disposal, `BuildContext` after `await`, Dart 3 state modeling, privacy defaults in native manifests;
- eleven reference manuals the agent reads on demand (75 catalogued traps, a decision guide for framework APIs that are easy to misuse, and guides for GPU diagnosis, leak testing, the native bridge and accessibility);
- a Bash / PowerShell script that checks 21 of those rules in CI, with no dependencies (JSON or SARIF output).

The name is a leftover from the first version. It means "the whole trap catalog in one place", nothing more.

It is useful if you review Flutter code with an AI agent, want a cheap CI check for leaks and `BuildContext` misuse, or need a written reference for the traps. It is not useful if you are looking for widgets, templates or a starter project.

Like it? [Buy me a coffee ☕](https://buymeacoffee.com/cygan)

---

## Table of Contents

- [What the Standard Covers](#what-the-standard-covers)
- [Commands](#commands)
- [Installation](#installation)
- [Deterministic Static Code Audit](#deterministic-static-code-audit)
  - [Limitations](#limitations)
  - [Active Detectors](#active-detectors-21-rules)
  - [Running the Audit](#running-the-audit)
  - [CI and Pre-commit Examples](#ci-and-pre-commit-examples)
  - [Measured on Real Codebases](#measured-on-real-codebases)
- [Testing](#testing)
- [Roadmap](#roadmap)
- [Reference Manuals](#reference-manuals)
- [Changelog](#changelog)
- [Contributing](#contributing)
- [License](#license)

---

## What the Standard Covers

Five tenets, each backed by a reference manual. `SKILL.md` holds the workflow and routing; the manuals hold the rules. README only indexes them.

| Tenet | In one sentence | Manual |
| :--- | :--- | :--- |
| **Frame budget** | Target 16.6 ms (60 Hz) / 8.33 ms (120 Hz); keep layout thrashing, synchronous I/O and un-virtualized lists off the UI isolate. | [performance-and-rendering.md](references/performance-and-rendering.md) (P1–P40) |
| **Disposal pairing** | Every controller, subscription, timer and sink owned by a `State` is released in `dispose()`. | [memory-and-lifecycle.md](references/memory-and-lifecycle.md) (W1–W21) |
| **Async `BuildContext` safety** | No `Navigator`, `ScaffoldMessenger`, `Theme` or `setState` after an `await` without a mounted guard in between. | [memory-and-lifecycle.md](references/memory-and-lifecycle.md) (K1–K14) |
| **Dart 3 modeling** | Domain state as `sealed` hierarchies with exhaustive `switch`; a four-tier state ladder (`setState` / `ValueNotifier`, `ChangeNotifier`, Riverpod / Provider, BLoC / Cubit). | [dart3-and-architecture.md](references/dart3-and-architecture.md) |
| **Privacy-first native defaults** | Firebase Analytics and Crashlytics disabled in `AndroidManifest.xml` and `Info.plist` until the user consents. | [platform-and-security.md](references/platform-and-security.md) |

Cross-cutting manuals: [motion-and-ui.md](references/motion-and-ui.md) (physics animations, slivers, Hero, design tokens), [production-stack.md](references/production-stack.md) (`go_router`, `flutter_bloc`, `flutter_secure_storage`, `hive`), the 1.5.0 diagnosis guides [impeller-and-gpu.md](references/impeller-and-gpu.md), [testing-and-reliability.md](references/testing-and-reliability.md) and [native-bridge-and-background.md](references/native-bridge-and-background.md), and [advanced-framework-patterns.md](references/advanced-framework-patterns.md): decision tables with trust labels (Rule / Default / Trade-off / Specialist) for `LayoutBuilder` vs `MediaQuery`, `AnimatedSwitcher` keys, Provider / BLoC selectors, keep-alive vs `PageStorageKey` vs restoration, `TickerMode`, `Future.wait`, `compute` vs `Isolate.run`, `InheritedModel` and `RawGestureDetector`.

Every change that a skill rule causes in your project is signed with `// flutter-ultimate: <ID> <what changed and why>` directly above it (in the comment syntax of the file), so skill-driven edits are visible in the diff and can be reverted one by one. `<ID>` is a scanner rule ID, or `RULE` when none fits. Code you simply asked for gets no signature; changes in files that cannot carry a comment (JSON, ARB, generated or deleted files) are listed under `Unsigned changes` in the final message. Subagents started in a Flutter project get the same rules and sign their changes too.

Type `flutter-ultimate off` as the whole prompt to turn the mode off for the current session (it stays off after compaction and resume), and `flutter-ultimate on` to turn it back on. Other sessions are not affected. The separate `// flutter-ultimate:ignore <TRAP_ID> <reason>` comment silences the audit for one line.

---

## Commands

Claude Code prefixes plugin commands with the plugin name, so after installation they appear exactly as listed (type `/flutter-ultimate:` to see both):

| Command | Scope | Mechanism | Output |
| :--- | :--- | :--- | :--- |
| **`/flutter-ultimate:review`** | Working tree / diff / PR | Semantic review against `SKILL.md` and the manuals | Must-fix / should-fix / nice-to-have findings with `file:line`, verdict, frame-budget and disposal status |
| **`/flutter-ultimate:audit`** | Whole repository | Runs `scripts/audit-flutter.*`, then reviews configuration and architecture | Executive summary, grouped findings, remediation roadmap |

Both commands change no code unless you ask; applied fixes carry the `// flutter-ultimate:` signature.

---

## Installation

**Requirements:** `node` on `PATH` for the hooks (SessionStart, SubagentStart, UserPromptSubmit; without it they do nothing and the full mode is not injected). The statusline and the audit scripts need only Bash 3.2+ or PowerShell 5.1+.

### Mode A: Claude Code Plugin (Recommended)

Packaged as a standard Claude Code plugin (`.claude-plugin/plugin.json`, `.claude-plugin/marketplace.json`, `commands/`, `skills/`, `hooks/`).

**Single-step marketplace installation (Claude Code 2.1.275+):**
```bash
/plugin install flutter-ultimate --marketplace PawelSzymanski89/flutter-ultimate
```

**From a local clone (development):**
```bash
git clone https://github.com/PawelSzymanski89/flutter-ultimate.git
claude plugin install flutter-ultimate --marketplace ./flutter-ultimate
```

### Mode B: Standalone Skill Installation

Clone into an agent skills directory. This gives you `SKILL.md` and the `references/` only: the hooks (session mode, subagents, `flutter-ultimate off` / `on`), the `/flutter-ultimate:*` commands and the statusline need the plugin install from Mode A.

```bash
# project-level
mkdir -p .claude/skills
git clone https://github.com/PawelSzymanski89/flutter-ultimate.git .claude/skills/flutter-ultimate

# global
mkdir -p ~/.claude/skills
git clone https://github.com/PawelSzymanski89/flutter-ultimate.git ~/.claude/skills/flutter-ultimate
```

### Mode C: Statusline Indicator Hook

The statusline needs a stable path. A marketplace install lives in a versioned cache (`~/.claude/plugins/cache/<marketplace>/flutter-ultimate/<version>/`) that moves on every update, so do not point the statusline there. Use the global clone from Mode B:

**Windows (`~/.claude/settings.json`):**
```json
"statusLine": {
  "type": "command",
  "command": "powershell -NoProfile -ExecutionPolicy Bypass -File \"%USERPROFILE%/.claude/skills/flutter-ultimate/hooks/statusline.ps1\""
}
```

**macOS / Linux (`~/.claude/settings.json`):**
```json
"statusLine": {
  "type": "command",
  "command": "bash ~/.claude/skills/flutter-ultimate/hooks/statusline.sh"
}
```

The badge only shows that a Flutter project was detected; it does not show whether the mode was turned off with `flutter-ultimate off`.

The statusline needs no `node`. Claude Code accepts one statusLine command; to keep another statusline in front of the badge set `FLUTTER_ULTIMATE_STATUSLINE_CHAIN` to its script in the same command, e.g. `FLUTTER_ULTIMATE_STATUSLINE_CHAIN=~/.claude/my-statusline.sh bash ~/.claude/skills/flutter-ultimate/hooks/statusline.sh`.

---

## Deterministic Static Code Audit

`scripts/audit-flutter.sh` (Bash 3.2+) and `scripts/audit-flutter.ps1` (PowerShell 5.1+ / pwsh) implement the same 21 rules with the same CLI, exit codes, JSON and SARIF output, file paths, line numbers and messages. The test suite diffs their normalised output on every CI run.

### Limitations

- The scanners are text and brace-depth heuristics, **not** a Dart AST parser. Comments and string contents are ignored; unusual formatting can skew them.
- False positives and false negatives are possible. Every `K01` and `W*` message says what was and was not verified.
- **K01** scans the function body that contains the `await` (nearest non-control-flow block opener), including code after the awaited expression on the same line (`if (await confirm()) { Navigator.pop(context); }`). The awaited statement's own argument list is skipped, so callbacks inside `await showDialog(...)` are not reported; only the `else` branch of the block that holds the `await` is skipped (an `else` of an `if` that starts after the `await` is scanned); an arrow closure `() async => await x` is not scanned. A guard placed before the `await` does not count. `setState` is matched only as `State.setState`, not `something.setState(...)`; any `Navigator.<method>(...)` call counts, with or without a type argument. Files under top-level `test/` and `integration_test/` are not scanned.
- **K01 does not see**: context used in a `.then(...)` / `.catchError(...)` callback (no `await`), `context` passed as an argument to another function or helper after the `await` (`showError(context)`), context used in a method that the async function calls, and lookups other than the listed ones (`ScaffoldMessenger.maybeOf`, `Provider.of`, custom `of(context)`). Only the first unguarded use after each `await` is reported.
- **W01 / W03 / W06 / W14 / W05 / W21** read classes that extend `State<...>` or Riverpod's `ConsumerState<...>`; other bases (`HookState`, custom `State` subclasses) are not scanned. A release is matched as `x.dispose()`, `x?.dispose()` or `x!.dispose()` (same for `cancel()` / `close()`).
- **W01 / W03 / W06 / W14** treat a resource as State-owned when it is initialised at field level or assigned to a declared field; locals inside methods are ignored (clean them up with `try/finally`). A release counts only inside `dispose()` or inside a method that `dispose()` calls directly. Not tracked: anonymous `Timer(...)` / `.listen(...)` without assignment, tear-offs (`disposables.add(_c.dispose)`), bulk loops, releases delegated to mixins or managers. Use `// flutter-ultimate:ignore W01 <reason>` for those.
- **W05** reads only the body of `didChangeDependencies()`: a `?.cancel()`, `removeListener()`, `??=` or `== null` check on the same variable in that method, or a run-once flag (`if (!_done) { _done = true; ... }`), silences it. A guard that lives in a helper method is not seen. `addListener()` on a call result (`context.read<T>().addListener(...)`) is always reported, since the previous listener cannot be removed from a receiver that is not kept. **W21** counts `vsync: this` textually inside the `State` class, including a controller that is disposed and recreated (which also throws under `SingleTickerProviderStateMixin`).
- **`--respect-ignore`** knows one pair only: `K01` and the analyzer's `use_build_context_synchronously`. Other `// ignore:` comments do not silence any rule; use `// flutter-ultimate:ignore <ID>` for those.
- Treat findings as strong signals, not as proof. Verify CRITICAL findings in code review and performance findings with Flutter DevTools.

### Active Detectors (21 Rules)

| Rule ID | Severity | Category | Description |
| :--- | :--- | :--- | :--- |
| **K01** | `CRITICAL` | Async Safety | `setState`, `Navigator`, dialogs, `ScaffoldMessenger` / `Theme` / `MediaQuery` lookups or `context.*` used after an `await` in the same function without a mounted guard in between. |
| **W01** | `CRITICAL` | Memory Disposal | Controller created by a `State` without `.dispose()` on a path reachable from `dispose()`. |
| **W03** | `CRITICAL` | Memory Disposal | `StreamSubscription` without `.cancel()` reachable from `dispose()`. |
| **W06** | `CRITICAL` | Memory Disposal | `Timer` without `.cancel()` reachable from `dispose()`. |
| **W14** | `CRITICAL` | Memory Disposal | `StreamController` without `.close()` reachable from `dispose()`. |
| **W21** | `CRITICAL` | Memory Disposal | `SingleTickerProviderStateMixin` with two or more `vsync: this` (the second `Ticker` throws in debug, replaces the first in release). |
| **W05** | `HIGH` | Memory Disposal | `.listen()` / `.addListener()` inside `didChangeDependencies()` without cancelling / removing the previous registration in the same method. |
| **P03** | `LOW` | Rebuild Scoping | Helper `_buildX()` method inside a widget; a `StatelessWidget` gives an isolated rebuild boundary. |
| **P07** | `HIGH` | Rebuild Scoping | Broad `MediaQuery.of(context)` dependency; use `sizeOf`, `paddingOf`, `viewInsetsOf`. |
| **P12** | `HIGH` | Frame Budget | `Future` / `Stream` created inline in `FutureBuilder` / `StreamBuilder` inside `build()`. |
| **P19** | `HIGH` | Layout Passes | `shrinkWrap: true`; expensive when nested in a scrollable, acceptable in small bounded dialogs. |
| **P21** | `HIGH` | Layout Passes | `IntrinsicHeight` / `IntrinsicWidth` speculative layout passes. |
| **P26** | `MEDIUM` | Compositing | `Opacity` with a fractional value (literal `0.0` / `1.0`, `AnimatedOpacity`, `SliverOpacity` are ignored). |
| **P27** | `LOW` | Clipping | `ClipRRect`; prefer `BoxDecoration.borderRadius` when the child does not need clipping. |
| **P32** | `HIGH` | GC & Allocations | `Paint` or `Path` allocated inside `build()` or `paint()`. |
| **LINT-01** | `MEDIUM` | Configuration | No linter package (`flutter_lints`, `very_good_analysis`, `lints`, `solid_lints`) and no `analysis_options.yaml` include. |
| **LINT-02** | `HIGH` | Configuration | Outdated `flutter_lints` (1.x–3.x). |
| **GDPR-01..04** | `CRITICAL` | Native Privacy | Native manifests missing the disabled-by-default analytics / crashlytics flags (only when `firebase_analytics` / `firebase_crashlytics` are in `pubspec.yaml`). |

### Running the Audit

Exit codes: `0` nothing at or above the threshold, `1` a finding at or above `--fail-on` (default `CRITICAL`; `--strict` means any finding), `2` CLI error. `--json` prints `[]` for zero findings and a JSON array otherwise; `--sarif` prints a SARIF 2.1.0 document (empty `results` for zero findings) that GitHub code scanning can display. `--help` exits `0`; `--json` and `--sarif` together are a CLI error (`2`).

| Bash | PowerShell | Meaning |
| :--- | :--- | :--- |
| `--target <dir>` | `-Target <dir>` | Project root to scan (default: current directory). |
| `--json` | `-Json` | JSON array of findings. |
| `--sarif` | `-Sarif` | SARIF 2.1.0 document (exclusive with `--json`). |
| `--fail-on <severity>` | `-FailOn <severity>` | Exit `1` on a finding at or above `CRITICAL` (default), `HIGH`, `MEDIUM` or `LOW`; any other value exits `2`. |
| `--strict` | `-Strict` | Exit `1` on any finding. |
| `--disable <ID[,ID...]>` | `-Disable <ID[,ID...]>` | Leave these rules (any ID from the table above, including `GDPR-*` and `LINT-*`) out of the text, JSON and SARIF output and out of the exit code. An unknown ID exits `2`. |
| `--uri-prefix <dir>` | `-UriPrefix <dir>` | Prepend `<dir>/` to every SARIF `artifactLocation.uri` (forward slashes, no double slashes). Use it when `--target` is a subdirectory of the repository, since code scanning resolves paths from the repository root. |
| `--exclude <glob[,glob...]>` | `-Exclude <glob[,glob...]>` | Do not scan Dart files whose path relative to `--target` (forward slashes) matches a pattern: `*` matches any characters including `/`, `?` one character. Applies to Dart files only; turn `GDPR-*` and `LINT-*` off with `--disable`. An empty pattern exits `2`. |
| `--respect-ignore` | `-RespectIgnore` | Leave out `K01` where the authors silenced the analyzer's `use_build_context_synchronously` lint: `// ignore: ...` naming it on the line above the reported line, at the end of that line, or on any line of the same statement (up to the first line ending in `;`, at most 20 lines), or `// ignore_for_file: ...` naming it anywhere in the file. Off by default. |
| `--help` | `Get-Help` | Usage. |

```bash
# Bash 3.2+ (macOS system bash, Linux, Git Bash)
bash scripts/audit-flutter.sh                       # current directory
bash scripts/audit-flutter.sh --target path/to/app  # another project
bash scripts/audit-flutter.sh --json                # CI: machine-readable, exit 1 on CRITICAL
bash scripts/audit-flutter.sh --fail-on HIGH        # also block on HIGH pattern matches
bash scripts/audit-flutter.sh --strict              # block on anything
bash scripts/audit-flutter.sh --sarif > audit.sarif # GitHub code scanning (upload-sarif)
bash scripts/audit-flutter.sh --disable P27,GDPR-01 # project decided to accept these
bash scripts/audit-flutter.sh --exclude 'lib/generated/*,*.gr.dart'  # skip generated code
bash scripts/audit-flutter.sh --respect-ignore      # honour // ignore: use_build_context_synchronously for K01
```

```powershell
# PowerShell 5.1+ / pwsh
powershell -ExecutionPolicy Bypass -File scripts/audit-flutter.ps1
powershell -ExecutionPolicy Bypass -File scripts/audit-flutter.ps1 -Target path\to\app -Json -FailOn HIGH
powershell -ExecutionPolicy Bypass -File scripts/audit-flutter.ps1 -Sarif > audit.sarif
powershell -ExecutionPolicy Bypass -File scripts/audit-flutter.ps1 -Disable P27,GDPR-01
powershell -ExecutionPolicy Bypass -File scripts/audit-flutter.ps1 -Exclude 'lib/generated/*,*.gr.dart' -RespectIgnore
```

Suppress one finding with a comment on the line directly above it (for `K01`, above the line that uses the context, not above the `await`):

```dart
// flutter-ultimate:ignore W14 Global controller intentionally lives for the whole app lifecycle
final globalStore = StreamController<GlobalEvent>.broadcast();
```

### CI and Pre-commit Examples

The repository is also a GitHub Action. Pin a release tag; there is no moving `v1` tag, so you pin a specific version and update it yourself.

```yaml
# .github/workflows/flutter-ultimate.yml
# Fails on CRITICAL (fail-on) and uploads the findings to the GitHub Security tab (code scanning is free
# for public repositories; private repositories need GitHub Advanced Security).
name: Flutter Ultimate Audit
on: [push, pull_request]
permissions:
  security-events: write
  contents: read
jobs:
  audit:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - id: audit
        uses: PawelSzymanski89/flutter-ultimate@v1.11.0
        with:
          target: .                  # app/ in a monorepo, together with uri-prefix: app
          fail-on: CRITICAL
          exclude: 'lib/generated/*'
          respect-ignore: 'true'
          sarif-file: flutter-ultimate.sarif
      - if: always() && steps.audit.outputs.sarif-file != ''
        uses: github/codeql-action/upload-sarif@v3
        with:
          sarif_file: ${{ steps.audit.outputs.sarif-file }}
```

Inputs: `target` (default `.`), `fail-on` (default `CRITICAL`), `disable`, `exclude`, `respect-ignore` (`true` / `false`, default `false`), `uri-prefix`, `sarif-file` (when set, SARIF goes to that file and the step still fails according to `fail-on`; when empty, the text report goes to the log). Output: `sarif-file`.

Without a dependency on this repository, copy `scripts/audit-flutter.sh` into your app repository (it has no dependencies), then:

```yaml
# .github/workflows/flutter-ultimate.yml
name: Flutter Ultimate Audit
on: [pull_request]
jobs:
  audit:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - run: bash scripts/audit-flutter.sh --target . --json
```

```yaml
# Findings in the GitHub Security tab (code scanning is free for public repositories;
# private repositories need GitHub Advanced Security). The audit step never fails the job
# here, the SARIF levels (error / warning / note) carry the severity instead.
name: Flutter Ultimate SARIF
on: [push, pull_request]
permissions:
  security-events: write
  contents: read
jobs:
  audit:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - run: bash scripts/audit-flutter.sh --target . --sarif > flutter-ultimate.sarif || true
      - uses: github/codeql-action/upload-sarif@v3
        with:
          sarif_file: flutter-ultimate.sarif
```

```yaml
# Flutter app in a subdirectory (monorepo): scan app/, report paths from the repository root.
# Same workflow as above, only the audit step changes.
      - run: bash scripts/audit-flutter.sh --target app --sarif --uri-prefix app > flutter-ultimate.sarif || true
```

```bash
# .git/hooks/pre-commit (chmod +x); blocks the commit on CRITICAL findings
#!/usr/bin/env bash
bash scripts/audit-flutter.sh --target . >/dev/null || {
  bash scripts/audit-flutter.sh --target .
  exit 1
}
```

### Measured on Real Codebases

Two public apps, re-run for 1.5.0 after the fixes the samples produced and again with 1.8.0, 1.9.0 and 1.10.0: see [docs/case-study.md](docs/case-study.md) for per-rule counts and the manual classification of K01 / W01 samples on [LocalSend](https://github.com/localsend/localsend) and [Immich mobile](https://github.com/immich-app/immich).

A production Flutter app of 808 Dart files / 186k lines (not public) was first audited with the 1.4.0 scanner (585 findings, K01 138) and re-run with 1.5.0. On an Apple Silicon Mac the Bash scanner takes about 40 s. Numbers below are from the 1.5.0 scanner; the manual samples were read on the 1.4.0 output:

| Rule | Findings (1.5.0) | Manual sample (1.4.0 output) | Confirmed |
| :--- | ---: | :--- | :--- |
| K01 | 124 | 10 random | 8 confirmed, 2 undetermined, 0 false |
| W01 | 70 | 6 random | 6 confirmed (no `dispose()` at all) |
| P07 | 176 | | all `MediaQuery.of(context).size/padding/viewInsets` |
| P27 | 85 | | `ClipRRect`, LOW |
| P03 / P19 / P26 / P32 / P21 / P12 | 38 / 29 / 13 / 12 / 10 / 4 | | |

Three detector fixes came out of the 1.4.0 run: a crash on a `State` class whose braces never balance (string literals), callbacks inside the awaited call's own argument list reported as "after await" (previously about a quarter of K01 findings on the measured codebase), and `mounted` inside a compound condition (`if (ok && mounted)`) not recognised as a guard.

---

## Testing

```bash
/bin/bash test/run_tests.sh      # Bash suite (macOS system bash 3.2 is the reference shell)
pwsh test/run_tests.ps1          # PowerShell suite, includes Bash <-> PowerShell parity
shellcheck scripts/*.sh hooks/*.sh test/*.sh
claude plugin validate .
```

Fixtures live in `test/fixtures/`: `positive` (every detector fires at least once; the full expected output is `positive/expected.json`, compared record by record), `negative` (regression cases that must stay clean), `single` (one finding, JSON array contract), `suppression` (every finding silenced). CI runs the suites on Ubuntu, macOS (`/bin/bash`), and Windows (pwsh 7, Windows PowerShell 5.1, Git Bash). The Bash suite skips the Bash <-> PowerShell parity block when no PowerShell is installed; with `FU_REQUIRE_PWSH=1` (set in CI) that is a failure instead.

After a detector change, regenerate the expected output and review the diff: `bash scripts/audit-flutter.sh --target test/fixtures/positive --json > test/fixtures/positive/expected.json`.

`test/decisions.md` holds 21 decision scenarios for the advanced-patterns, GPU, testing and native-bridge references. They are a reviewer checklist, not an automated test: ask the agent each scenario after changing the reference and compare with the expected choice.

---

## Roadmap

Short term

- False-negative counts per rule (the case study measured false positives only).
- More regression fixtures as real-world false positives are reported.
- Scanner hygiene: `add_finding` deduplicates with a linear scan (fine at a few hundred findings, quadratic beyond); `P12` matches any `stream:` argument, not only `StreamBuilder`'s.

Medium term

- Additional scanner rules only where precision is high (candidates: `UniqueKey()` in `build()`, `addPostFrameCallback` inside `build()`).
- Decision scenarios run through an eval harness instead of by hand.
- Further manuals once verified against primary sources: startup time (TTFD, deferred components), adaptive layouts for desktop and web, offline-first and error states. Candidate detectors with acceptable precision: `WidgetsFlutterBinding.ensureInitialized()` missing before a platform call in `main()`, images in list items without `cacheWidth` / `cacheHeight`.

Long term

- An AST-based analyzer (Dart `analyzer` package or `custom_lint`) for K01 and the disposal rules, with the Bash / PowerShell scripts kept as the zero-dependency fallback.
- Fix suggestions emitted next to findings (mounted guard, `dispose()` stub).

---

## Reference Manuals

- **[references/performance-and-rendering.md](references/performance-and-rendering.md)**: Traps P1–P40 (build-method futures, layout thrashing, `MediaQuery` patterns, image memory scaling, isolates).
- **[references/memory-and-lifecycle.md](references/memory-and-lifecycle.md)**: Memory leaks W1–W21 (controller disposal, stream leaks, singleton closures) and context traps K1–K14 (async gap guards, dialog navigation, `initState` lookups), `AppLifecycleListener`.
- **[references/motion-and-ui.md](references/motion-and-ui.md)**: Physics-based animation, custom sliver geometry, Hero shuttles, design tokens.
- **[references/dart3-and-architecture.md](references/dart3-and-architecture.md)**: Sealed classes, records, pattern matching, the four-tier state ladder, clean architecture boundaries.
- **[references/production-stack.md](references/production-stack.md)**: `go_router` StatefulShellRoute and auth guards, `flutter_bloc` concurrency transformers, `flutter_secure_storage` hardware keystore options, `hive` encrypted LazyBox budgeting.
- **[references/platform-and-security.md](references/platform-and-security.md)**: Native manifest privacy flags, keyboard insets, SafeArea rules, sensitive-screen protection.
- **[references/advanced-framework-patterns.md](references/advanced-framework-patterns.md)**: Decision tables with trust labels for constraints-driven layout, `AnimatedSwitcher`, selectors, state preservation and restoration, `TickerMode`, `Future.wait`, isolates, `InheritedModel`, `RawGestureDetector`, performance overlay.
- **[references/impeller-and-gpu.md](references/impeller-and-gpu.md)**: Which thread is slow (UI build / layout / paint, raster, GPU wait), the profiling procedure, Impeller availability per platform, compositing cost as hypotheses, custom painting, fragment shaders.
- **[references/testing-and-reliability.md](references/testing-and-reliability.md)**: Leak tracking in widget tests with `leak_tracker_flutter_testing`, ownership in tests, `pumpAndSettle` and `fake_async`, pending timers, isolation between tests.
- **[references/native-bridge-and-background.md](references/native-bridge-and-background.md)**: `MethodChannel` / `EventChannel` / Pigeon, the `onListen` / `onCancel` contract, WorkManager and `BGTaskScheduler` facts, background isolates, deep link arriving before the auth state is known.
- **[references/accessibility.md](references/accessibility.md)**: What the screen reader gets from the semantics tree, a review checklist (`Semantics`, `MergeSemantics`, `ExcludeSemantics`, live regions, focus), WCAG contrast and tap-target numbers as implemented in `flutter_test` (`meetsGuideline`), text scaling with `TextScaler`, the manual pass with TalkBack / VoiceOver.

---

## Changelog

### v1.11.0 (2026-12-27)

- **Signatures**: one signature rule, identical in `SKILL.md`, `hooks/mode.md` and both commands. Only changes caused by a skill rule are signed, with a scanner rule ID or `RULE`; changes in files that cannot carry a comment are listed under `Unsigned changes`.
- **Subagents**: a `SubagentStart` hook gives subagents in a Flutter project the same rules, so they sign their changes too.
- **On / off**: `flutter-ultimate off` and `flutter-ultimate on` as the whole prompt switch the mode for the current session; the state is kept per session. The hooks now print the real plugin path instead of `${CLAUDE_PLUGIN_ROOT}`.
- **K01**: `if (x || mounted)` and `if (!mounted && x) return` no longer count as guards, a guard in a nested block covers only that block, an ignore comment silences one line only, code after `} else { return; }` is scanned, and any name before `.mounted` is accepted.
- **W rules**: `State` classes with type parameters or with `extends` on the next line are scanned.
- **Scanner input**: comments and string contents no longer affect findings. The Bash scanner exits `1` with a message when a directory cannot be read; it is about 20% slower than 1.10.0 (73 s against 60 s on Flutter's `material` sources).
- **Manuals**: `wipeOnLogout()` no longer deletes the Hive encryption key, the `OrderStatus` pattern matching example compiles, and `SKILL.md` asks to fix confirmed findings instead of reaching exit code 0.
- **Tests**: `test/fixtures/regressions` marks every expected finding in the source; both suites also cover the hooks and the signature rule.

### v1.10.0 (2026-11-20)
- **New flags**: `--respect-ignore` (`-RespectIgnore`, off by default) leaves out `K01` where the code carries the analyzer's `// ignore: use_build_context_synchronously` (alone or in a comma-separated list) on the line above the reported line, at the end of that line or on any line of the same statement (up to the first line ending in `;`, at most 20 lines), or `// ignore_for_file:` with that lint. No other rule is mapped. `--exclude <glob[,glob...]>` (`-Exclude`) skips Dart files whose path relative to `--target` matches (`*` any characters including `/`, `?` one character); an empty pattern exits `2`.
- **GitHub Action**: `action.yml` (composite, Bash) with inputs `target`, `fail-on`, `disable`, `exclude`, `respect-ignore`, `uri-prefix`, `sarif-file` and output `sarif-file`. Inputs reach the script only through environment variables. CI runs the action on Ubuntu and Windows against the negative fixture (passes), the positive fixture (fails) and with `sarif-file` (valid SARIF with results).
- **Case study**: re-run of 1.8.0, 1.9.0 and 1.10.0 on the same LocalSend and Immich commits. On LocalSend `--respect-ignore` leaves 3 of 7 K01; W05 and W21 have 0 findings on both apps, so no precision measurement on public code.
- **Deterministic order**: both scanners read Dart files sorted ordinally (case-sensitive, by code point, no locale rules) by path relative to `--target`, so the order of findings and of SARIF `results` and `rules` no longer depends on the file system (on macOS the Bash and PowerShell SARIF used to differ); the positive fixture adds `lib/Zeta.dart` and `lib/alpha.dart`, and both suites check the order.
- **Tests**: the positive fixture has the four ignore shapes (line above, end of line, next line of a multi-line call, `ignore_for_file` in `lib/lint_ignore_file.dart`) and a control (`// ignore: unused_local_variable` keeps K01); both suites check that `--respect-ignore` removes exactly those records and `--exclude` exactly one file's records, with Bash <-> PowerShell parity.

### v1.9.0 (2026-11-20)
- **K01 reports more cases**: an `await` after `(` or `!` (`if (await confirm())`, `if (!await ok())`) is recognised, and code after the awaited expression on the same line is scanned; any `Navigator.<method>(...)` call counts, with an optional type argument (`pushReplacementNamed`, `pushNamedAndRemoveUntil`, `push<bool>`), instead of a fixed list of seven methods; an `else` branch is skipped only when it belongs to the block that holds the `await`, so `} else { Navigator.pop(context, r); }` of an `if` that starts after the `await` is reported. Positive and negative fixtures for each case.
- **W01 / W03 / W05 / W06 / W14 / W21** also read Riverpod `ConsumerState<...>` classes. **W06 (and W01 / W03 / W14) report less**: a release written as `_timer!.cancel()` now counts.
- **GDPR-01 / GDPR-02** accept `android:value` before `android:name` in the same `<meta-data>` tag; **GDPR-03 / GDPR-04** accept `<false />`. The negative fixture uses both forms.
- **New flags**: `--disable <ID[,ID...]>` (`-Disable`) removes the listed rules from text, JSON and SARIF output and from the exit code, for every rule including `GDPR-*` and `LINT-*`; an unknown ID exits `2`. `--uri-prefix <dir>` (`-UriPrefix`) prefixes SARIF `artifactLocation.uri` for a `--target` below the repository root. An invalid `-FailOn` value now exits `2` in PowerShell as in Bash (was `1`).
- **Text output**: the zero-findings line no longer claims there are no traps; it says the heuristic rules found nothing and points to Limitations.
- **Docs**: `SKILL.md`, `hooks/mode.md` and the commands say where the manuals and scripts are in a plugin install (`${CLAUDE_PLUGIN_ROOT}/references/`, `${CLAUDE_PLUGIN_ROOT}/scripts/`) and in a standalone install; script paths in `SKILL.md` and `/flutter-ultimate:audit` are quoted for plugin paths with spaces; the completion checklist names `--fail-on HIGH` for exit code `0`; the HIGH row of the severity table says "check, then measure" instead of promising a frame rate; the review command drops an invented Dart time window and no longer asks for the guard immediately after the `await`; README Limitations list what K01 does not see; README anchor and roadmap corrected.
- **Tests**: the positive fixture's full output is pinned in `test/fixtures/positive/expected.json` and compared record by record in both suites; exit codes for `--fail-on HIGH`, `--fail-on LOW` and an invalid value; `--disable` and `--uri-prefix` with Bash <-> PowerShell parity; every `references/*.md` cited by the skill, mode and commands must exist; versions in `plugin.json`, `marketplace.json` and both scanners must match; `FU_REQUIRE_PWSH=1` (set in CI) turns a missing PowerShell into a failure.
- **Packaging**: the SessionStart hook prints nothing outside a Flutter project (it used to add a line to every session); CI pins the Claude Code CLI version for `plugin validate` and runs with `contents: read`; `.gitattributes` keeps LF line endings for scripts, Markdown, JSON, Dart and YAML; `SECURITY.md` and a false-positive issue form added.

### v1.8.0 (2026-11-05)
- **Two detectors**: `W21` (`SingleTickerProviderStateMixin` with two or more `vsync: this`; the SDK asserts "multiple tickers were created" in debug and overwrites the first `Ticker` in release, since `_ticker` is never cleared) and `W05` (`.listen()` / `.addListener()` in `didChangeDependencies()` without tearing down the previous registration in the same method; HIGH, the catalog's W5). Both in both scanners with positive, negative and suppression fixtures; the run-once guard `if (!_initialized) { _initialized = true; ... }` from the private app is a negative fixture.
- **SARIF output**: `--sarif` / `-Sarif` writes a SARIF 2.1.0 document for GitHub code scanning (rules, levels error / warning / note, forward-slash URIs, valid empty document). The two scanners' SARIF is diffed in the test suite; `tool.driver.version` must equal the plugin version or the suite fails.
- **K01 precision**: `context.read|watch|select|push|pop|go` must now be a call (`context.goNamed(...)`, `context.push<void>(...)`); a property such as `context.googleAnalyticsId` after an `await` is no longer reported. LocalSend, Immich and the private app show no change in K01 counts; a positive fixture covers `goNamed`.
- **CLI**: `--help` exits `0` on stdout (was `2` on stderr); `find` prunes `build`, `.dart_tool` and `.git` instead of walking them.
- **`/flutter-ultimate:audit`** runs the scanner from the installed plugin (`${CLAUDE_PLUGIN_ROOT}`), pre-approved through `allowed-tools`, instead of a `scripts/` path that does not exist in the audited repository; when the script still cannot run, the command stops and says so instead of rebuilding the detectors with grep (a session did exactly that and over-counted K01 by 30 and W01 by 8 on the private app).
- **`references/accessibility.md`**: semantics checklist, WCAG contrast and tap-target constants read from `flutter_test`, text scaling, the four `meetsGuideline` tests, manual pass. Eleven manuals, 75 catalogued traps; counts corrected in README, `SKILL.md` and the repository description (which still said "seven").

### v1.7.0 (2026-11-05)
- **`--fail-on <severity>` (`-FailOn`)**: the exit code is 1 only for findings at or above the threshold, default `CRITICAL`. HIGH rules (P07, P12, P19, P21, P32, LINT-02) are pattern matches and no longer block CI by default; `--fail-on HIGH` restores the old behaviour, `--strict` still fails on anything. Severity table in `SKILL.md` aligned with the scanner (P07 is HIGH everywhere).
- **Statusline without third-party coupling**: the Ponytail lookup is gone; `FLUTTER_ULTIMATE_STATUSLINE_CHAIN=<script>` prints any other statusline in front of the badge. No `node` needed for the statusline at all.
- **Dead code removed**: `hooks/activate.sh` and `activate.ps1` were never called (`hooks.json` runs `activate.js`).
- **Wording**: invented per-phase frame-budget numbers replaced by a measurement note; `RepaintBoundary` described consistently (isolation, conditional caching) in `motion-and-ui.md`; `AppLifecycleListener` tenet limited to timers, polling and sensors; last `jsonDecode > 50 KB` threshold removed from the review command; scenario count and release dates in README corrected (releases 1.4.0–1.6.0 were cut on 2026-11-04 CET).

### v1.6.0 (2026-11-04)
- **Shorter command names**: `/flutter-ultimate:review` and `/flutter-ultimate:audit` (files `commands/review.md`, `commands/audit.md`). The plugin-name prefix is added by Claude Code and cannot be dropped; the second `flutter-` was redundant. The old names are gone, update any notes that referenced them.

### v1.5.0 (2026-11-04)
- **Three diagnosis guides**: `references/impeller-and-gpu.md` (which thread is slow, profiling procedure, Impeller availability per platform verified against docs.flutter.dev, compositing cost as hypotheses, custom painting, fragment shaders), `references/testing-and-reliability.md` (`leak_tracker_flutter_testing` setup verified against the Flutter 3.47.5 SDK, what is and is not tracked, ownership in tests, `pumpAndSettle` / `fake_async`, pending timers, isolation) and `references/native-bridge-and-background.md` (`EventChannel` `onListen` / `onCancel` contract from the Android embedding, WorkManager and `BGTaskScheduler` facts, background isolates with `DartPluginRegistrant`, deep link before auth as a state table). Release-size and asset-budget section added to `performance-and-rendering.md` (`--analyze-size`, DevTools App Size diff, store sizes, no `tree-shake-icons` pubspec key). Routing rows and load rules in `SKILL.md`; eight new reviewer scenarios in `test/decisions.md`. Snippets analyzer-checked.
- **Overstated rules corrected**: no "mounted guard after every await" (guard between the await and the later use), no "10 items" or "500 records" thresholds, `RepaintBoundary` isolates repaint and may or may not cache, FFI is not zero-overhead, JSON size is a hint not a rule, `BackdropFilter` is HIGH with a measurement note instead of CRITICAL, Impeller precompiles shaders but does not remove layout, overdraw or GPU cost. `discarded_futures` removed from the linter template (it flagged the manuals' own `_sub?.cancel()` in `dispose()`).
- **Public case study** (`docs/case-study.md`): LocalSend and Immich mobile audited and sampled. Two rounds of samples exposed four K01 false-positive classes, now fixed in both scanners with regression fixtures: an arrow closure `() async => await x` scanned as if code followed the await, an `else` / `else if` branch (also `} else {` on one line) treated as running after the `await` in the `if` branch, `server.setState(...)` on another receiver matched as `State.setState`, and a global navigator accessor such as `Router.context.push(...)` matched as the widget's context. Files under top-level `test/` and `integration_test/` are no longer scanned. LocalSend went from 36 to 7 K01 findings, the 186k-line app from 138 to 124.

### v1.4.1 (2026-11-04)
- **Git Bash on Windows**: a CRLF checkout made the 300-character `SKILL.md` line check count the carriage return; the Bash test runner now strips it and the longest line has margin. Release 1.4.0 failed only that CI step.

### v1.4.0 (2026-11-04)
- **Advanced Framework Patterns**: new `references/advanced-framework-patterns.md` (275 lines): decision tables first, trust labels (Rule / Default / Trade-off / Specialist), six everyday patterns with one analyzer-checked snippet each (`LayoutBuilder` vs `MediaQuery` vs `SliverLayoutBuilder`, `AnimatedSwitcher` keys, Provider / BLoC selectors, conditional keep-alive, `TickerMode`, `Future.wait`), a supplementary table (`PageStorageKey`, `PageController.keepPage`, `RestorationMixin`, performance overlay, `compute` vs `Isolate.run`) and two specialist notes (`InheritedModel`, `RawGestureDetector`). Snippets verified with `dart analyze` on Flutter 3.47.5 / Dart 3.13.4 with `provider` 6.1 and `flutter_bloc` 9.1. Routing row and load / do-not-load rule in `SKILL.md`; `test/decisions.md` with 13 reviewer scenarios.
- **Skill-driven changes are signed**: every edit the skill makes carries `// flutter-ultimate: <TRAP_ID> <reason>` (SKILL.md Construction Step 0, remediation step 4, `hooks/mode.md`, both commands). Project observations are reported as proposals, never written into the skill's own files during a task.
- **K01 precision** (from the real-codebase run): the awaited statement's own argument list is skipped (dialog builders and `onPressed` callbacks inside `await showDialog(...)` are no longer reported); `mounted` inside a compound condition (`if (ok && mounted)`, `if (!ok || !mounted) return;`) is recognised as a guard. Regression fixtures added.
- **Crash fix**: a `State` class whose braces never balance (braces inside string literals) made the W pass index past the end of the file; it now stops at the last line.
- **Agent Skills compliance**: `allowed-tools` is a space-separated string as the specification requires; the invented "Open Agent Skills 2026" name replaced by the standard's name.
- **README rewritten**: positioning up front, audience table, limitations next to the detector table, CI and pre-commit examples, measured results on a 186k-line production app, roadmap; the sections that duplicated the reference manuals are gone (74 catalogued traps, not "54").

### v1.3.1 (2026-11-04)
- **K01 Function-Scoped Analysis**: The scan now resolves the function body that contains the `await` (nearest non-control-flow block opener) instead of counting braces from the `await` line. Fixes the false negative when a mounted check sits *before* the `await` inside an `if` block, recognises generic `showDialog<void>(...)`, and deduplicates findings when several `await`s precede one unsafe line. Same-line guards (`if (mounted) setState(...)`) are honoured.
- **W01/W03/W06/W14 Ownership & Cleanup Path**: A resource is State-owned when initialised at field level or assigned to a declared field (locals in methods are no longer reported). A release now counts only in `dispose()` or in a method `dispose()` calls directly; a release that lives only in an orphan helper is reported with the helper named. Messages state what was and was not verified.
- **Honest Wording**: Detector messages and README describe the checks as static heuristics; "zero-leak" tenet renamed to the disposal pairing rule; command names shown with the `flutter-ultimate:` namespace Claude Code actually uses.
- **Statusline**: Documented a stable clone path instead of the versioned marketplace cache; `statusline.sh` renders the badge without `node` (Ponytail chaining is the only Node-dependent part).
- **CI**: Windows job also runs the suite under Windows PowerShell 5.1; macOS job prints `sw_vers` / `uname -m`. Fixtures extended with the new K01 and ownership cases (parity count 25).

### v1.3.0 (2026-11-04)
- **Disposal Detectors Re-Scoped (W01, W03, W06, W14)**: A resource counts as owned by the `State` when it is created anywhere in that class (field, `initState`, `didChangeDependencies`, any method), and as released when `.dispose()` / `.cancel()` / `.close()` on that variable appears anywhere in the same class. Fixes false positives on teardown helpers called from `dispose()` and false negatives on timers started from methods or subscriptions opened in `didChangeDependencies`. Known limits: anonymous `Timer`/`listen` without assignment are not tracked; tear-offs (`disposables.add(_c.dispose)`) and bulk loops (`for (final c in _all) c.dispose()`) are reported and need an `ignore` comment.
- **Trap ID Alignment**: The `Paint` / `Path` allocation detector is now `P32`, matching the reference catalog (`P4` there is `UniqueKey` in `build()`). Existing `// flutter-ultimate:ignore P04` comments must be renamed to `P32`. `P3` severity aligned to `LOW` in the catalog.
- **State Ladder Unified**: `references/dart3-and-architecture.md` and both commands now use the same 4-tier ladder as `SKILL.md` (Tier 1 `setState` / `ValueNotifier`, Tier 2 `ChangeNotifier`, Tier 3 Riverpod / Provider, Tier 4 BLoC / Cubit).
- **Reference Fixes**: `KeychainAccessibility.first_unlock_this_device` (the `_only` variant does not exist), single-subscription `ReceivePort` worker (double `listen` threw `Bad state`), Hero shuttle flies `(toHeroContext.widget as Hero).child`, iOS Performance key is `firebase_performance_collection_enabled`, `synchronizable` documented as iCloud sync (not backup) protection, haptics guidance aligned with `references/motion-and-ui.md`.
- **Repository Hygiene**: Shell scripts are executable in git (fresh clones can run `test/run_tests.sh` without `chmod`), removed the undocumented `commands/*.toml` and `.opencode/` prompt copies, documented the `node` requirement, suppression comment placement documented.

### v1.2.1 (2026-11-04)
- **State-Scoped Resource Disposal**: Scoped `W01`, `W03`, `W06`, and `W14` disposal verification strictly to the `void dispose()` method body of the enclosing `State` class. Eliminates false positives on injected controllers (e.g. `widget.controller`) and locally scoped method variables.
- **Async Gap Guard Hardening (K01)**: Implemented 60-line lookahead with relative brace tracking, single-line and multiline guard recognition (`if (!context.mounted) { ... return; }`), block scoping for `if (mounted) { ... }`, and finding-line suppression directly preceding the unsafe invocation.
- **Build Method Scoping (P12)**: Restricted eager `Future`/`Stream` instantiation warnings strictly to `build()` and `paint()` methods, avoiding false positives on model factories or configuration definitions.
- **Compositing Filter Invariant (P26)**: Permitted literal `opacity: 0.0` and `opacity: 1.0` in `Opacity` widgets without warning, as Flutter's `RenderOpacity` skips offscreen `saveLayer` compositing for these boundary values.
- **Claude Code Marketplace Integration**: Added `.claude-plugin/marketplace.json`, validated manifest schema with `claude plugin validate .`, namespaced commands to `./commands/*.md`, and documented single-line installation via `/plugin install flutter-ultimate --marketplace PawelSzymanski89/flutter-ultimate`.
- **Cross-Platform Test Parity & CI Modernization**: Added deterministic multi-field record verification (`severity`, `trapId`, `file`, `line`, `message`) comparing Bash and PowerShell scanners across positive, negative, and suppression fixtures. Retired deprecated `macos-13` runner and added `v*` tag push triggers.

### v1.2.0 (2026-11-04)
- **macOS System Bash 3.2 Compatibility**: Guarded empty array expansions under `set -u` and removed non-portable shell patterns, ensuring robust execution on macOS default `/bin/bash`.
- **Bash <-> PowerShell Cross-Platform Parity**: Achieved 100% parity across `audit-flutter.sh` and `audit-flutter.ps1` (matching all 18 automated rules, file paths, line numbers, and severity ratings).
- **Claude Code Plugin Architecture**: Added standard `.claude-plugin/plugin.json`, `commands/flutter-audit.md`, and `commands/flutter-review.md` with YAML frontmatter.
- **Context-Sensitive Privacy Checks**: Conditioned `GDPR-01` through `GDPR-04` manifest assertions strictly on the presence of `firebase_analytics` or `firebase_crashlytics` in `pubspec.yaml`.
- **Elimination of False Positives**:
  - Bound `P26` (`Opacity`) and `P21` (`IntrinsicHeight`/`Width`) with strict identifier boundaries, preventing false matches on `AnimatedOpacity`, `SliverOpacity`, and custom `RenderBox` methods like `computeMinIntrinsicHeight()`.
  - Restricted path exclusions to exact directory segments `(^|[\\/])(build|\.dart_tool|\.git)([\\/]|$)`, preventing accidental exclusion of source files like `rebuild_helper.dart`.
  - Upgraded `K01` lookahead to scan for `setState`, `Navigator`, dialogs, and `context.*` operations across asynchronous gaps, reporting findings on the exact unsafe invocation line.
- **Strict CLI & JSON Contracts**:
  - Exits with code `2` on invalid options, missing arguments, or non-existent target directories.
  - Outputs strictly `[]` on zero findings and `[{...}]` single-element JSON array on single finding.
- **Linter Rule Currency**: Expanded `LINT-01` to recognize `flutter_lints`, `very_good_analysis`, `lints`, `solid_lints`, and `analysis_options.yaml` includes. Reclassified severity to `MEDIUM`.
- **Severity Alignment**: Reclassified `P12` (Eager future in build) to `HIGH`.
- **Multi-Platform CI**: Added GitHub Actions matrix testing macOS system `/bin/bash` 3.2, Ubuntu ShellCheck, and Windows PowerShell + Git Bash parity.

---

## Contributing

1. Fork the repository and create a branch (`git checkout -b feature/my-change`).
2. Run the gate: both test suites, `shellcheck`, `claude plugin validate .`.
3. If you touch a detector, add a fixture case for the behaviour you changed (positive or negative) and keep Bash / PowerShell parity.
4. If you touch a reference, keep `SKILL.md` as a map (routing only) and update `test/decisions.md` when a decision rule changes.
5. Open a pull request that says what changed and why.

---

## License

MIT, see [LICENSE](LICENSE).

Podoba się? [Postaw kawę ☕](https://buymeacoffee.com/cygan) / Like it? [Buy me a coffee ☕](https://buymeacoffee.com/cygan)
