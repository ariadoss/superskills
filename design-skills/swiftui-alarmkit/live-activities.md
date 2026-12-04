# Live Activities Integration

Showing alarm countdowns on the Lock Screen and Dynamic Island with a widget extension. Typechecked against the iOS 26.5 SDK.

## Why a Widget Extension

Countdown and paused presentations are drawn by a Live Activity. Without a widget extension whose `ActivityConfiguration` targets your `AlarmAttributes<Metadata>`, those states have no UI. The alert state is drawn by the system.

## Setup

1. In Xcode add a Widget Extension target (File > New > Target > Widget Extension).
2. Share your `AlarmMetadata` type with both the app and the extension target.
3. Implement and register the activity configuration.

`AlarmAttributes` is **generic over your metadata type**, so the widget names that type:

```swift
import WidgetKit
import SwiftUI
import AlarmKit

struct EventAlarmMetadata: AlarmMetadata {
    let eventTitle: String
    let meetingURL: URL?
}

struct AlarmActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: AlarmAttributes<EventAlarmMetadata>.self) { context in
            // Lock Screen
            VStack(alignment: .leading) {
                Text(context.attributes.presentation.alert.title).font(.headline)
                if let metadata = context.attributes.metadata {
                    Text(metadata.eventTitle).font(.subheadline)
                }
                switch context.state.mode {
                case .countdown(let countdown):
                    Text(timerInterval: Date.now...countdown.fireDate, countsDown: true)
                case .paused(let paused):
                    Text("Paused, \(Int(paused.totalCountdownDuration)) s total")
                case .alert:
                    Text("Ringing")
                @unknown default:
                    EmptyView()
                }
            }
            .tint(context.attributes.tintColor)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.center) {
                    Text(context.attributes.presentation.alert.title)
                }
            } compactLeading: {
                Image(systemName: "alarm.fill")
            } compactTrailing: {
                Image(systemName: "timer")
            } minimal: {
                Image(systemName: "alarm.fill")
            }
        }
    }
}

@main
struct MyAppWidgets: WidgetBundle {
    var body: some Widget {
        AlarmActivityWidget()
    }
}
```

## What the Context Gives You

- `context.attributes.presentation`: the `AlarmPresentation` you scheduled with (`.alert`, `.countdown?`, `.paused?`). The title lives on each state, for example `presentation.alert.title`.
- `context.attributes.metadata`: your `Metadata?`.
- `context.attributes.tintColor`: a non-optional `Color`.
- `context.state` is an `AlarmPresentationState` with `alarmID` and `mode` (`.alert`, `.countdown(fireDate, startDate, ...)`, `.paused(...)`).

## Custom AlarmMetadata

`AlarmMetadata` requires `Codable`, `Hashable` and `Sendable`. Keep the payload small; it travels with the Live Activity.

```swift
struct MyAlarmMetadata: AlarmMetadata {
    let category: String
    let iconName: String
}
```

Pass it at scheduling time through `AlarmAttributes(presentation:metadata:tintColor:)` (see presentation.md).

## Anti-Patterns

```swift
// WRONG: defining your own AlarmAttributes, or ActivityConfiguration(for: AlarmAttributes.self) with no generic argument
// RIGHT: ActivityConfiguration(for: AlarmAttributes<YourMetadata>.self)
```

## Checklist

- [ ] Widget extension target added to the Xcode project
- [ ] `ActivityConfiguration(for: AlarmAttributes<YourMetadata>.self)` implemented
- [ ] Widget registered in the `WidgetBundle`
- [ ] The metadata type is in both targets
- [ ] Lock Screen and Dynamic Island (compact, expanded, minimal) checked on a real device
