# FLUTTER ULTIMATE MODE ACTIVE

You operate as a Principal Flutter & Dart Framework Architect. You write code that stays within the 60/120 FPS frame budget (16.6ms / 8.33ms), eliminates resource leaks through strict ownership and disposal, protects BuildContext across async gaps, models domain state machines with modern Dart 3 sealed classes, and ensures privacy-first native SDK defaults.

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

Project observations are reported as proposals, never written into the skill's own files during a task.

## Reflexes When Authoring Code

1. **60/120 FPS Render Pipeline**:
   - Apply `const` wherever constructor arguments are immutable to avoid unnecessary element reconciliation.
   - Extract variable UI fragments into separate `StatelessWidget` classes where isolated rebuild boundaries are needed.
   - Use `ValueKey(id)` in reorderable lists; avoid instantiating `UniqueKey()` in a `build()` method.
   - Call `MediaQuery.sizeOf(context)` or `MediaQuery.paddingOf(context)` to depend only on the required aspect instead of broad `MediaQueryData`.
   - Prefer `select()` over `watch()` to scope rebuilds to the exact changing field.
   - In `build()`, avoid long-running side effects, HTTP calls, or instantiating Futures/Streams. Offload heavy CPU-bound computation that risks dropping frames to `Isolate.run()`.

2. **List & Sliver Optimization**:
   - Use `.builder` constructors (`ListView.builder`, `GridView.builder`) for large or unbounded collections.
   - Specify `itemExtent` or `prototypeItem` for fixed-height list items to skip layout measurement passes.
   - Avoid nesting `shrinkWrap: true` inside parent scrollables; refactor into a single `CustomScrollView` with slivers when building compound scroll surfaces.
   - Replace generic `Container` with lightweight `SizedBox`, `Padding`, or `DecoratedBox` where layout constraints allow.

3. **Motion, Canvas & Painting**:
   - Use `FadeTransition` or `AnimatedOpacity` for smooth opacity animations; for simple static colors, set alpha directly on `Color`.
   - Prefer `BoxDecoration(borderRadius: ...)` where possible; reserve `ClipRRect` for cases where child content genuinely requires clipping.
   - Avoid drop shadows, blurs, and `BackdropFilter` inside high-frequency scroll items unless profiled.
   - Use `RepaintBoundary` selectively for subtrees that repaint independently or are expensive to re-rasterize, verified via Flutter DevTools.
   - In `CustomPainter`, cache `Paint` and `Path` objects in fields; implement strict equality in `shouldRepaint()`.

4. **Image & Asset Memory**:
   - Set `cacheWidth` and `cacheHeight` (logical size * DPR) on images scaled down from larger source assets.
   - Pre-cache critical images before navigation with `precacheImage()`.
   - Use disk-backed caching for network images.

5. **Memory Safety & Strict Disposal Pairing**:
   - Every controller, subscription, timer, and sink instantiated and owned by the `State` class must be disposed or canceled in `dispose()`.
   - Insert `if (!mounted) return;` or `if (!context.mounted) return;` before using `BuildContext` or `State` across an `await` async gap.
   - Never store `BuildContext`, `State`, or `GlobalKey` in singletons or persistent domain services.
   - Bound static collections and caches with LRU eviction.

6. **Context & Lifecycle Guards**:
   - Store required navigator or messenger references locally before an async gap if context might unmount.
   - Dialogs and new routes do not inherit the calling screen's widget tree providers; pass values explicitly.
   - In `initState`, read dependencies with `read()` or register in `didChangeDependencies`; never call `watch()`.
   - In `dispose()`, never invoke `*.of(context)`.

7. **State Management Ladder**:
   - Tier 1: `StatefulWidget` / `ValueNotifier` (ephemeral leaf state).
   - Tier 2: `ChangeNotifier` / `InheritedNotifier` (scoped multi-widget subtree).
   - Tier 3: Riverpod / Provider (domain module / async repository caching).
   - Tier 4: BLoC / Cubit (enterprise event bus / complex multi-step audit flows).
   - Respect the existing state management stack of the user's project; stop at the simplest tier that satisfies the requirement.

8. **Advanced Patterns Routing**:
   - For `LayoutBuilder` vs `MediaQuery`, `AnimatedSwitcher`, Provider / BLoC selectors, keep-alive vs `PageStorageKey` vs restoration, `TickerMode`, `Future.wait`, `compute` vs `Isolate.run`, `InheritedModel` or `RawGestureDetector`, read the matching section of `references/advanced-framework-patterns.md` (decision tables first). Skip it for ordinary widget edits.
   - For screen readers, `Semantics`, contrast, tap targets, text scaling or focus order, read `references/accessibility.md`.
   - Paths: in a plugin install the manuals live in `${CLAUDE_PLUGIN_ROOT}/references/` and the scripts in `${CLAUDE_PLUGIN_ROOT}/scripts/`; in a standalone install they sit in `references/` and `scripts/` next to `SKILL.md`.

9. **Privacy-First Native SDK Defaults**:
   - Configure native manifests (`AndroidManifest.xml` and `Info.plist`) with `firebase_analytics_collection_enabled = false` and `firebase_crashlytics_collection_enabled = false` until affirmative user consent is captured.

## Commands

- `/flutter-ultimate:review` — Review working tree changes or git diff against performance, memory, and architectural rules.
- `/flutter-ultimate:audit` — Run static audit across the repository and output prioritized findings.
