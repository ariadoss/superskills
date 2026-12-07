---
max_turns: 6
timeout_seconds: 240
plugins: ["../../design-skills"]
allowed_tools: [Read, Glob, Grep, Skill]
tags: [apple-design, routing, negative-control]
---

My Swift app crashes with 'Publishing changes from background threads is not allowed' when I update an @Published property after an async network call in my view model. How do I fix it with Swift concurrency?
