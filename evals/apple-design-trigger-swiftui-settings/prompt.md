---
max_turns: 6
timeout_seconds: 240
plugins: ["../../design-skills"]
allowed_tools: [Read, Glob, Grep, Skill]
tags: [apple-design, routing, positive]
---

Here's the settings screen for my SwiftUI app. Can you review it against Apple's HIG and tell me what's off?

```swift
struct SettingsView: View {
    @State private var notifications = true
    @State private var haptics = true
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("SETTINGS").font(.system(size: 11)).foregroundColor(.gray)
            HStack { Text("Notifications"); Spacer(); Toggle("", isOn: $notifications) }
            HStack { Text("Haptics"); Spacer(); Toggle("", isOn: $haptics) }
            Button("Delete account") { }.frame(height: 28)
        }.padding(8)
    }
}
```
