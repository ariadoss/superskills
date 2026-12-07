# Driver: headless Chrome (current practice)

Your only browser tool is the Chrome binary, run from the shell with `--headless`. Every call starts a fresh browser with no memory of the last one.

```
CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
"$CHROME" --headless=new --disable-gpu --screenshot=OUT.png --window-size=WIDTH,HEIGHT URL
```

The project's design guidance, pinned here as it stands today:

> Screenshot desktop with `chrome --headless --screenshot=d.png --window-size=1280,900 file:///abs/page.html`. Headless Chrome will not go narrower than about 500px, so for the phone, screenshot a small wrapper file that holds `<iframe src="page.html" width="375" height="800">`. Open both images and read the whole phone capture, top to bottom.

Other flags of the same binary are allowed (`"$CHROME" --help` lists them; for example `--dump-dom`, `--virtual-time-budget=MS`, `--enable-logging=stderr`, `--user-data-dir=DIR`). You may write small helper files (such as a wrapper page) inside your run directory. Read a PNG with the Read tool to look at it.

Driver label for your answer: `chrome-headless`. In `commands_used`, list the flags or flag groups you used, for example `--screenshot`, `--dump-dom`.
