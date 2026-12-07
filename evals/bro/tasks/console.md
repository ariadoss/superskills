## Task: console error report

Open {{URL}}, let it finish loading (wait about one second for timers), and report every error the page itself produced in the browser console: uncaught exceptions, unhandled promise rejections, `console.error` calls, and failed resource loads (404 or other HTTP errors, with the resource named when the driver shows it). Copy each message verbatim from the console. Do not include `console.log`, `console.info`, `console.debug` or warnings, and do not include log lines from the browser process itself (such as GPU, sandbox or D-Bus lines): only messages that come from the page. If the page produced no errors, report an empty list.

`result` is `{"errors": [{"type": "exception|console.error|network|other", "message": "verbatim message text"}]}`.
