## Task: layout defect report

Open {{URL}} at three viewport widths: 1280 (900 tall), 768 (1024 tall) and 375 (800 tall). Save a screenshot at each into `{{SHOTS_DIR}}` (`1280.png`, `768.png`, `375.png`) and look at each one with the Read tool. You may also inspect the page with your driver (element sizes, scroll width).

Report visible layout defects: content that overflows the viewport or makes the page scroll sideways, elements that overlap and hide each other, text that is clipped or cut off, content squeezed unreadably narrow, or anything else that is visibly broken. Only report a defect you can see or measure at one of the three widths. If the page is fine at all three widths, report an empty list. Do not report design taste (colours, spacing preferences) and do not guess.

`result` is `{"defects": [{"viewport": 375, "kind": "overflow|overlap|clipped|other", "description": "what is wrong and where, in one or two sentences"}]}`. Name the viewport where you saw it (use 0 if it shows at all three).
