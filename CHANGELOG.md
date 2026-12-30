# PC Power (iOS) Changelog

All notable changes, UI updates, and GitHub Actions releases for the native SwiftUI iOS companion app (`lng810/pc-power-ios`).

---

## [1.0.25] - 2026-12-30
* **2×2 (`systemLarge`) Widget Spacing (`PCPowerWidget.swift`)**:
  * Replaced the expanding `Spacer(minLength: 10)` above the Wake button with a fixed `12pt` top padding and enabled `fillHeight: true` (`iconSize: 16`) across all 5 action buttons so the button grid fills the lower half evenly.

## [1.0.24] - 2026-12-30
* **1×1 (`systemSmall`) Widget Spacing (`PCPowerWidget.swift`)**:
  * Grouped `hostName` directly with the status dot/label header and a bottom hairline divider (matching `MediumWidgetView`) instead of floating it between two `Spacer`s.
  * Enabled `fillHeight: true` on the 1×1 action button(s) (`iconSize: 16` / `17`) to remove dead vertical space and match the 1×2 layout.

## [1.0.22] - 2026-12-30
* **1×2 (`systemMedium`) Widget Vertical Fill (`PCPowerWidget.swift`)**:
  * Removed centered `VStack` floating in `MediumWidgetView`, anchoring the status header at the top with a `Spacer(minLength: 12)` and full-height icon buttons (`fillHeight: true`, `iconSize: 17`) so empty dead space above and below the UI is eliminated.
* **Dynamic Island Auto-Dismiss Reliability (`PowerViewModel.swift`, `PowerWidgetIntents.swift`, `PCPowerApp.swift`, `PCShortcuts.swift`)**:
  * Wrapped the 4.5s checkmark hold + `activity.end(..., dismissalPolicy: .immediate)` sequence in `UIApplication.beginBackgroundTask` for both in-app actions and widget `LiveActivityIntent` actions (via an app-extension-safe `WidgetActionRunner.backgroundTaskRunner` hook registered in `PCPowerApp.init()`), preventing iOS from suspending the app before the checkmark is dismissed.
  * Updated `PCShortcuts.swift` (`endLiveActivity`) to match the `update` → `sleep(4.5s)` → `end(.immediate)` pattern instead of `.after(dismissAt)`.
  * Added `cleanupStaleLiveActivities()` on foreground resume (`handleScenePhase(.active)`) as a safety net to clear any lingering completed activity.

## [1.0.21] - 2026-12-30
* **Control Center Plain `AppIntent` Fix (`PowerControlWidgets.swift`, `Shared/PowerWidgetIntents.swift`)**:
  * Switched Wake, Sleep, and Lock Control Center buttons from shared `LiveActivityIntent`s to dedicated plain `AppIntent`s (`WakeCCIntent`, `SleepCCIntent`, `LockCCIntent`) inside `PCPowerWidget/`, removing `.tint(...)` inside the `StaticControlConfiguration` closure so iOS 27 Liquid Glass renders the SF Symbols and executes taps cleanly.
* **Deprecation Cleanup (`PCShortcuts.swift`)**:
  * Updated `requestConfirmation(result:)` calls on Reboot and Shutdown Siri intents to `requestConfirmation(dialog:)`.

## [1.0.20] - 2026-12-30
* **Expanded Dynamic Island Alignment Fix (`PowerLiveActivity.swift`)**:
  * Moved `hostName`, `title`, and `detail` into the full-width `.bottom` region so nothing clips or collides with the TrueDepth pill, keeping only the circular icon in `.leading` and the timer / status icon in `.trailing`.
* **Compact Dynamic Island Spacing & Double-Tick Fix (`PowerActivityAttributes.swift`, `PowerLiveActivity.swift`)**:
  * Added `actionSymbolName` so the leading circle always keeps the action's own icon (`bolt.fill`, `moon.fill`, `lock.fill`, `arrow.clockwise`, `power`) turning green on completion, while only the trailing side displays the checkmark.
  * Switched timer rendering to `Text(timerInterval: state.startedAt...state.startedAt.addingTimeInterval(599), countsDown: false)` so iOS no longer reserves blank hours-column width on the right side.
* **Control Center Polish (`PowerControlWidgets.swift`)**:
  * Added `static let kind`, concise `Label("...", systemImage: "...")`, and semantic `.tint(...)` accents (`green`, `indigo`, `orange`) on Wake, Sleep, and Lock controls.

## [1.0.19] - 2026-12-30
* **Dynamic Island Balance & Completion Checkmark Fix (`PowerLiveActivity.swift`, `PowerViewModel.swift`, `PCShortcuts.swift`)**:
  * Balanced compact Dynamic Island proportions with a `22×22` tinted leading icon pill and a tighter `34pt` monospaced trailing timer.
  * Fixed disappearing confirmation tick: now calls `activity.update(finalContent)` first, holds the green checkmark visibly for `4.5s`, and only then calls `activity.end(..., dismissalPolicy: .immediate)`.
* **Widget Progress Badges & Live Activity Support (`Shared/PowerWidgetIntents.swift`, `SharedConfig.swift`, `PCPowerWidget.swift`)**:
  * Migrated `PowerActionIntent` to `Shared/` as a `LiveActivityIntent` so widget taps execute in the main app process, immediately update the widget badge to amber progress states (`Waking...`, `Sleeping...`, `Shutting Down...`, `Rebooting...`, `Locking...`), launch the Dynamic Island Live Activity, and poll `/api/status` to completion.
* **Control Center Blank Tile Fix (`PowerControlWidgets.swift`)**:
  * Replaced parameterized `PowerActionIntent(action:)` with dedicated zero-parameter `LiveActivityIntent`s (`WakeControlIntent`, `SleepControlIntent`, `LockControlIntent`) and explicit `Label` icon/text closures.
* **Arming Countdown Bar Clipping Fix (`Theme.swift`)**:
  * Inset `ArmCountdownBar` by `1pt` and clipped to `shape.inset(by: 1)` so it stays cleanly inside the `1px` tile border on Reboot/Shutdown.

## [1.0.18] - 2026-12-30
* **iOS 18+ Control Center & Lock Screen Controls (`ControlWidget`)**:
  * Added `PCPowerWidget/PowerControlWidgets.swift` (`WakeControlWidget`, `SleepControlWidget`, `LockControlWidget`) guarded by `@available(iOS 18.0, *)` and registered in `PCPowerWidgetBundle`.
* **Live Activity Tracking from Siri (`PCShortcuts.swift`)**:
  * Siri power intents now launch `PowerLiveActivity` in the Dynamic Island / Lock Screen and poll `/api/status` in the background (with `UIApplication.beginBackgroundTask`) until completion — e.g. `Wake` → `Online`, `Sleep` → `Asleep`, `Shut Down` → `Shut Down`, and `Reboot` → `Rebooting...` → `Online`.

## [1.0.17] - 2026-12-30
* **Siri & Apple Intelligence (`AppIntents` + `AppShortcutsProvider`)**:
  * Added `PCPower/PCShortcuts.swift` with 6 background `AppIntent`s (**Wake PC**, **Sleep PC**, **Lock PC**, **Restart PC**, **Shut Down PC**, and **Check PC Status**) reading credentials from the main app `KeychainStore` (with `SharedStore` fallback) and refreshing the Home Screen widget on completion.
  * Added spoken `ProvidesDialog` replies for all actions and `requestConfirmation` prompts before **Restart PC** and **Shut Down PC**.
  * Registered natural Siri phrases via `PCAppShortcuts` (`AppShortcutsProvider`) and triggered `updateAppShortcutParameters()` on launch in `PCPowerApp.swift`.

## [1.0.16] - 2026-12-30
* **Inject `APP_GROUP_ID` into `SharedConfig.swift` at Build Time**: Fixed `prof:N ag:0/nil kc:0/nil` root cause — `embedded.mobileprovision` is not readable inside the installed app bundle, so `SharedStore.fallbackAppGroup` stayed on the default string instead of the injected secret. CI now injects `secrets.APP_GROUP_ID` into `Shared/SharedConfig.swift` as well as both `.entitlements` files (and restores all three before committing `apps.json`).

## [1.0.15] - 2026-12-30
* **Keychain App-ID Candidate & Sync Diagnostic**: Added `application-identifier` as a dynamic Keychain Access Group candidate and added a one-line `prof/ag/kc` diagnostic under `WIDGET SYNC` in Connection Settings.

## [1.0.14] - 2026-12-30
* **Wildcard Keychain Sharing Sync**: Added dynamic Keychain Access Group discovery (`<TEAMID>.com.lng810.pcpower.shared` using `embedded.mobileprovision` wildcard `keychain-access-groups`, zero hardcoded Team IDs) with dual-write fallback to App Groups. Allows the main app and widget extension to share credentials and live snapshots seamlessly even when signers strip `com.apple.security.application-groups`.
* **Updated `WIDGET SYNC` Diagnostic**: Now reports `Keychain Active`, `App Group Active`, or `Sync Missing`.

## [1.0.13] - 2026-12-30
* **Embed Entitlements via Ad-Hoc Signing (`codesign --sign -`)**: Because `CODE_SIGNING_ALLOWED=NO` skips embedding `.entitlements` into the Mach-O binaries, CI now ad-hoc signs both `PCPowerWidget.appex` and `PCPower.app` with their respective entitlements before zipping `PCPower.ipa`, ensuring signers preserve the `com.apple.security.application-groups` entitlement when re-signing.

## [1.0.12] - 2026-12-30
* **Build-Time App Group Secret Injection**: Updated `.github/workflows/build-ios.yml` to inject optional `secrets.APP_GROUP_ID` into both `PCPower/PCPower.entitlements` and `PCPowerWidget/PCPowerWidget.entitlements` before `xcodegen generate`, then restore them before committing `apps.json`. Keeps private certificate App Group IDs out of the public repository while enabling seamless widget credential sharing across every auto-update.

## [1.0.11] - 2026-12-30
* **Dynamic App Group Auto-Detection**: `SharedStore` now reads `embedded.mobileprovision` at runtime to discover the first valid `com.apple.security.application-groups` container assigned by the signer (zero hardcoded private group IDs in the public repo).
* **Restored `StaticConfiguration`**: Reverted from `AppIntentConfiguration` back to `StaticConfiguration` (which reliably renders across sideloaded builds in Light, Dark, Clear, and Tinted modes) while keeping the Clear/Tinted translucent glass button fix intact.

## [1.0.10] - 2026-12-30
* **Widget Stability & Diagnostics**:
  * Only call `UserDefaults(suiteName:)` when `SharedStore.isAppGroupAvailable` is true (prevents CFPrefs stalls when signers strip App Group entitlements).
  * Removed `.widgetAccentable(Bool)` calls in `PCPowerWidget` for cleaner rendering across iOS Clear/Tinted modes.
  * Surfaced explicit `Auth Error`, `Bad Resp`, and `Net error` states in widget telemetry instead of silently falling back.

## [1.0.9] - 2026-12-30
* **Widget Rendering & Intent Parameter Fix**: Switched `PCPowerWidgetConfigIntent` and `PowerActionIntent` `@Parameter` properties from optional `String?` to non-optional `String` (fixing blank widget rendering on `AppIntentConfiguration`), and bumped disabled glass outline opacity slightly for better visibility in Clear / Tinted icon modes.

## [1.0.8] - 2026-12-30
* **Dynamic Island & Live Activity (`PowerLiveActivity`)**:
  * Added `ActivityKit` Live Activity (`PowerActivityAttributes` + `PowerLiveActivity`) inside `PCPowerWidgetBundle` and enabled `NSSupportsLiveActivities`.
  * Shows a pulsing amber action icon (`bolt.fill`, `lock.fill`, `moon.fill`, `arrow.clockwise`, `power`) with a live elapsed timer in the Dynamic Island & Lock Screen banner whenever a PC command is triggered.
  * Automatically replaces the icon with an emerald **checkmark tick** once the PC confirms the target state (or red warning on error/timeout) and dismisses itself after 4 seconds.

## [1.0.7] - 2026-12-30
* **Widget Pairing Fallback (`AppIntentConfiguration`)**: Switched `PCPowerWidget` from `StaticConfiguration` to `AppIntentConfiguration` with optional **Relay URL** and **Device Token** fields under **Edit Widget**. Automatically uses the shared App Group (`group.com.lng810.pcpower`) when available, and works even if the signing certificate strips or renames App Group entitlements.
* **Clear / Tinted Icon Theming Fix**: Updated `PCPowerWidget` to inspect `@Environment(\.widgetRenderingMode)` so non-`fullColor` modes (Clear / Tinted / Liquid Glass) render subtle translucent glass outlines with `.widgetAccentable()` accents instead of solid white button slabs.
* **Widget Sync Diagnostic**: Added a `WIDGET SYNC` status row in **Connection Settings** showing `App Group Active` vs. `Use Edit Widget`.

## [1.0.6] - 2026-12-30
* **Interactive Home Screen Widgets (`PCPowerWidget`)**:
  * Added WidgetKit extension supporting **`systemSmall` (`1×1`)**, **`systemMedium` (`1×2`)**, and **`systemLarge` (`2×2`)** sizes using shared App Group (`group.com.lng810.pcpower`).
  * Icon-only buttons across all sizes (`bolt.fill`, `moon`, `power`, `lock`, `arrow.clockwise`), hostname (`DESKTOP-LOKOFB2`) shown on every size, clean `Online` / `Asleep` / `Shut Down` / `Offline` status (no `RDP Ready` clutter).
  * **Double-tap confirmation** (5-second arm window) on both **Reboot** and **Shutdown** right inside the widget, switching the armed button to a highlighted border and `checkmark` icon.

## [1.0.5] - 2026-12-30
* **Native UI Polish**:
  * **Arming Countdown Bar**: Added `ArmCountdownBar` along the bottom edge of armed `Reboot` and `Shutdown` tiles that visually drains over the 3-second confirmation window (`PowerViewModel.armDuration`).
  * **Rolling Numbers**: Added `.contentTransition(.numericText())` animations to relay latency, telemetry rows, and the transition elapsed ticker in `LogLineView`.
  * **Subtle OLED Status Glow**: Added a soft blurred halo behind the hero status dot (faint emerald when online, pulsing amber while transitioning, muted red when offline/unreachable).
  * **Continuous Hardware Corners**: Updated `Theme.cardRadius` (`8` → `12`) and `Theme.controlRadius` (`6` → `11`) using `.continuous` rounded rectangles across buttons, tiles, and recessed inputs.

## [1.0.4] - 2026-12-30
* **Full-Screen Connection Settings / Pairing View**: Replaced the old centered `PairingCardView` box with a full-screen `PairingView` matching the Option 2 + 3 layout (`CONNECTION SETTINGS` / `DEVICE PAIRING` top bar with `Done`, `Paired` / `Keychain` status hero, recessed `RELAY URL` and `DEVICE TOKEN` fields, tap-to-dismiss keyboard, and bottom thumb-zone buttons).
* **Release**: [`v1.0.4`](https://github.com/lng810/pc-power-ios/releases/tag/v1.0.4) (`280 KB`) · Commit `6834ef6`

## [1.0.3] - 2026-12-30
* **Auto-Updating AltStore Source**: Fixed CI `git pull --rebase` conflict by restoring `project.yml` before rebasing (`49014fb`), enabling clean automated `apps.json` commits (`[skip ci]`).
* **Public Repository**: Switched `lng810/pc-power-ios` to **Public** so AltStore / SideStore can fetch `apps.json`, `altstore-icon.png`, and release `.ipa` files without authentication.
* **Live Source URL**: `https://raw.githubusercontent.com/lng810/pc-power-ios/main/apps.json`
* **Release**: [`v1.0.3`](https://github.com/lng810/pc-power-ios/releases/tag/v1.0.3) (`273 KB`)

## [1.0.2] - 2026-12-30
* **Option 2 + 3 Blend Dashboard**: Replaced the small centered card with an edge-to-edge native layout featuring a large power state hero (`11px` dot + `28pt` monospace status + relay latency, tap to refresh), full 5-row telemetry (`TARGET IP`, `MAC ADDR`, `LATENCY`, `RDP (3389)`, `LAST ACTION`), and bottom thumb-zone controls with stacked 2×2 mechanical tiles.
* **Single-Tap Sleep**: Removed two-tap arming on **Sleep**; **Reboot** and **Shutdown** retain 3-second confirmation.
* **Pulsing Amber Pending Dot**: Added pulsing amber animation to `LogLineView` when `tone == .pending`.
* **iOS 18+ Themeable App Icon (`Classic Power`)**: Generated three `1024×1024` RGB PNG layers (4× supersampled LANCZOS): `AppIcon.png` (Light), `AppIcon-Dark.png` (Dark), and `AppIcon-Tinted.png` (Tinted), plus `altstore-icon.png`.
* **GitHub Releases CI**: Updated `.github/workflows/build-ios.yml` to version builds as `1.0.<run_number>` and publish `PCPower.ipa` to GitHub Releases.
* **Release**: [`v1.0.2`](https://github.com/lng810/pc-power-ios/releases/tag/v1.0.2) · Commit `5de05ad`

## [1.0.1] - 2026-12-30
* **Initial Release**: Native SwiftUI companion app scaffolded with XcodeGen (`project.yml`), Keychain credential storage (`KeychainStore.swift`), live `/api/status` & `/api/action` networking (`PowerViewModel.swift`), native haptics, and automated unsigned `.ipa` builds on `macos-latest`.
* **Build**: [Actions Run #1](https://github.com/lng810/pc-power-ios/actions/runs/52644315300) · Commit `3d557b3`
