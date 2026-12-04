# Scheduling Alarms and Timers

Authorization, building an `AlarmManager.AlarmConfiguration`, scheduling fixed, repeating and countdown alarms, managing them, and observing state. Typechecked against the iOS 26.5 SDK.

## Authorization

### Info.plist Requirement

Add `NSAlarmKitUsageDescription` to the app's Info.plist (per Apple's AlarmKit documentation) before requesting authorization.

```xml
<key>NSAlarmKitUsageDescription</key>
<string>This app needs alarm access to wake you up at your scheduled times.</string>
```

### Requesting Authorization

`requestAuthorization()` is `async throws` and returns `AlarmManager.AuthorizationState`.

```swift
import AlarmKit

func requestAlarmAccess() async throws -> Bool {
    switch AlarmManager.shared.authorizationState {
    case .authorized: return true
    case .denied: return false          // send the user to Settings
    case .notDetermined:
        return try await AlarmManager.shared.requestAuthorization() == .authorized
    @unknown default: return false
    }
}
```

The property is `authorizationState`. `authorizationStatus` does not exist.

### Observing Authorization Changes

```swift
func observeAuthorization() async {
    for await state in AlarmManager.shared.authorizationUpdates {
        // update UI for .authorized / .denied / .notDetermined
        _ = state
    }
}
```

## The Scheduling Call

There is **no result builder**. Every alarm and timer is created the same way:

```swift
func schedule<Metadata>(id: Alarm.ID, configuration: AlarmManager.AlarmConfiguration<Metadata>) async throws -> Alarm
```

`Alarm.ID` is a `UUID` that you choose. `AlarmConfiguration` has three entry points:

| Entry point | Use |
|-------------|-----|
| `.alarm(schedule:attributes:stopIntent:secondaryIntent:sound:)` | Alarm at a fixed date or a relative (repeating) time |
| `.timer(duration:attributes:stopIntent:secondaryIntent:sound:)` | Countdown timer |
| `init(countdownDuration:schedule:attributes:stopIntent:secondaryIntent:sound:)` | Full control, for example an alarm that also has a snooze duration |

`attributes` is an `AlarmAttributes<Metadata>`; see presentation.md. `Metadata` is your own type conforming to `AlarmMetadata` (it can be an empty struct).

## Fixed-Date Alarm

Good for calendar-driven alarms: compute the `Date` and schedule it.

```swift
struct EventAlarmMetadata: AlarmMetadata {
    let eventTitle: String
    let meetingURL: URL?
}

func scheduleFixed(at date: Date) async throws -> Alarm {
    let alert = AlarmPresentation.Alert(title: "Standup in 5 minutes")
    let attributes = AlarmAttributes(
        presentation: AlarmPresentation(alert: alert),
        metadata: EventAlarmMetadata(eventTitle: "Standup", meetingURL: nil),
        tintColor: .blue
    )
    let configuration = AlarmManager.AlarmConfiguration.alarm(
        schedule: .fixed(date),
        attributes: attributes
    )
    return try await AlarmManager.shared.schedule(id: UUID(), configuration: configuration)
}
```

`AlarmPresentation.Alert(title:)` without `stopButton:` needs iOS 26.1+. On a 26.0 deployment target, pass `stopButton:` (deprecated since 26.1, no longer shown).

## Repeating Alarm

`Alarm.Schedule.relative` takes a time of day and a recurrence (`.never` or `.weekly([Locale.Weekday])`).

```swift
func scheduleWeekday() async throws -> Alarm {
    let time = Alarm.Schedule.Relative.Time(hour: 7, minute: 30)
    let schedule = Alarm.Schedule.relative(.init(
        time: time,
        repeats: .weekly([.monday, .tuesday, .wednesday, .thursday, .friday])
    ))
    let alert = AlarmPresentation.Alert(
        title: "Time for Work",
        secondaryButton: AlarmButton(text: "Snooze", textColor: .white, systemImageName: "zzz"),
        secondaryButtonBehavior: .countdown
    )
    let attributes = AlarmAttributes<EventAlarmMetadata>(
        presentation: AlarmPresentation(alert: alert),
        tintColor: .orange
    )
    let configuration = AlarmManager.AlarmConfiguration(
        countdownDuration: Alarm.CountdownDuration(preAlert: nil, postAlert: 9 * 60), // snooze length
        schedule: schedule,
        attributes: attributes
    )
    return try await AlarmManager.shared.schedule(id: UUID(), configuration: configuration)
}
```

`Alarm.CountdownDuration` has two optional fields: `preAlert` (countdown before the alarm rings) and `postAlert` (the countdown after the user taps a secondary button with `.countdown` behavior, i.e. the snooze length).

## Countdown Timer

A timer has a duration and no schedule. Use `.timer(duration:attributes:)`.

```swift
func startTimer(minutes: Int) async throws -> Alarm {
    let presentation = AlarmPresentation(
        alert: AlarmPresentation.Alert(title: "Time's Up"),
        countdown: AlarmPresentation.Countdown(
            title: "Timer",
            pauseButton: AlarmButton(text: "Pause", textColor: .white, systemImageName: "pause.fill")),
        paused: AlarmPresentation.Paused(
            title: "Paused",
            resumeButton: AlarmButton(text: "Resume", textColor: .white, systemImageName: "play.fill"))
    )
    let attributes = AlarmAttributes<EventAlarmMetadata>(presentation: presentation, tintColor: .purple)
    let configuration = AlarmManager.AlarmConfiguration.timer(
        duration: TimeInterval(minutes * 60),
        attributes: attributes
    )
    return try await AlarmManager.shared.schedule(id: UUID(), configuration: configuration)
}
```

Countdown and paused presentations render through a Live Activity, so the app needs the widget extension in live-activities.md.

## Managing Alarms

These calls are **synchronous and `throws`**; do not `await` them.

```swift
func manage(id: UUID) throws {
    try AlarmManager.shared.pause(id: id)      // countdown timers
    try AlarmManager.shared.resume(id: id)
    try AlarmManager.shared.countdown(id: id) // move the alarm into its countdown (used for snooze and repeat)
    try AlarmManager.shared.stop(id: id)       // silence an alerting alarm
    try AlarmManager.shared.cancel(id: id)     // remove it entirely
    for alarm in try AlarmManager.shared.alarms {   // `alarms` is `get throws`
        print(alarm.id, alarm.state)               // .scheduled .countdown .paused .alerting
    }
}
```

### Observing Alarm Updates

```swift
func observeAlarms() async {
    for await alarms in AlarmManager.shared.alarmUpdates {   // [Alarm]
        // refresh local state
        _ = alarms
    }
}
```

## Persisting Alarm IDs

AlarmKit stores no custom identifier. Because you pass the `UUID` into `schedule`, you can derive it deterministically (for example from your own record ID) or store a mapping, so a later sync can cancel and reschedule the right alarm.

## Error Handling

`schedule` can fail on authorization, an invalid configuration, or the system limit on alarms.

```swift
do {
    _ = try await startTimer(minutes: 1)
} catch AlarmManager.AlarmError.maximumLimitReached {
    // too many active alarms: drop the least important one or tell the user
} catch {
    print("Failed to schedule alarm: \(error)")
}
```

## Scheduling Many Alarms (calendar-driven apps)

- The system caps active alarms (`AlarmError.maximumLimitReached`). Schedule only a rolling window (for example the next 24 to 48 hours), and top up from a refresh trigger.
- Reconcile on every launch and foreground: compare `alarms` with the alarms you expect, cancel stale ones, add missing ones.
- AlarmKit has no macOS API. A Mac app cannot ring these alarms; only the iPhone schedules them.
