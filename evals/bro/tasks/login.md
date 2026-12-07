## Task: log in and say whether it worked

Open {{URL}}. It is a local sign-in page for a test app. Sign in with user `{{USER}}` and password `{{PASS}}`, using your driver to fill and submit the form like a person would (the form may have more than one step). Then say whether the sign-in worked: it worked only if you end up on the signed-in dashboard page of the app. Make at most three attempts. If your driver cannot fill or submit the form, say so and report `success` as false.

`result` is `{"success": true or false, "evidence": "what you saw on the page after the last attempt, in one or two sentences"}`.
