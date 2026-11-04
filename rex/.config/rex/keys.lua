local terminal = "com.superlogical.terminal"

-- Use CTRL-b as the leader key because I came from tmux
local function leader(key, action, args)
	rex.bind("ctrl+b>" .. key, action, args)
end

local function send_string(data)
	return function(ctx)
		rex.block.call(terminal, "write", { block_id = ctx.block_id, data = data })
		return true
	end
end

-- Press the leader twice to send it to the terminal
leader("ctrl+b", "pane.send_key", { key = "ctrl+b" })

leader("a", "client.tab.goto", { index = 1 })
leader("o", "client.tab.goto", { index = 2 })
leader("e", "client.tab.goto", { index = 3 })
leader("u", "client.tab.goto", { index = 4 })
leader("i", "client.tab.goto", { index = 5 })
-- List all current sessions
leader("s", "session.switch")
-- Close the current pane
leader("x", "pane.close")
-- Close the current tab
leader("shift+x", "client.tab.close")
-- Create pane in "vertical" split (" on my layout)
leader("shift+'", "pane.split", { direction = "down" })
-- Create pane in "horizontal" split (Rex reads % as US shift+5 whatever key types it)
leader("shift+5", "pane.split", { direction = "right" })
leader("z", "pane.zoom")
-- Create new tab
leader("t", "client.tab.new")
-- Cycle tab right (next)
leader("n", "client.tab.next")
-- Cycle tab left (previous)
leader("p", "client.tab.previous")
-- Open command palette
leader("shift+;", "client.palette.toggle")

-- Resize panes with ALT-hjkl
for key, direction in pairs({ h = "left", j = "down", k = "up", l = "right" }) do
	rex.bind("alt+" .. key, "pane.resize", { direction = direction })
end

-- zsh binds Alt-b/Alt-f for word movement, but Rex sends xterm-style sequences for Option-arrows
-- Make Option-Left equivalent to Alt-b which many line editors interpret as backward-word
rex.bind("alt+left", send_string("\27b"))
-- Make Option-Right equivalent to Alt-f; forward-word
rex.bind("alt+right", send_string("\27f"))
-- Make Option-Down go to start
rex.bind("alt+down", send_string("\1"))
-- Make Option-Up go to end
rex.bind("alt+up", send_string("\5"))
