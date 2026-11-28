-- Opens links in a large floating popover over the window you're looking at.
--
-- Links use the rexlink:// scheme, which RexLink.app (rex/linkhandler) hands
-- to the open_link action:
--
--   rexlink://open/ABS/PATH?line=42&col=7   code in nvim, .md in tkmp,
--                                           images/html/pdf in Ladybird
--   rexlink://web/https://example.com       Ladybird
--
-- One nvim popover lives per session and is reused (its buffers and LSP stay
-- warm): later links open in it over its --listen socket. Ladybird and tkmp
-- popovers are replaced by the next link of their kind. Quitting the program
-- closes its popover.
--
-- Keys: cmd+shift+o hides or shows the last popover, cmd+shift+l opens the
-- link or path:line nearest the cursor, which also covers plain paths and
-- URLs that programs print. "Move Popover Into a Split" is in the palette.

local ladybird = require("ladybird")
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
		return { kind = "web", url = ladybird.to_url(web) }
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

local function open_nvim(session_id, window_id, target)
	local v = view(session_id)
	local sock = state_dir .. "/nvim-" .. session_id:gsub("[^%w%-]", "_") .. ".sock"
	local line, col = target.line or 1, target.col or 1
	local jump = string.format("call cursor(%d,%d)", line, col)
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

-- Ladybird and tkmp can't be pointed elsewhere once running, so a new link
-- replaces the popover.
local function replace(session_id, window_id, label, layout)
	local existing = find_popover(view(session_id), label)
	if existing then
		rex.call("session.close_layer", { session_id = session_id, layer_id = existing.layer.layer_id })
	end
	return open_layer(session_id, window_id, layout)
end

local function open_link(link, requested_session)
	local target, err = parse(link)
	if not target then
		error("open_link: " .. err, 0)
	end
	local session_id = pick_session(requested_session, target.path)
	if not session_id then
		error("open_link: no Rex session to open in", 0)
	end
	local window_id = view(session_id).active_window_id
	local layer_id
	if target.kind == "nvim" then
		layer_id = open_nvim(session_id, window_id, target)
	elseif target.kind == "md" then
		layer_id = replace(session_id, window_id, LABEL.md, terminal(LABEL.md, {
			command = { tkmp.bin, target.path },
			shell = "none",
			cwd = target.path:match("^(.*)/"),
		}))
	else
		layer_id = replace(session_id, window_id, LABEL.web, ladybird.layout(target.url, LABEL.web))
	end
	last_layer[session_id] = layer_id
	last_session = session_id
	return { session_id = session_id, layer_id = layer_id, kind = target.kind }
end

rex.action({
	name = "open_link",
	title = "Open Link in a Popover…",
	description = "Open a rexlink://, file path, or URL in nvim, tkmp, or Ladybird floating over the window",
	category = "Links",
	args = { url = "string?", session = "string?" },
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
		return open_link(url, args.session or ctx.session_id)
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

-- Links and paths on screen, nearest the cursor first.
local function nearest_link(ctx)
	local block = ctx.block_id
	local text = rex.block.call(T, "format", { block_id = block, format = "text" })
	local vt = rex.block.call(T, "format", { block_id = block, format = "vt", extra_cursor = true })
	if not text then
		return nil
	end
	local content = (vt and vt.content) or ""
	local size = rex.block.call(T, "size", { block_id = block }) or {}
	local screen_row = tonumber(content:match(".*\27%[(%d+);%d+H")) or (size.rows or 0)
	local total = select(2, (vt and content or text.content):gsub("\n", "")) + 1
	local cursor = total - (size.rows or 0) + screen_row
	local cwd = cwd_of(block)

	-- OSC 8 targets by the row they're on, so they compete on distance too.
	local link_rows, row = {}, 1
	for chunk in (content .. "\n"):gmatch("(.-)\n") do
		for url in chunk:gmatch("\27%]8;[^;]*;([^\27\7]+)") do
			link_rows[#link_rows + 1] = { url = url, row = row }
		end
		row = row + 1
	end

	local lines = {}
	for l in (text.content .. "\n"):gmatch("(.-)\n") do
		lines[#lines + 1] = l
	end
	local best, best_score
	local function consider(candidate, i)
		local d = cursor - i
		local score = d >= 0 and d or (-d * 3)
		if not best_score or score <= best_score then
			best, best_score = candidate, score
		end
	end
	for _, l in ipairs(link_rows) do
		if l.url:match("^rexlink://") or l.url:match("^https?://") or l.url:match("^file://") then
			consider(l.url, l.row)
		end
	end
	for i = math.max(1, #lines - 2000), #lines do
		for url in lines[i]:gmatch("https?://[%w%-._~:/?#%[%]@!$&'*+,;=%%]+") do
			consider((url:gsub("[%.,;:%)%]'\"]+$", "")), i)
		end
		for word in lines[i]:gmatch("[%w%._%-%+~/@%%]*/[%w%._%-%+~/@%%:]+") do
			if not word:match("^//") then
				local w = word:gsub("[%.,;]+$", ""):gsub(":$", "")
				local p = w
				if p:sub(1, 2) == "~/" then
					p = HOME .. p:sub(2)
				elseif p:sub(1, 1) ~= "/" and cwd then
					p = cwd .. "/" .. p:gsub("^%./", "")
				end
				local file = split_location(p)
				if p:sub(1, 1) == "/" and exists(file) then
					consider(p, i)
				end
			end
		end
	end
	return best
end

rex.action({
	name = "open_nearest_link",
	title = "Open the Link Nearest the Cursor in a Popover",
	category = "Links",
	run = function(ctx)
		if not ctx.block_id then
			error("Focus a terminal first", 0)
		end
		local link = nearest_link(ctx)
		if not link then
			error("No link or path on screen", 0)
		end
		return open_link(link, ctx.session_id)
	end,
})

rex.bind("cmd+shift+o", "link_popover_toggle")
rex.bind("cmd+shift+l", "open_nearest_link")
