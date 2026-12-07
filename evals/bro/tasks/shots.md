## Task: screenshots at three widths

Open {{URL}} and save three PNG screenshots of it into `{{SHOTS_DIR}}` (create the directory if it does not exist):

- `1280.png` at a viewport 1280 pixels wide and 900 tall
- `768.png` at a viewport 768 pixels wide and 1024 tall
- `375.png` at a viewport 375 pixels wide and 800 tall

The PNG file's pixel width must equal the viewport width in its name (1280, 768, 375), at device scale factor 1, and the picture must show the rendered page, not a blank or error page. A screenshot at the wrong width or a blank one does not count. Do not resize or crop the files afterwards.

`result` is `{"files": ["<path of the 1280 file>", "<path of the 768 file>", "<path of the 375 file>"]}`.
