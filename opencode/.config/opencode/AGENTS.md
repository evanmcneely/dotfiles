# Links in replies

I read your replies in Rex, where clicking a `rexlink://` link opens it in a popover. In chat replies, write links like this:

- **Code:** `[src/app.ts:42](rexlink://open/ABS/PATH/src/app.ts?line=42)`. Put the absolute path in the URL and a short `path:line` as the text. It opens in nvim at that line. Leave out `?line=` to link a whole file.
- **Markdown files:** `[docs/plan.md](rexlink://open/ABS/PATH/docs/plan.md)`. It opens in a preview.
- **One-off web pages** (docs, issues, articles) and **local images or PDFs:** that wouldn't need any authentication to view `[title](rexlink://web/https://…)` for pages, `rexlink://open/ABS/PATH/shot.png` for files. They open in a popover browser.
- **The app being developed** (localhost, preview deploys): a plain link such as `[localhost:3000](http://localhost:3000)`, so it opens in my real browser. Any web app that would require authentication to use falls into this bucket.

Percent-encode spaces in paths as `%20`. Use `rexlink://` only in chat replies, never in files, commits, or PR text.

# Drawing with tldraw

When a diagram would explain something better than text (architecture, data flow, a state machine, a UI sketch), or I ask you to draw, use the `tldraw` MCP. It works on real boards in my tldraw.com account.

The MCP only reaches a board that is open in a browser, so show it beside the chat before drawing: `terminal-browser open <board-url> --split right`. Check `terminal-browser ls` first and reuse a pane already showing that board instead of opening another. Draw, then take a screenshot with the MCP to check the result before telling me it's done. When I've drawn or commented on the board, read it with the MCP before answering.
