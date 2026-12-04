---
name: swiftui-alarmkit
description: Schedule alarms and countdown timers in iOS apps using AlarmKit (iOS 26+, iPhone and iPad only, not macOS). Use when implementing alarm functionality, timer features, AlarmKit integration, snooze or stop controls, Dynamic Island alarm displays, or Silent mode and Focus override.
last_verified: 2026-12-04 against the iOS 26.5 SDK
os_version: iOS 26+
metadata:
  author: rshankras
  upstream: https://github.com/rshankras/claude-code-apple-skills/tree/f9589828e222113d49c7bff417c33038802856ff/skills/swiftui/alarmkit
  license: MIT (see LICENSE in this directory)
  modified: from upstream, code samples corrected against the iOS 26.5 SDK (AlarmKit.swiftinterface); upstream used APIs that do not exist
---

# AlarmKit

Framework for scheduling alarms and countdown timers that ring through Silent mode and Focus, with a system alert UI and Live Activities for the countdown. Requires **iOS 26+**. It is **not available on macOS** (there is no AlarmKit in the macOS SDK) and is marked unavailable on Mac Catalyst, so a Mac companion app cannot schedule AlarmKit alarms; it can only sync the data that an iPhone app turns into alarms.

> **Modified from upstream.** The upstream copy (rshankras) used a result-builder `schedule(id:) { ... }` and factory methods like `.snoozeButton()` that do not exist. Every sample here was rewritten and typechecked against the iOS 26.5 SDK `AlarmKit.swiftinterface`.

## When This Skill Activates

Use this skill when the user:
- Asks to add, fix, or review **alarm** or **timer** functionality
- Mentions **AlarmKit**, **AlarmManager**, **AlarmConfiguration**, or **AlarmPresentation**
- Wants to schedule **one-time**, **repeating**, or **countdown** alarms
- Asks about **snooze**, **stop**, or **secondary** buttons on alarm alerts
- Wants alarms to appear on **Dynamic Island** or **Lock Screen** (Live Activities)
- Mentions overriding **Focus** or **silent mode** for alarms
- Asks about **AlarmAttributes** or **AlarmMetadata**

## Decision Tree

```
What do you need?
|
+-- Schedule an alarm (fixed date, relative/repeating, or timer)
|   --> scheduling.md
|       +-- Authorization & Info.plist setup
|       +-- AlarmManager.AlarmConfiguration (.alarm, .timer, or the full init)
|       +-- schedule(id:configuration:), pause, resume, stop, cancel
|       +-- Observing alarmUpdates
|
+-- Customize alarm UI (alert, countdown, paused screens)
|   --> presentation.md
|       +-- AlarmPresentation(alert:countdown:paused:)
|       +-- AlarmButton(text:textColor:systemImageName:)
|       +-- secondaryButtonBehavior (.countdown / .custom) and intents
|       +-- AlarmAttributes(presentation:metadata:tintColor:)
|
+-- Show alarm on Dynamic Island / Lock Screen
    --> live-activities.md
        +-- Widget extension with ActivityConfiguration(for: AlarmAttributes<YourMetadata>.self)
        +-- AlarmMetadata conformance
```

## API Availability

All of AlarmKit is iOS 26.0+ (`@available(iOS 26.0, *)`), iPhone/iPad only.

| API | Notes | Reference |
|-----|-------|-----------|
| `AlarmManager.shared` | `schedule(id:configuration:) async throws -> Alarm`; `pause/resume/stop/cancel/countdown(id:) throws` (synchronous); `alarms` is `get throws` | scheduling.md |
| `AlarmManager.AlarmConfiguration<Metadata>` | `init(countdownDuration:schedule:attributes:stopIntent:secondaryIntent:sound:)`, plus `.alarm(...)` and `.timer(duration:...)` | scheduling.md |
| `Alarm.Schedule` | `.fixed(Date)` or `.relative(Alarm.Schedule.Relative(time:repeats:))` | scheduling.md |
| `Alarm.CountdownDuration` | `preAlert` and `postAlert`, both `TimeInterval?` | scheduling.md |
| `AlarmPresentation` | `Alert`, `Countdown`, `Paused`; `init(alert:countdown:paused:)` | presentation.md |
| `AlarmAttributes<Metadata>` | `init(presentation:metadata:tintColor:)` | presentation.md |
| `AlarmButton` | `init(text:textColor:systemImageName:)` | presentation.md |
| `AlarmMetadata` | Codable, Hashable, Sendable marker protocol you conform your own type to | live-activities.md |
| `alarmUpdates`, `authorizationUpdates` | async sequences | scheduling.md |

## Top Mistakes -- Quick Reference

| # | Mistake | Fix | Details |
|---|---------|-----|---------|
| 1 | Using `.authorizationStatus` instead of `.authorizationState` | The property is `AlarmManager.shared.authorizationState` | scheduling.md |
| 2 | Forgetting `NSAlarmKitUsageDescription` in Info.plist | Add the key with a user-facing string before requesting authorization | scheduling.md |
| 3 | Writing `schedule(id:) { ... }` with a result builder | There is none. Build an `AlarmManager.AlarmConfiguration` and call `schedule(id:configuration:)` | scheduling.md |
| 4 | Adding `await` to `cancel`, `stop`, `pause`, `resume` | They are synchronous `throws`, not `async` | scheduling.md |
| 5 | Using `AlarmButton(label:)` or `.snoozeButton()` | The initializer is `AlarmButton(text:textColor:systemImageName:)`; there are no factory methods | presentation.md |
| 6 | Defining your own `AlarmAttributes` or using it without a generic argument | It is generic over your `AlarmMetadata` type: `AlarmAttributes<MyMetadata>` | live-activities.md |
| 7 | Missing widget extension for countdown presentations | Countdown and paused UI needs `ActivityConfiguration(for: AlarmAttributes<YourMetadata>.self)` | live-activities.md |
| 8 | Not persisting alarm UUIDs | `Alarm.ID` is a `UUID` you choose; store it so you can stop or cancel later | scheduling.md |
| 9 | Not observing `alarmUpdates` | Use it to keep local state in sync with the system | scheduling.md |
| 10 | Treating AlarmKit as cross-platform | It does not exist on macOS | this file |

## Review Checklist

- [ ] **Info.plist** has `NSAlarmKitUsageDescription` with a meaningful string
- [ ] **Authorization** is requested before scheduling; denial is handled gracefully
- [ ] **Correct property**: `.authorizationState`, not `.authorizationStatus`
- [ ] **Real API shape**: `schedule(id:configuration:)`, no result builder, no `await` on `cancel/stop/pause/resume`
- [ ] **Alarm ID persistence**: the UUIDs are stored (UserDefaults, SwiftData) for later management
- [ ] **State observation**: `alarmUpdates` keeps the UI in sync
- [ ] **Widget extension** exists if countdown or paused presentations are used
- [ ] **Error handling**: `schedule` and the management calls are in `do/catch`; `AlarmManager.AlarmError.maximumLimitReached` is handled
- [ ] **Real device testing**: alarms are tested on a physical device, not only the Simulator

## Reference Files

| File | Content |
|------|---------|
| [scheduling.md](scheduling.md) | Authorization, configuration, fixed/repeating/timer creation, managing alarms, observing updates |
| [presentation.md](presentation.md) | Alert, countdown, paused UI, buttons, intents, tint color |
| [live-activities.md](live-activities.md) | Widget extension, AlarmAttributes, AlarmMetadata, Dynamic Island |
| SDK | `AlarmKit.framework/Modules/AlarmKit.swiftmodule/*.swiftinterface` inside the iPhoneOS SDK is the source of truth |
