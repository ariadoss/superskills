# Alarm Presentation

Customizing the alarm UI for the alert, countdown and paused states, buttons, intents, and `AlarmAttributes`. Typechecked against the iOS 26.5 SDK.

## Presentation States

`AlarmPresentation` bundles three optional-ish states:

```swift
AlarmPresentation(alert: Alert, countdown: Countdown? = nil, paused: Paused? = nil)
```

| State | Type | When shown |
|-------|------|-----------|
| Alert | `AlarmPresentation.Alert` (required) | The alarm fires or a timer reaches zero |
| Countdown | `AlarmPresentation.Countdown` | A timer or snooze is counting down |
| Paused | `AlarmPresentation.Paused` | A timer is paused |

## AlarmButton

There are no factory methods such as `.snoozeButton()`. Build buttons yourself:

```swift
AlarmButton(text: "Snooze", textColor: .white, systemImageName: "zzz")
```

`text` is a `LocalizedStringResource`; `systemImageName` is an SF Symbol name.

## AlarmPresentation.Alert

```swift
// iOS 26.1+: the system supplies the stop control
AlarmPresentation.Alert(title: "Wake Up!")

// With a secondary button
AlarmPresentation.Alert(
    title: "Morning Alarm",
    secondaryButton: AlarmButton(text: "Snooze", textColor: .white, systemImageName: "zzz"),
    secondaryButtonBehavior: .countdown
)
```

The initializer with `stopButton:` still exists for iOS 26.0 but is deprecated as of 26.1 ("stopButton is deprecated and will no longer be used").

### Secondary button behavior

| `secondaryButtonBehavior` | Effect |
|---------------------------|--------|
| `.countdown` | Tapping the button re-enters a countdown (snooze or repeat), sized by `postAlert`. Set `Alarm.CountdownDuration(preAlert:postAlert:)` on the configuration. |
| `.custom` | Tapping runs your `secondaryIntent` (a `LiveActivityIntent`) passed to `AlarmConfiguration`. Use it for "Open app" style actions. |

```swift
struct OpenEventIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Open event"
    @Parameter(title: "Event ID") var eventID: String
    init() {}
    init(eventID: String) { self.eventID = eventID }
    func perform() async throws -> some IntentResult { .result() }
}

let alert = AlarmPresentation.Alert(
    title: "Standup in 5 minutes",
    secondaryButton: AlarmButton(text: "Open", textColor: .white, systemImageName: "arrow.up.forward.app"),
    secondaryButtonBehavior: .custom
)
let configuration = AlarmManager.AlarmConfiguration.alarm(
    schedule: .fixed(date),
    attributes: AlarmAttributes<EventAlarmMetadata>(presentation: AlarmPresentation(alert: alert), tintColor: .blue),
    secondaryIntent: OpenEventIntent(eventID: "abc")
)
```

Test the alert and its buttons on a physical device.

## AlarmPresentation.Countdown and Paused

```swift
AlarmPresentation.Countdown(
    title: "Cooking Timer",
    pauseButton: AlarmButton(text: "Pause", textColor: .white, systemImageName: "pause.fill")  // optional
)

AlarmPresentation.Paused(
    title: "Timer Paused",
    resumeButton: AlarmButton(text: "Resume", textColor: .white, systemImageName: "play.fill")
)
```

## AlarmAttributes

```swift
AlarmAttributes<Metadata>(
    presentation: AlarmPresentation,
    metadata: Metadata? = nil,
    tintColor: Color            // non-optional
)
```

`Metadata` is your own `AlarmMetadata` type. When you have no data to carry, declare an empty one: `struct NoMetadata: AlarmMetadata {}`.

## Complete Timer Example

```swift
func scheduleFocusTimer() async throws -> Alarm {
    let presentation = AlarmPresentation(
        alert: AlarmPresentation.Alert(
            title: "Focus Session Complete",
            secondaryButton: AlarmButton(text: "Repeat", textColor: .white, systemImageName: "repeat"),
            secondaryButtonBehavior: .countdown
        ),
        countdown: AlarmPresentation.Countdown(
            title: "Focus Session",
            pauseButton: AlarmButton(text: "Pause", textColor: .white, systemImageName: "pause.fill")),
        paused: AlarmPresentation.Paused(
            title: "Session Paused",
            resumeButton: AlarmButton(text: "Resume", textColor: .white, systemImageName: "play.fill"))
    )
    let configuration = AlarmManager.AlarmConfiguration(
        countdownDuration: Alarm.CountdownDuration(preAlert: 1800, postAlert: 120),
        attributes: AlarmAttributes<NoMetadata>(presentation: presentation, tintColor: .purple)
    )
    return try await AlarmManager.shared.schedule(id: UUID(), configuration: configuration)
}
struct NoMetadata: AlarmMetadata {}
```

## Anti-Patterns

```swift
// WRONG: result builder form, label-style button, factory methods
try await AlarmManager.shared.schedule(id: id) { AlarmPresentation.Alert(title: "x", stopButton: AlarmButton(label: "Stop"), secondaryButton: .snoozeButton()) }

// RIGHT: build a configuration and pass it
try await AlarmManager.shared.schedule(id: id, configuration: configuration)

// WRONG: countdown presentation with no widget extension (nothing renders on the Lock Screen)
// RIGHT: implement ActivityConfiguration(for: AlarmAttributes<YourMetadata>.self), see live-activities.md
```
