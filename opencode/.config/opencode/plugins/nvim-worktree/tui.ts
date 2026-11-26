import { execFile } from "node:child_process"
import { basename } from "node:path"
import { Plugin } from "@opencode/plugin/tui"

// Opens a Rex split beside opencode in the current session's directory. The
// split runs without --keep-open, so the pane closes when its program exits.
function rexSplit(directory: string, label: string, command: string[]) {
  const block = process.env.REX_BLOCK
  if (!block) throw new Error("opencode is not running in a Rex pane")
  const args = ["split", "-b", block, "--split=right", "-c", directory, "--label", label]
  // --interactive reads ~/.zshrc so PATH tweaks (LSPs, mise, ...) apply.
  if (command.length) args.push("--interactive", "--", ...command)
  return new Promise<void>((resolve, reject) => {
    execFile("rex", args, (error, _stdout, stderr) => (error ? reject(new Error(stderr.trim() || error.message)) : resolve()))
  })
}

export default Plugin.define({
  id: "nvim-worktree",
  setup(context) {
    async function sessionDirectory() {
      const route = context.ui.router.current()
      if (route.type !== "session") throw new Error("No session is open")
      // Refresh on each press so moving a session uses its latest directory.
      await context.data.session.sync(route.sessionID)
      const session = context.data.session.get(route.sessionID)
      if (!session) throw new Error("The current session could not be loaded")
      const directory = session.location.directory
      if (!directory) throw new Error("The session has no working directory")
      return directory
    }

    function opener(name: string, command: string[]) {
      return async () => {
        try {
          const directory = await sessionDirectory()
          await rexSplit(directory, `${name}: ${basename(directory)}`, command)
        } catch (error) {
          context.ui.toast.show({
            message: `Could not open ${name}: ${error instanceof Error ? error.message : String(error)}`,
            variant: "error",
          })
        }
      }
    }

    const inSession = () => context.ui.router.current().type === "session"

    // Register inside the UI tree, where Keymap.Provider is available.
    return context.ui.slot({
      append: "app",
      render: () => {
        context.keymap.layer(() => ({
          mode: "global",
          commands: [
            {
              id: "nvim-worktree.nvim",
              title: "Open Neovim in a Rex split",
              group: "Session",
              bind: "<leader>v",
              palette: true,
              enabled: inSession,
              run: opener("nvim", ["nvim"]),
            },
            {
              id: "nvim-worktree.shell",
              title: "Open a shell in a Rex split",
              group: "Session",
              bind: "<leader>o",
              palette: true,
              enabled: inSession,
              run: opener("shell", []),
            },
          ],
          bindings: ["nvim-worktree.nvim", "nvim-worktree.shell"],
        }))
        return null
      },
    })
  },
})
