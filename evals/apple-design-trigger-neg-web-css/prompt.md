---
max_turns: 6
timeout_seconds: 240
plugins: ["../../design-skills"]
allowed_tools: [Read, Glob, Grep, Skill]
tags: [apple-design, routing, negative-control]
---

Review the CSS for my marketing site's hero section. The spacing feels uneven and the heading hierarchy is weak.

```css
.hero { padding: 37px 12px 90px; display: flex; gap: 11px; }
.hero h1 { font-size: 22px; font-weight: 500; }
.hero h2 { font-size: 21px; font-weight: 500; color: #999; }
.hero .cta { background: #3b82f6; padding: 4px 8px; }
```
