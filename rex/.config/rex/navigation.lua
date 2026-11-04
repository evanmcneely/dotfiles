-- Integrates Neovim window and Rex pane navigation under CTRL-hjkl, like smart-splits does in Wezterm.
-- While nvim is in the foreground the key goes to nvim; smart-splits.nvim calls back into Rex at the edge.

local terminal = "com.superlogical.terminal"

local function is_nvim(block_id)
	local process = rex.block.call(terminal, "process", { block_id = block_id })
	local foreground = process and process.foreground
	return foreground ~= nil and (foreground.name == "nvim" or foreground.argv0 == "nvim")
end

for key, direction in pairs({ h = "left", j = "down", k = "up", l = "right" }) do
	rex.bind("ctrl+" .. key, function(ctx)
		if is_nvim(ctx.block_id) then
			return false
		end
		rex.session.focus_direction({ direction = direction })
		return true
	end)
end
