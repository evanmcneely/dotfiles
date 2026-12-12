-- Opens links in a large floating popover over the window you're looking at.
--
-- Links use the rexlink:// scheme, which RexLink.app (rex/linkhandler) hands
-- to the open_link action:
--
--   rexlink://open/ABS/PATH?line=42&col=7   code in nvim, .md in tkmp,
--                                           images/html/pdf in terminal-browser
--   rexlink://web/https://example.com       terminal-browser
--
-- One nvim popover lives per session and is reused (its buffers and LSP stay
-- warm): later links open in it over its --listen socket. Browser and tkmp
-- popovers are replaced by the next link of their kind. Quitting the program
-- closes its popover. With split = true (cmd+ctrl+click), the link opens in a
-- new split right of the focused pane instead.
--
-- Keys: cmd+shift+o hides or shows the last popover. "Move Popover Into a
-- Split" is in the palette.

local browser = require("browser")
local tkmp = require("tkmp")

local T = "com.superlogical.terminal"
local HOME = os.getenv("HOME")
local state_dir = HOME .. "/.local/state/rex"
local bounds = { 0.04, 0.04, 0.92, 0.92 }
local nvim_bin = "/opt/homebrew/bin/nvim"

local LABEL = { nvim = "rexlink:nvim", web = "rexlink:web", md = "rexlink:md" }

-- The popover each session opened last, for the toggle key and as the
-- session to use when a link names none.
local last_layer = {}
local last_session

local function decode(s)
	return (s:gsub("%%(%x%x)", function(h)
		return string.char(tonumber(h, 16))
	end))
end

local function encode_path(p)
	return (p:gsub("[^%w%-._~/]", function(c)
		return string.format("%%%02X", c:byte())
	end))
end

local function exists(path)
	local f = io.open(path, "r")
	if f then
		f:close()
		return true
	end
	return false
end

local function is_dir(path)
	local ok, res = pcall(rex.exec, { "/bin/test", "-d", path }, { timeout = 1 })
	return ok and res and res.ok
end

local function ext(path)
	return (path:match("%.([%w]+)$") or ""):lower()
end

local WEB_EXT = {
	png = true, jpg = true, jpeg = true, gif = true, webp = true, svg = true, bmp = true,
	ico = true, avif = true, html = true, htm = true, pdf = true,
}
local MD_EXT = { md = true, markdown = true, mdx = true }

-- Splits a trailing :line or :line:col off a path that doesn't exist with it.
local function split_location(path)
	if exists(path) then
		return path
	end
	local p, line, col = path:match("^(.-):(%d+):(%d+)$")
	if not p then
		p, line = path:match("^(.-):(%d+)$")
	end
	if p then
		return p, tonumber(line), tonumber(col)
	end
	return path
end

-- What a link points at: { kind = "nvim"|"web"|"md", path?, url?, line?, col? }.
local function parse(link)
	link = link:match("^%s*(.-)%s*$")
	local web = link:match("^rexlink://web/(.+)$")
	if web then
		if web:lower():match("^https?%%3a") then
			web = decode(web)
		end
		return { kind = "web", url = browser.to_url(web) }
	end
	if link:lower():match("^https?://") then
		return { kind = "web", url = link }
	end

	local path, query = link:match("^rexlink://open(/[^?#]*)%??([^#]*)")
	if path then
		path = decode(path)
	else
		path = link:gsub("^file://[^/]*", "")
		path = decode(path)
		if path:sub(1, 2) == "~/" then
			path = HOME .. path:sub(2)
		end
	end
	local line, col
	path, line, col = split_location(path)
	for k, v in (query or ""):gmatch("([^&=]+)=([^&]*)") do
		if k == "line" then
			line = tonumber(v)
		elseif k == "col" then
			col = tonumber(v)
		end
	end
	if path:sub(1, 1) ~= "/" then
		return nil, "not an absolute path: " .. path
	end
	if not exists(path) then
		return nil, "no such file: " .. path
	end
	local e = ext(path)
	if MD_EXT[e] then
		return { kind = "md", path = path }
	elseif WEB_EXT[e] then
		return { kind = "web", url = "file://" .. encode_path(path) }
	end
	return { kind = "nvim", path = path, line = line, col = col }
end

local function view(session_id)
	local v = rex.call("session.view", { session_id = session_id })
	return v and v.windows and v or nil
end

local function sessions()
	local res = rex.call("session.list")
	return res and res.sessions or {}
end

-- Every terminal block in a session, with its window.
local function blocks_of(v)
	local out = {}
	for _, w in ipairs(v.windows) do
		for _, layer in ipairs(w.layers or {}) do
			for _, b in ipairs(layer.blocks or {}) do
				out[#out + 1] = { block = b, layer = layer, window_id = w.window_id }
			end
		end
	end
	return out
end

local function cwd_of(block_id)
	local p = rex.block.call(T, "process", { block_id = block_id })
	if p then
		for _, proc in ipairs({ p.foreground or {}, p.child or {} }) do
			if proc.cwd then
				return proc.cwd
			end
		end
	end
	local d = rex.block.call(T, "pwd", { block_id = block_id })
	if d and d.pwd then
		return (decode(d.pwd:gsub("^file://[^/]*", "")))
	end
end

-- The session to open in: the one the app says is in front, else the one
-- with a pane in the deepest directory holding the file, else the last one.
local function pick_session(requested, path)
	if requested and requested ~= "" then
		if not requested:match("^session:") then
			requested = "session:" .. requested
		end
		if view(requested) then
			return requested
		end
	end
	if path then
		local best, best_len
		for _, s in ipairs(sessions()) do
			local v = view(s.session_id)
			for _, entry in ipairs(v and blocks_of(v) or {}) do
				local cwd = entry.block.creator_name == T and cwd_of(entry.block.block_id)
				if cwd and (path == cwd or path:sub(1, #cwd + 1) == cwd .. "/") and (not best_len or #cwd > best_len) then
					best, best_len = s.session_id, #cwd
				end
			end
		end
		if best then
			return best
		end
	end
	if last_session and view(last_session) then
		return last_session
	end
	local first = sessions()[1]
	return first and first.session_id
end

local function find_popover(v, label)
	for _, entry in ipairs(blocks_of(v)) do
		if entry.layer.kind == "floating" and entry.block.label == label then
			return entry
		end
	end
end

local function terminal(label, options)
	return rex.layout.block({ flavor = T .. ".shell", label = label, options = options })
end

local function open_layer(session_id, window_id, layout)
	local res, err = rex.call("session.new_layer", {
		session_id = session_id,
		window_id = window_id,
		bounds = bounds,
		focus = true,
		layout = layout,
	})
	if not res then
		error(err, 0)
	end
	return res.layer_id
end

local function open_split(session_id, window_id, layout)
	local res, err = rex.call("session.new_split", {
		session_id = session_id,
		window_id = window_id,
		direction = "horizontal",
		side = "after",
		focus = true,
		layout = layout,
	})
	if not res then
		error(err, 0)
	end
	return res.block_ids[1]
end

local function show(session_id, layer_id)
	rex.call("session.set_layer_state", { session_id = session_id, layer_id = layer_id, state = "normal", focus = true })
end

local function project_root(path)
	local dir = is_dir(path) and path or path:match("^(.*)/[^/]*$")
	local ok, res = pcall(rex.exec, { "/usr/bin/git", "-C", dir, "rev-parse", "--show-toplevel" }, { timeout = 2 })
	if ok and res and res.ok then
		return (res.stdout:gsub("%s+$", ""))
	end
	return dir
end

local function nvim_remote(sock, args)
	local cmd = { nvim_bin, "--server", sock }
	for _, a in ipairs(args) do
		cmd[#cmd + 1] = a
	end
	local ok, res = pcall(rex.exec, cmd, { timeout = 2 })
	return ok and res and res.ok
end

local function jump_of(target)
	return string.format("call cursor(%d,%d)", target.line or 1, target.col or 1)
end

local function open_nvim(session_id, window_id, target)
	local v = view(session_id)
	local sock = state_dir .. "/nvim-" .. session_id:gsub("[^%w%-]", "_") .. ".sock"
	local jump = jump_of(target)
	local existing = find_popover(v, LABEL.nvim)

	if existing and nvim_remote(sock, { "--remote-expr", "1" }) then
		nvim_remote(sock, { "--remote-send", "<C-\\><C-N>" })
		nvim_remote(sock, { "--remote", target.path })
		if target.line then
			nvim_remote(sock, { "--remote-expr", "execute(['normal! m''', '" .. jump .. "', 'normal! zz'])" })
		end
		show(session_id, existing.layer.layer_id)
		return existing.layer.layer_id
	end
	if existing then
		rex.call("session.close_layer", { session_id = session_id, layer_id = existing.layer.layer_id })
	end
	rex.exec({ "mkdir", "-p", state_dir })
	os.remove(sock)
	return open_layer(session_id, window_id, terminal(LABEL.nvim, {
		command = { "nvim", "--listen", sock, "+" .. jump, "+normal! zz", target.path },
		interactive = true,
		cwd = project_root(target.path),
	}))
end

-- A new browser or tkmp link replaces the popover rather than reusing it.
local function replace(session_id, window_id, label, layout)
	local existing = find_popover(view(session_id), label)
	if existing then
		rex.call("session.close_layer", { session_id = session_id, layer_id = existing.layer.layer_id })
	end
	return open_layer(session_id, window_id, layout)
end

local function md_layout(target)
	return terminal(LABEL.md, {
		command = { tkmp.bin, target.path },
		shell = "none",
		cwd = target.path:match("^(.*)/"),
	})
end

-- A split is a pane of its own, so it gets a fresh program every time.
local function split_layout(target)
	if target.kind == "nvim" then
		return terminal(LABEL.nvim, {
			command = { "nvim", "+" .. jump_of(target), "+normal! zz", target.path },
			interactive = true,
			cwd = project_root(target.path),
		})
	elseif target.kind == "md" then
		return md_layout(target)
	end
	return browser.layout(target.url, LABEL.web)
end

local function open_link(link, requested_session, split)
	local target, err = parse(link)
	if not target then
		error("open_link: " .. err, 0)
	end
	local session_id = pick_session(requested_session, target.path)
	if not session_id then
		error("open_link: no Rex session to open in", 0)
	end
	local window_id = view(session_id).active_window_id
	if split then
		local block_id = open_split(session_id, window_id, split_layout(target))
		return { session_id = session_id, block_id = block_id, kind = target.kind, split = true }
	end
	local layer_id
	if target.kind == "nvim" then
		layer_id = open_nvim(session_id, window_id, target)
	elseif target.kind == "md" then
		layer_id = replace(session_id, window_id, LABEL.md, md_layout(target))
	else
		layer_id = replace(session_id, window_id, LABEL.web, browser.layout(target.url, LABEL.web))
	end
	last_layer[session_id] = layer_id
	last_session = session_id
	return { session_id = session_id, layer_id = layer_id, kind = target.kind }
end

rex.action({
	name = "open_link",
	title = "Open Link in a Popover…",
	description = "Open a rexlink://, file path, or URL in nvim, tkmp, or terminal-browser floating over the window, or in a split with split = true",
	category = "Links",
	args = { url = "string?", session = "string?", split = "boolean?" },
	run = function(ctx, args)
		local url = args.url
		if not url or url == "" then
			url = rex.ui.input({ title = "Open in a popover", placeholder = "Path, path:line, or URL" })
			if type(url) == "table" then
				url = url.text
			end
			if not url or url == "" then
				return
			end
		end
		return open_link(url, args.session or ctx.session_id, args.split)
	end,
})

-- The popover this session opened last, if it's still open.
local function current_popover(session_id)
	local v = view(session_id)
	if not v then
		return
	end
	local fallback
	for _, entry in ipairs(blocks_of(v)) do
		local label = entry.block.label or ""
		if entry.layer.kind == "floating" and label:match("^rexlink:") then
			if entry.layer.layer_id == last_layer[session_id] then
				return entry
			end
			fallback = fallback or entry
		end
	end
	return fallback
end

rex.action({
	name = "link_popover_toggle",
	title = "Hide or Show the Link Popover",
	category = "Links",
	run = function(ctx)
		local entry = ctx.session_id and current_popover(ctx.session_id)
		if not entry then
			return
		end
		if entry.layer.state == "minimized" then
			show(ctx.session_id, entry.layer.layer_id)
		else
			rex.call("session.set_layer_state", {
				session_id = ctx.session_id,
				layer_id = entry.layer.layer_id,
				state = "minimized",
			})
		end
		last_layer[ctx.session_id] = entry.layer.layer_id
	end,
})

rex.action({
	name = "link_popover_promote",
	title = "Move Popover Into a Split",
	category = "Links",
	run = function(ctx)
		local entry = ctx.session_id and current_popover(ctx.session_id)
		if not entry then
			error("No link popover is open", 0)
		end
		local anchor
		for _, w in ipairs(view(ctx.session_id).windows) do
			if w.window_id == entry.window_id then
				for _, layer in ipairs(w.layers or {}) do
					if layer.kind == "tiled" then
						for _, b in ipairs(layer.blocks or {}) do
							anchor = anchor or b.block_id
							if b.block_id == ctx.block_id then
								anchor = b.block_id
							end
						end
					end
				end
			end
		end
		if not anchor then
			error("No pane to split beside", 0)
		end
		local res, err = rex.call("session.move_block", {
			session_id = ctx.session_id,
			block_id = entry.block.block_id,
			anchor_block_id = anchor,
		})
		if not res then
			error(err, 0)
		end
		rex.call("session.focus_block", { session_id = ctx.session_id, block_id = entry.block.block_id })
	end,
})

rex.bind("cmd+shift+o", "link_popover_toggle")
