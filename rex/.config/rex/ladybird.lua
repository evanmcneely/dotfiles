local binary = "/Applications/Ladybird.app/Contents/MacOS/Ladybird"
local home = "https://google.com/"
local chrome_dir = os.getenv("HOME") .. "/Library/Application Support/Google/Chrome"
local history_limit = 500

local function sql_string(value)
	return "'" .. value:gsub("'", "''") .. "'"
end

local function run_sqlite(database, sql)
	local ok, res = pcall(rex.exec, { "/usr/bin/sqlite3", "-readonly", "-ascii", database, sql }, { timeout = 2 })
	if ok and res and res.ok then
		return res.stdout
	end
end

-- The profile Chrome last used, so the picker follows whichever one is in use.
local function chrome_profile()
	local sql = "select json_extract(readfile(" .. sql_string(chrome_dir .. "/Local State") .. "), '$.profile.last_used');"
	local name = (run_sqlite(":memory:", sql) or ""):match("^[^\30]+")
	return chrome_dir .. "/" .. (name or "Default")
end

-- Bookmarks, then the most visited history, from Chrome's profile. History is
-- opened immutable so Chrome holding the database open doesn't block the read.
local function chrome_entries()
	local profile = chrome_profile()
	local history = "file:" .. (profile .. "/History"):gsub("[%% ?#]", function(char)
		return string.format("%%%02X", char:byte())
	end) .. "?immutable=1"
	local sql = table.concat({
		"select 'bookmark', json_extract(value, '$.name'), json_extract(value, '$.url')",
		"from json_tree(readfile(" .. sql_string(profile .. "/Bookmarks") .. "))",
		"where type = 'object' and json_extract(value, '$.type') = 'url'",
		"union all select * from (",
		"  select 'history', title, url from urls",
		"  where hidden = 0 and url like 'http%' and url not like 'https://www.google.com/search%'",
		"  order by visit_count desc, last_visit_time desc limit " .. history_limit,
		");",
	}, "\n")
	local entries, seen = {}, {}
	for row in (run_sqlite(history, sql) or ""):gmatch("[^\30]+") do
		local kind, title, url = row:match("^(.-)\31(.-)\31(.*)$")
		if url and url ~= "" and not seen[url] then
			seen[url] = true
			entries[#entries + 1] = { kind = kind, title = title ~= "" and title or url, url = url }
		end
	end
	return entries
end

local function to_url(text)
	text = text:match("^%s*(.-)%s*$")
	if text == "" then
		return home
	end
	if text:lower():match("^https?://") then
		return text
	end
	if not text:find("%s") then
		local host = text:match("^([^:/?#]+)")
		if host == "localhost" or (host and host:match("^%d+%.%d+%.%d+%.%d+$")) then
			return "http://" .. text
		elseif host and host:match("^[%w][%w.%-]*%.[%a][%w%-]*$") then
			return "https://" .. text
		end
	end
	local query = text:gsub("([^%w%-._~])", function(char)
		return string.format("%%%02X", char:byte())
	end)
	return "https://www.google.com/search?q=" .. query
end

local function destination(args)
	if args.url then
		return to_url(args.url)
	end
	-- Older Rex servers don't expose the native picker.
	if not rex.ui or not rex.ui.pick then
		return home
	end
	local items = {}
	for _, entry in ipairs(chrome_entries()) do
		items[#items + 1] = {
			id = entry.url,
			title = entry.title,
			subtitle = entry.url,
			icon = entry.kind == "bookmark" and "star" or nil,
		}
	end
	local choice, reason, detail = rex.ui.pick({
		title = "Open in Ladybird",
		placeholder = "Filter Chrome bookmarks and history, enter a URL, or search Google",
		items = items,
		allow_other = true,
	})
	if type(choice) == "table" then
		return to_url(choice.text)
	end
	if not choice and reason ~= "cancelled" and reason ~= "timeout" then
		error(detail or ("Ladybird picker: " .. tostring(reason)), 0)
	end
	return choice
end

local function browser_layout(url, label)
	return rex.layout.block({
		flavor = "com.superlogical.terminal.shell",
		label = label,
		options = {
			command = { binary, "--headless=terminal", "--device-pixel-ratio=1", url },
			shell = "none",
		},
	})
end

rex.action({
	name = "open_ladybird",
	title = "Open Ladybird…",
	category = "Ladybird",
	args = { url = "string?" },
	run = function(_, args)
		local url = destination(args)
		if not url then
			return
		end
		local window, err = rex.session.new_window({
			layout = browser_layout(url),
		})
		if not window then
			error(err, 0)
		end
	end,
})

rex.action({
	name = "open_ladybird_split",
	title = "Open Ladybird in Split…",
	category = "Ladybird",
	args = { url = "string?" },
	run = function(ctx, args)
		if not ctx.block_id then
			error("Focus a pane before opening Ladybird in a split", 0)
		end
		local url = destination(args)
		if not url then
			return
		end
		local split, err = rex.session.new_split({
			anchor_id = ctx.block_id,
			direction = "horizontal",
			side = "after",
			ratio = 0.5,
			focus = true,
			layout = browser_layout(url),
		})
		if not split then
			error(err, 0)
		end
	end,
})

-- Write the Ctrl+L byte directly so Rex's pane-navigation shortcut can't intercept it.
rex.bind("cmd+l", function(ctx)
	if not ctx.block_id then
		return false
	end
	local result, err = rex.block.call("com.superlogical.terminal", "write", {
		block_id = ctx.block_id,
		data = "\12",
	})
	if not result then
		error(err, 0)
	end
	return true
end)

return { layout = browser_layout, to_url = to_url }
