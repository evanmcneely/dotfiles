-- Rex can't tell config which session the app shows, so "previous" only knows about switches made with these keys
local state_dir = os.getenv("HOME") .. "/.local/state/rex"
local previous_file = state_dir .. "/previous_session"

local function leader(key, action, args)
	rex.bind("ctrl+b>" .. key, action, args)
end

local function remember(session_id)
	rex.exec({ "mkdir", "-p", state_dir })
	local file = assert(io.open(previous_file, "w"))
	file:write(session_id)
	file:close()
end

local function previous()
	local file = io.open(previous_file, "r")
	if not file then
		return nil
	end
	local session_id = file:read("*a")
	file:close()
	return session_id
end

local function sessions()
	local result = rex.call("session.list")
	return result and result.sessions or {}
end

local function switch_to(ctx, session_id)
	if not session_id or session_id == ctx.session_id then
		return
	end
	remember(ctx.session_id)
	rex.client.queue("session.select", { session_id = session_id })
end

rex.action({
	name = "session_switch",
	title = "Change Session (Remember Previous)",
	category = "Sessions",
	run = function(ctx)
		remember(ctx.session_id)
		rex.client.queue("session.switch")
	end,
})

rex.action({
	name = "session_goto",
	title = "Go to Session Number",
	category = "Sessions",
	args = { index = "integer" },
	run = function(ctx, args)
		local session = sessions()[args.index]
		switch_to(ctx, session and session.session_id)
	end,
})

rex.action({
	name = "session_previous",
	title = "Go to Previous Session",
	category = "Sessions",
	run = function(ctx)
		local session_id = previous()
		for _, session in ipairs(sessions()) do
			if session.session_id == session_id then
				switch_to(ctx, session_id)
				return
			end
		end
	end,
})

-- List all current sessions
leader("s", "session_switch")
-- Switch to previous session
leader("shift+s", "session_previous")
-- Jump straight to a session by its position in the sidebar, with the number row shifted (digits on my layout)
for index = 1, 9 do
	leader(tostring(index), "session_goto", { index = index })
end
