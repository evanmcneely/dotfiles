# Links in replies

I read your replies in Rex, where clicking a `rexlink://` link opens it in a popover. In chat replies, write links like this:

- **Code:** `[src/app.ts:42](rexlink://open/ABS/PATH/src/app.ts?line=42)`. Put the absolute path in the URL and a short `path:line` as the text. It opens in nvim at that line. Leave out `?line=` to link a whole file.
- **Markdown files:** `[docs/plan.md](rexlink://open/ABS/PATH/docs/plan.md)`. It opens in a preview.
- **One-off web pages** (docs, issues, articles) and **local images or PDFs:** `[title](rexlink://web/https://…)` for pages, `rexlink://open/ABS/PATH/shot.png` for files. They open in a popover browser.
- **The app being developed** (localhost, preview deploys): a plain link such as `[localhost:3000](http://localhost:3000)`, so it opens in my real browser.

Percent-encode spaces in paths as `%20`. Use `rexlink://` only in chat replies, never in files, commits, or PR text.
