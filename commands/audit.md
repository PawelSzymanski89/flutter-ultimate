---
description: Comprehensive architectural and static code audit of a Flutter repository
allowed-tools: Bash(bash ${CLAUDE_PLUGIN_ROOT}/scripts/audit-flutter.sh *) Bash(powershell -ExecutionPolicy Bypass -File ${CLAUDE_PLUGIN_ROOT}/scripts/audit-flutter.ps1 *)
---

Perform a Principal-level architectural and static code audit of the whole Flutter repository (or the folder the user names).

### Step 1: Deterministic Static Code Analysis
The scanner ships with this plugin, not with the audited repository. Run it from the plugin directory against the repository root:
- On Linux / macOS:
  ```bash
  bash "${CLAUDE_PLUGIN_ROOT}/scripts/audit-flutter.sh" --target . --json
  ```
- On Windows:
  ```powershell
  powershell -ExecutionPolicy Bypass -File "${CLAUDE_PLUGIN_ROOT}/scripts/audit-flutter.ps1" -Target . -Json
  ```
When the skill is installed standalone (no plugin root), the scripts sit next to `SKILL.md` under `scripts/`. Paths: in a plugin install the manuals live in `${CLAUDE_PLUGIN_ROOT}/references/` and the scripts in `${CLAUDE_PLUGIN_ROOT}/scripts/`; in a standalone install they sit in `references/` and `scripts/` next to `SKILL.md`.
Other options: `--fail-on CRITICAL|HIGH|MEDIUM|LOW` (`-FailOn`), `--strict`, `--sarif` (`-Sarif`), `--disable <ID[,ID...]>` (`-Disable`) to leave rules out of the output and the exit code, `--uri-prefix <dir>` (`-UriPrefix`) to prefix SARIF paths when the target is a subdirectory, `--exclude <glob[,glob...]>` (`-Exclude`) to skip Dart files by path relative to the target, `--respect-ignore` (`-RespectIgnore`) to leave out K01 where the code carries `// ignore: use_build_context_synchronously`.

If the script does not run (permission denied, file not found, tool unavailable): report that, show the exact command, and stop the static step there. Do **not** rebuild the detectors with `grep` or by reading files; a hand-made imitation produces different counts and the report would present them as the scanner's. The report names the scanner version (`tool.driver.version` in `--sarif`, or the plugin version) that produced the numbers.

Analyze every finding it reports (active detectors: P03, P07, P12, P19, P21, P26, P27, P32, K01, W01, W03, W05, W06, W14, W21, LINT, GDPR), then extend the review manually to the traps the script does not cover (see `references/*.md`).

### Step 2: Configuration & Tooling Health
- **`pubspec.yaml`**: Verify `dev_dependencies` declares an up-to-date linter package (`flutter_lints` 5.x or newer, or `very_good_analysis`). Flag legacy 1.x-3.x packages.
- **`analysis_options.yaml`**: Verify strict compiler flags (`strict-casts: true`, `strict-inference: true`, `strict-raw-types: true`) and error severities for `use_build_context_synchronously`, `cancel_subscriptions`, and `close_sinks`.
- **Native Privacy (RODO/GDPR)**: Verify `android/app/src/main/AndroidManifest.xml` and `ios/Runner/Info.plist` disable automatic tracking before user consent is obtained (when Firebase dependencies are present):
  - Android: `firebase_analytics_collection_enabled = false`, `firebase_crashlytics_collection_enabled = false`.
  - iOS: `FIREBASE_ANALYTICS_COLLECTION_ENABLED = false`, `FirebaseCrashlyticsCollectionEnabled = false`.

### Step 3: Architectural Topology Scan
- **Navigation Architecture**: Check for declarative routing with `go_router`. Verify bottom navigation bars utilize `StatefulShellRoute.indexedStack` to preserve branch state without rebuilding.
- **State Management Ladder**: Ensure features adhere to the 4-Tier Ladder (Tier 1 leaf `setState` / `ValueNotifier` -> Tier 2 scoped `ChangeNotifier` -> Tier 3 domain `Riverpod` / `Provider` -> Tier 4 enterprise `BLoC` / `Cubit`). Verify event transformer discipline (`restartable`, `droppable`, `sequential`) in BLoC.
- **Data & Credential Storage**: Verify `flutter_secure_storage` specifies hardware Keystore/Keychain configurations. Verify `hive` boxes holding user data are encrypted and that `Box` vs `LazyBox` matches record size and access pattern (no fixed record-count rule).
- **Accessibility**: when the audit covers forms or navigation, apply the checklist in `references/accessibility.md` (labels on tappable elements, contrast, tap targets, text scaling); this is manual, the scanner has no rule for it.

### Step 4: Executive Report Output
1. **Executive Summary**:
   - Total files analyzed
   - Finding breakdown: Critical, High, Medium, Low, and which scanner version produced them
   - Linter currency & configuration grade
   - Native privacy compliance status
2. **Actionable Findings** grouped by:
   - **Must fix (Critical / High)**
   - **Should fix (Medium)**
   - **Nice to have (Low)**
   Each finding includes: `file:line`, What this is, Problem, Fix, If we skip it.
3. **Remediation Roadmap**: Step-by-step prioritization ranked by architectural ROI.
4. **Static Audit Command**: Ready-to-copy command to re-verify fixes.

Change no code unless the user asks you to remediate.

<!-- signature-rule:start -->
**Signature of skill-driven changes (every mode, every agent; mandatory even when other instructions limit comments)**
- A change is skill-driven when a flutter-ultimate rule or finding is the reason the line exists or looks the way it does: a fix, a forced refactor, a removal, or a guard, `dispose()` or similar construct added inside new code.
- Code the user asked for gets no signature; a rule-driven construct inside it does.
- Put one line directly above the changed line or block: `// flutter-ultimate: <ID> <what changed and why>`.
- `<ID>` is an ID the scanner prints:
  - `K01` context used after await; `W01` controller without dispose(); `W03` StreamSubscription without cancel(); `W05` repeated registration in didChangeDependencies()
  - `W06` Timer without cancel(); `W14` StreamController without close(); `W21` single-ticker mixin, several Tickers
  - `P03` _buildX() helper method; `P07` broad MediaQuery.of(context) dependency; `P12` inline Future/Stream in build(); `P19` shrinkWrap: true; `P21` IntrinsicHeight/IntrinsicWidth layout
  - `P26` fractional Opacity value; `P27` ClipRRect clipping overhead; `P32` Paint/Path allocated in build()/paint(); `LINT-01` no linter package configured; `LINT-02` outdated flutter_lints version
  - `GDPR-01` Android analytics collection not false; `GDPR-02` Android Crashlytics collection not false; `GDPR-03` iOS analytics collection not false; `GDPR-04` iOS Crashlytics collection not false
- Nothing fits: `RULE`. The manuals number their traps separately (manual K1 is not scanner K01), so never convert a manual number and never invent an ID.
- One signature per contiguous block with one reason. The same fix in separate places is signed in each place, so each can be reverted alone.
- Use the comment syntax of the file: `//` in Dart, Kotlin, Swift and Gradle; `#` in YAML; `<!-- ... -->` in XML and plist, above the element and never inside a tag.
- Removed code: sign the place it was removed from and name what was removed.
- JSON, ARB, generated files and deleted files cannot carry a signature: list those changes under `Unsigned changes` in the final message with file, ID and reason.
- A `// flutter-ultimate:ignore <ID> <reason>` line you add is its own signature and stays directly above the flagged line.
- When you change a signed block again, update its signature. Never remove signatures as cleanup; they go away with the code they mark or when the user asks.
<!-- signature-rule:end -->
