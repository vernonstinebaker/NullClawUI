# NullClawUI — Guidance for AI Coding Agents

## Project identity

- Path on this machine: `~/Programming/Swift/NullClawUI` (same directory as `/Volumes/EnvoyUltra/Programming/Swift/NullClawUI`)
- Bundle ID prefix: `plus.agillity` (historical spelling — do not "fix" the iOS bundle ID)
- iPhone / iPad app: `plus.agillity.nullclawui` (target `NullClawUI`)
- Mac app: `plus.agillity.nullclawui.mac` (target `NullClawUIMac`) — **native macOS, not Mac Catalyst**
- Unit tests: `com.nullclaw.nullclawui.tests` (target `NullClawUITests`, iOS) and `com.nullclaw.nullclawui.mac.tests` (target `NullClawUIMacTests`, macOS) — both compile the **same** test sources in `NullClawUITests/`
- UI tests: `NullClawUIUITests` (iOS simulator only)
- Swift 6 language mode, strict concurrency (`SWIFT_STRICT_CONCURRENCY=complete`)
- **iOS / iPadOS 26.0 and macOS 26.0 deployment targets.** No availability fallbacks for older systems.
- Built with Xcode 26+ (SDK 26+); Liquid Glass design language
- `DEVELOPMENT_TEAM` comes from the machine-wide `Local.xcconfig` through gitignored `Config/Local.xcconfig` (symlink) + committed `Config/Signing.xcconfig` — never commit a team ID
- `.xcodeproj` uses the Xcode 27 JSON format (`project.xcproj`). Edit it directly, then run `xcprojformatter --update NullClawUI.xcodeproj`. Do not reintroduce XcodeGen or `project.pbxproj`. Full reference: `../AGENTS.md`

This file follows the conventions of the sibling apps `../HealthData/AGENTS.md` (dual iOS + macOS targets, TDD, quality gates, session recovery) and `../llmserverplus/AGENTS.md` (definition of done, test tiers).

## What this product is

A native client for [NullClaw](https://github.com/nullclaw) AI Gateways, sharing one SwiftUI codebase across two native apps.

- The **iOS/iPadOS app** is the primary product: multi-gateway chat with SSE streaming, pairing, cron/MCP/channel management, conversation history.
- The **Mac app** is the same product with a native `NavigationSplitView` shell instead of a tab bar. No feature parity waivers: shared views must keep working on both platforms.

`PLAN_NULLHUB.md` documents the hybrid architecture: admin/management traffic goes to a **NullHub** (port 19800), chat/streaming goes directly to **NullClaw instances** (port 5111). Read it before touching `HubGatewayClient` or the connection flow.

## Before you plan

Audit the codebase first. Before adding a feature, search for it. If it already exists and is tested, mark it already implemented and move on. Library announcements are not feature gaps. Several REST endpoints this app calls are pending merge upstream in NullClaw — "endpoint returns 404" is an upstream gap, not a bug to fix here.

## Skills

Apple-published agent skills are installed in `~/.agents/skills/` (exported from Xcode 27 with `xcrun agent skills export`) and are auto-discovered by OpenCode. Load the relevant skill before working in its area — do not rely on training memory for these topics.

- **`swiftui-whats-new-27`** — SDK 27 SwiftUI changes. **Read before fixing any SwiftUI compile error after an SDK bump** — `@State` became a macro and the obvious fix is wrong (`references/state-macro.md`). Also `reorderable()` drag-to-reorder, `swipeActions()` outside `List`, toolbar overflow/visibility, `sheet(item:)` dialogs, `AsyncImage` caching.
- **`swiftui-specialist`** — Idiomatic SwiftUI — dataflow, `@Observable` invalidation, Environment/`@Entry`, animation, `ForEach`/`List` row identity, localization, soft-deprecated APIs.
- **`uikit-app-modernization`** — UIKit multi-window modernization — `UIScreen.main`, `interfaceOrientation`, app/scene lifecycle, safe-area inset updates.
- **`llmchat-mac-settings-ui`** — LLMChat/LLMServerPlus macOS settings-window and detail-screen design system (sidebar, glass surfaces, uppercase section labels, stat cards, swipe-edit rows). Use it when building or restyling Mac-only screens.
- **`device-interaction`** — Verify UI on device or simulator — screenshots, UI hierarchy, touch interactions. Use when asked to confirm a UI change actually works.
- **`modernize-tests`** — Modernize tests — migrate XCTest to Swift Testing and adopt current patterns (`@Suite`, `@Test`, `#expect`).
- **`audit-xcode-security-settings`** — Audit and enable Xcode security build settings — compiler warnings, static analyzer checkers, Enhanced Security.

## Architecture rules

1. **One shared codebase, two native app targets.** All files under `NullClawUI/` compile into both `NullClawUI` (iOS) and `NullClawUIMac` (macOS). Platform divergence lives in `#if os(...)` / `#if canImport(...)` blocks or in the platform shims of `NullClawUI/App/PlatformCompat.swift` — never in target-only source files (except the two `@main` app structs).
2. **`@main` per platform.** `NullClawUIApp.swift` (`#if os(iOS)`) and `NullClawUIMacApp.swift` (`#if os(macOS)`) are thin entry points. All bootstrap logic (container creation, migrations, seeding, view-model construction, gateway setup) lives in the shared `AppRootModel` — the entry structs must contain no logic.
3. **View models are `@MainActor` `@Observable` final classes.** Not `ObservableObject`, not `@Published`.
4. **All network calls are `async/await`.** No `DispatchQueue`, no completion handlers for new code. SSE streaming uses `AsyncSequence` with exponential-backoff reconnect (max 3 retries).
5. **Platform-only APIs go behind `canImport(UIKit)`.** Known shims in `PlatformCompat.swift`: `keyboardType`, `textInputAutocapitalization`, `scrollDismissesKeyboard` (no-ops on macOS), `PlatformImage` decoding, and clipboard access. UIKit pasteboard, image, and keyboard APIs must not appear unguarded outside that file.
6. **All DTOs are `Codable`.** Use `JSONEncoder` / `JSONDecoder`.
7. **One primary type per file.** The file name matches the type. Tests mirror the source: `NullClawUI/Networking/HubGatewayClient.swift` → `NullClawUITests/HubGatewayClientTests.swift` (compiled into both test targets).
8. **No force-unwraps** except `try!` on in-memory test-only `ModelContainer`s and static test fixtures.
9. **No comments** unless a constraint cannot be expressed in code or the reasoning is non-obvious (migration order, Keychain edge cases).
10. **Secrets are not logged.** Pairing codes and Bearer tokens are written once into the Keychain and never printed, including in test failure messages.
11. **Protocols and injected dependencies, not singletons.** No `static let shared`.
12. **A2A request shape** (JSON-RPC 2.0): `{"jsonrpc":"2.0","id":"<uuid>","method":"message/send","params":{"message":{"role":"user","parts":[{"text":"…"}]}}}`. Streaming uses `method: "message/stream"` and returns SSE lines.
13. **Animate with `withAnimation(.spring(duration: 0.35, bounce: 0.2))`.** Apply Liquid Glass materials for surfaces, cards, and overlaid controls. Accent color comes from `agent-card.json` and falls back to the system tint.
14. **Every interactive element has `accessibilityLabel` and `accessibilityHint`.**

## Security & privacy rules that override convenience

- Bearer tokens are stored only in the system Keychain, keyed by the normalized gateway base URL (scheme + host + port), with `kSecAttrAccessible = kSecAttrAccessibleWhenUnlockedThisDeviceOnly`.
- On token deletion or re-pair, explicitly delete the old Keychain item before writing a new one. Hub tokens and instance tokens are keyed separately (see `KeychainService`).
- `KeychainService` is the only type allowed to call `SecItem*`. Tests must call `KeychainService.deleteToken(for:)` in `tearDown()`.
- Local networking (`NSAllowsLocalNetworking: true`) exists in both platform Info.plists for development HTTP. Never relax ATS further.
- The app never relays gateway traffic through a third party. Logs carry metadata (endpoint, status), never tokens or message contents.

## Code style

- `.swiftlint.yml` and `.swiftformat` are shared gates — `swiftlint --strict` and `swiftformat --lint .` must both be clean.
- `actor` for mutable state that is not on the main actor.
- Existing patterns win: match the surrounding code's naming and idiom before introducing a new one.

## TDD workflow

1. Write the failing test first. A compile failure or a failed assertion both count.
2. Write the minimum implementation that passes.
3. Refactor, then run the quality gates for what you touched.
4. Commit (see commit conventions).

**Test coverage mandate — every code change is accompanied by tests. No exceptions.**

- **Behavior changes** (new methods, changed logic): add or update `XCTestCase` tests that directly exercise the changed code path. Both happy path and key failure/edge cases. For `@MainActor` methods use `@MainActor func test...() async`.
- **Bug fixes**: add a regression test that would have caught the original failure.
- **Pure UI-layout changes**: add a comment: `// NOTE: No unit test — pure layout change; covered by visual inspection in Simulator.`
- **Tests assert behavior or artifacts** — view models, views constructed in the test process, HTTP bytes against `MockGatewayServer`. Never assert on the text of a `.swift` source file: a source scan passes when the behavior is broken and fails when only the wording moved. A check that genuinely pins code shape rather than behavior (e.g. privacy tripwires) is allowed only in a test named `STRUCTURE ...`, with a comment saying what it guards and why no behavior test can.
- **Keychain operations**: every method that reads or writes to the Keychain must be tested; always clean up in `tearDown()`.
- **Live integration tests** (`HubLiveIntegrationTests`) auto-skip via `XCTSkip` when the hub at `localhost:19800` is unreachable — keep that pattern for anything that needs a real service.

## Quality gates

Run the gates for what you touched before every commit. Lint is always required:

```bash
swiftlint --strict
swiftformat --lint .
```

iOS unit tests (the `NullClawUITests` target; this is also what compiles the app for simulator):

```bash
xcodebuild test -project NullClawUI.xcodeproj -scheme NullClawUI \
  -destination 'platform=iOS Simulator,name=iPhone 17'
```

Mac unit tests (the `NullClawUIMacTests` target — same sources, macOS):

```bash
xcodebuild test -project NullClawUI.xcodeproj -scheme NullClawUIMac \
  -destination 'platform=macOS'
```

Build-only checks (fast, no test run) — use for pure compile or layout work:

```bash
xcodebuild build-for-testing -scheme NullClawUI -destination 'platform=iOS Simulator,name=iPhone 17'
xcodebuild build-for-testing -scheme NullClawUIMac -destination 'platform=macOS'
```

Periphery is **currently not runnable** in this repo: periphery 3.8.0 cannot parse the JSON `project.xcproj` format (`XCodeProjError: The project doesn't contain a .pbxproj file`), and the same failure hits `../HealthData`. The in-build "Periphery (Conditional)" phase no-ops for the same reason. Until periphery gains `project.xcproj` support, unused-code control is: `swiftlint --strict` (unused-declaration opt-ins), review discipline, and `periphery:ignore` markers only where dead code is intentional. Re-try `periphery scan --skip-build --index-store-path <ios-store> --index-store-path <mac-store>` after a periphery upgrade announces `project.xcproj` support (build both platforms with `COMPILER_INDEX_STORE_ENABLE="YES"` first — a single-platform index marks the other platform's `#if` code as unused).

Do not run the iOS UI-test target (`NullClawUIUITests`) as a routine gate — it boots the simulator app and is slow. Run it when asked to verify end-to-end flows.

## Xcode project file

`NullClawUI.xcodeproj/project.xcproj` is the source of truth and is committed. A file is added to the Mac app by appending `"NullClawUIMac/compile-sources"` (or `/resources`) to its `target-membership` arrays; the Mac unit test target is `NullClawUIMacTests/compile-sources`. After hand-editing the JSON:

```bash
xcprojformatter --update NullClawUI.xcodeproj
xcodeproj setting get|list|set|set-multi|unset -P NullClawUI.xcodeproj [--target T] [--config C]
xcodeproj target list|info|add|add-dependency --project NullClawUI.xcodeproj
xcodeproj group ls|add|add-file|include|exclude --project NullClawUI.xcodeproj
```

The JSON allows trailing commas (Xcode canonical form). Do not hand-write hex IDs except for new target `id` fields (24-hex, uppercase, unique in file).

## Definition of done

A change is **not done** until all of the following are true:

1. Tests for the change exist, were written first, and pass.
2. `swiftlint --strict` and `swiftformat --lint .` are clean.
3. Unit tests pass on **both** platforms (iOS simulator and macOS).
4. Both app targets build: `build-for-testing` succeeds for `NullClawUI` (iOS Simulator) and `NullClawUIMac` (macOS).
5. No new unused code introduced (manual review; Periphery is blocked on JSON-project support — see Quality gates).
6. `README.md` is updated when a user-facing screen, platform, or requirement changes.

## Session recovery

1. `git log --oneline -15` and `git status` — reconcile what is landed vs in flight.
2. Read `PLAN_NULLHUB.md` for the architecture map and remaining steps.
3. Uncommitted changes belong to the interrupted task: get them passing the gates and land them before starting anything else.
4. Before merging any PR, validate the exact merge result locally per the user-level merge gate (`git fetch origin pull/N/merge && git checkout FETCH_HEAD`, full suite). Never merge on a stale green check.

## Commit conventions

- Imperative mood, lowercase summary; optional type prefix as already used in history: `fix:`, `build:`, `add …`, `clean up …`
- One logical change per commit; run the gates before committing.
- Never commit `NullClawUI.local.xcconfig`, tokens, or `xcuserdata/`.

## Key files

- `NullClawUI/App/NullClawUIApp.swift` — iOS `@main` (thin), `NullClawUI/App/NullClawUIMacApp.swift` — macOS `@main` (thin)
- `NullClawUI/App/AppRootModel.swift` — shared bootstrap: container, migrations, seeding, view models, health monitor
- `NullClawUI/App/PlatformCompat.swift` — the only home for platform-shimmed APIs
- `NullClawUI/App/GatewayStore.swift` — gateway profiles (SwiftData) + legacy migrations
- `NullClawUI/Networking/` — `InstanceGatewayClient` (A2A/instance), `HubGatewayClient` (NullHub admin), `GatewayHealthMonitor`, shared `GatewayNetworking`
- `NullClawUI/Security/KeychainService.swift` — the only `SecItem*` caller
- `NullClawUI/Resources/Info.plist` / `Info-macOS.plist`, `NullClawUI.entitlements` / `NullClawUI-macOS.entitlements`
- `NullClawUITests/` — shared unit test sources (+ `MockGatewayServer`, `MockURLProtocol`, `TestFixtures`)
- `PLAN_NULLHUB.md` — hybrid hub/instance architecture map
