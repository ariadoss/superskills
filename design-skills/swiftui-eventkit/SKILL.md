---
name: swiftui-eventkit
description: Read calendar events with EventKit on iOS 17+ and macOS 14+. Use when requesting calendar access (full vs write-only), fetching upcoming events over a rolling window, filtering all-day, cancelled or declined events, reacting to EKEventStoreChanged, refreshing calendar sources, or extracting meeting links from event.url, notes and location. Not for CloudKit sync or background scheduling (see ios-cloudkit-sync, ios-background-processing).
metadata:
  author: superskills
  last_verified: 2026-12-04 against the iOS and macOS 26.5 SDK EventKit headers
---

# EventKit: Reading Calendar Events

Read-only use of EventKit for apps that show or act on upcoming events (reminders before meetings, menu-bar agendas, alarm scheduling). Targets iOS 17+ and macOS 14+. Names below were checked against the 26.5 SDK headers.

## 1. Permission

iOS 17 and macOS 14 split calendar access in two:

| Request | Lets you | Info.plist key |
|---------|----------|----------------|
| `requestFullAccessToEvents()` | Read and write all events | `NSCalendarsFullAccessUsageDescription` |
| `requestWriteOnlyAccessToEvents()` | Add events only; you cannot read any event back | `NSCalendarsWriteOnlyAccessUsageDescription` |

An app that **reads** calendars needs full access. With write-only access the store returns no events, so a reader app that requests it will look broken. `requestAccess(to:)` is deprecated since iOS 17 / macOS 14. The Info.plist key names come from Apple's documentation (they are not in the headers).

macOS: a sandboxed app also needs the Calendars entitlement `com.apple.security.personal-information.calendars`.

```swift
import EventKit

@MainActor
final class CalendarAccess {
    let store = EKEventStore()   // keep one long-lived store; events from one store do not work with another

    var canRead: Bool { EKEventStore.authorizationStatus(for: .event) == .fullAccess }

    func ensureFullAccess() async throws -> Bool {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess: return true
        case .notDetermined: return try await store.requestFullAccessToEvents()
        case .writeOnly, .denied, .restricted: return false   // send the user to Settings
        @unknown default: return false
        }
    }
}
```

`.writeOnly` is a distinct status: treat it as "cannot read", not as granted. The system prompts only once; after a denial the user must change it in Settings (iOS) or System Settings > Privacy & Security > Calendars (macOS). Changing access also posts `EKEventStoreChanged` (see section 4).

## 2. Fetch Events Over a Rolling Window

`predicateForEvents(withStart:end:calendars:)` plus `events(matching:)`. Facts from the header:

- The call is **synchronous**; run it off the main thread for large ranges.
- Results come back in **no guaranteed order**; sort them yourself.
- Ranges longer than **four years** are silently cut to the first four years.
- Recurring events are expanded into one `EKEvent` per occurrence inside the window.
- Pass `nil` calendars to search all of them, or pick a subset (for example the calendars the user toggled on).

```swift
func upcomingEvents(store: EKEventStore, from now: Date = .now, days: Int = 7,
                    calendars: [EKCalendar]? = nil) -> [EKEvent] {
    guard let end = Calendar.current.date(byAdding: .day, value: days, to: now) else { return [] }
    let predicate = store.predicateForEvents(withStart: now, end: end, calendars: calendars)
    return store.events(matching: predicate)
        .sorted { $0.startDate < $1.startDate }
}
```

Starting the window at "now" still returns events already in progress (they overlap the window). Filter on `endDate > now` if you do not want those.

## 3. Filter Out Noise

```swift
func isActionable(_ event: EKEvent) -> Bool {
    if event.isAllDay { return false }
    if event.status == .canceled { return false }
    // The current user's own attendee record carries their RSVP.
    if let me = event.attendees?.first(where: { $0.isCurrentUser }),
       me.participantStatus == .declined {
        return false
    }
    return true
}
```

- **All-day**: `event.isAllDay`. Birthdays and holidays arrive this way; the birthday calendar is a separate `EKCalendarType.birthday` calendar you can also exclude by calendar.
- **Declined**: `attendees` is `nil` for events with no invitees, so a missing record means "not invited", keep the event. `EKParticipantStatus` cases: `.unknown .pending .accepted .declined .tentative .delegated .completed .inProcess`.
- **Cancelled**: the header says `EKEvent.status` offers four values but `.canceled` is the only reliable one.
- **Free time**: `event.availability == .free` marks "show as free"; decide whether that counts as a meeting for your app.
- **Identity**: recurring occurrences share `eventIdentifier`/`calendarItemIdentifier`. Key an occurrence by identifier plus `startDate` (or `occurrenceDate`). Exchange identifiers can differ between iOS and macOS and between devices, so do not use them as a cross-device sync key; use `calendarItemExternalIdentifier` with the occurrence date and expect it to be imperfect.

## 4. EKEventStoreChanged

```swift
func observeChanges(store: EKEventStore, onChange: @escaping @Sendable () -> Void) -> NSObjectProtocol {
    NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { _ in
        onChange()   // re-fetch; coalesce bursts
    }
}
```

What the header documents:
- It is posted when the database changes through another process, another store in the same process, or your own save/remove, **and when the user changes calendar access**.
- When it arrives, treat every `EKEvent` you hold as invalid and **re-fetch** with a new predicate. For one event you are actively editing, `event.refresh()` returns `false` if it is gone.
- It carries no payload that says what changed, and can fire in bursts (a sync can post many). Debounce, then re-run your window query and diff.

Limits (inference from how notifications work, not an Apple guarantee, so test on a device):
- It is an in-process `NotificationCenter` notification, so it only reaches your code **while your process is running**. A suspended or terminated app is not woken by it, and EventKit documents no background-launch path for calendar changes.
- Therefore re-fetch on every launch and every return to foreground, regardless of whether you saw a notification.
- To keep scheduled work (local notifications, AlarmKit alarms) current while the app is not running, you need another trigger: a `BGAppRefreshTask`, a silent push from your own server, or a push from CloudKit sync. See `ios-background-processing`. The system decides when these run; do not promise exact timing.
- Always reconcile: compute the desired set from the fresh fetch, then cancel stale and add missing scheduled items.

## 5. Refreshing Sources

`store.refreshSourcesIfNecessary()` asks the system to pull from remote accounts (iCloud, Google, Exchange) **if it thinks that is needed**. It returns immediately, only updates the store's data, and gives no completion callback. When fresh data lands you get `EKEventStoreChanged`, which is your cue to re-fetch. It is unavailable on watchOS (sync is automatic). Call it on foreground, not on a timer.

## 6. Extracting Meeting URLs

Providers put the join link in different places. Check in this order, then take the first hit:

1. `event.url` (`EKCalendarItem.URL`), often set by Exchange or Google imports.
2. `event.location`: sometimes a bare URL.
3. `event.notes`: free text, often the full invitation body.

```swift
func meetingURL(for event: EKEvent) -> URL? {
    if let url = event.url, isJoinLink(url) { return url }
    for text in [event.location, event.notes].compactMap({ $0 }) {
        if let url = firstJoinLink(in: text) { return url }
    }
    return nil
}

private let joinHosts = ["zoom.us", "meet.google.com", "teams.microsoft.com", "teams.live.com",
                         "webex.com", "whereby.com", "gotomeeting.com", "around.co"]

private func isJoinLink(_ url: URL) -> Bool {
    guard let host = url.host?.lowercased() else { return false }
    return joinHosts.contains { host == $0 || host.hasSuffix("." + $0) }
}

private func firstJoinLink(in text: String) -> URL? {
    guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return nil }
    let range = NSRange(text.startIndex..., in: text)
    return detector.matches(in: text, range: range)
        .compactMap(\.url)
        .first(where: isJoinLink)
}
```

Notes:
- Keep the host allowlist a data table, not logic; it will need additions. Fall back to "first `http(s)` URL in the location" if you want a looser rule.
- Open links only with `https` (or the provider's documented scheme) and show the host to the user before launching on their behalf.
- Notes can be HTML or very long; the data detector handles both. Do not log notes, they are private.
- Do not confuse this with the `EKVirtualConference*` classes: those are for calendar-extension providers that supply conference info, not for reading links off events.

## Review Checklist

- [ ] Info.plist has `NSCalendarsFullAccessUsageDescription` (and the macOS sandbox calendar entitlement if sandboxed)
- [ ] Uses `requestFullAccessToEvents`, not the deprecated `requestAccess(to:)`; `.writeOnly` handled as "cannot read"
- [ ] One long-lived `EKEventStore`
- [ ] Fetch is bounded (rolling window), sorted, and off the main thread when large
- [ ] All-day, cancelled and declined events filtered; `attendees == nil` handled
- [ ] `EKEventStoreChanged` re-fetches rather than reusing old `EKEvent`s, and bursts are debounced
- [ ] Launch and foreground always re-fetch; no reliance on the notification waking the app
- [ ] Meeting URL search covers `url`, `location`, `notes`

## References

- EventKit overview: https://developer.apple.com/documentation/eventkit
- Accessing the event store: https://developer.apple.com/documentation/eventkit/accessing-the-event-store
- Accessing Calendar using EventKit and EventKitUI: https://developer.apple.com/documentation/eventkit/accessing-calendars-using-eventkit-and-eventkitui
- EKEventStore: https://developer.apple.com/documentation/eventkit/ekeventstore
- `requestFullAccessToEvents`: https://developer.apple.com/documentation/eventkit/ekeventstore/requestfullaccesstoevents(completion:)
- `predicateForEvents(withStart:end:calendars:)`: https://developer.apple.com/documentation/eventkit/ekeventstore/predicateforevents(withstart:end:calendars:)
- `refreshSourcesIfNecessary()`: https://developer.apple.com/documentation/eventkit/ekeventstore/refreshsourcesifnecessary()
- `EKEventStoreChanged`: https://developer.apple.com/documentation/foundation/nsnotification/name/ekeventstorechanged
- EKParticipantStatus: https://developer.apple.com/documentation/eventkit/ekparticipantstatus
- NSCalendarsFullAccessUsageDescription: https://developer.apple.com/documentation/bundleresources/information-property-list/nscalendarsfullaccessusagedescription
- Source of truth for signatures: `EventKit.framework/Headers/EKEventStore.h`, `EKEvent.h`, `EKParticipant.h` in the Xcode SDK
