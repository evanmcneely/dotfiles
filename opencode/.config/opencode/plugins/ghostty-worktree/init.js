// A session header button that opens Ghostty in the session's worktree.
const plugin = require("@opencode/plugin");
const ui = require("@opencode/ui");

module.exports = plugin.defineWindow((ctx) => {
  const Process = ctx.GetService("Process");
  const Server = ctx.GetService("Server");
  const Sessions = ctx.GetService("Sessions");
  const Toast = ctx.GetService("Toast");

  async function openGhostty(directory) {
    try {
      // Given a folder, Ghostty opens a shell there. (Given a file, it runs it.)
      const result = await Process.RunAsync({ program: "/usr/bin/open", args: ["-a", "Ghostty", directory], timeout: 10 });
      if (!result.ok) Toast.Error("Could not open Ghostty", result.stderr || result.error || `open exited with ${result.code}`);
    } catch (error) {
      Toast.Error("Could not open Ghostty", String(error?.message ?? error));
    }
  }

  ctx.AddSlot({
    id: "open",
    at: "session.header",
    order: -1, // Before the Aug Dev items, which start at 0.
    render: (view, props) => {
      const directory = props.directory;
      // A remote server's folders are not on this machine.
      if (!directory || !Server.IsLocal()) return null;
      const label = `Open Ghostty in ${directory}`;
      return view.Memo("open", `${directory}:${view.dark}`, () =>
        ui.row({
          key: "ghostty-worktree-open", px: 6, py: 3, radius: 6, align: "center", cursor: "pointer", hover: "surface-hover",
          role: "button", focusable: true, label, help: label, onPress: view.Handler(() => openGhostty(directory)),
        }, [ui.icon("ghostty-worktree:ghost", { size: 14, color: "text-base" })]),
      );
    },
  });

  ctx.AddCommand({
    id: "open",
    title: "Open Ghostty in this worktree",
    enabled: () => Server.IsLocal() && !!Sessions.Routed()?.directory,
    run: () => {
      const directory = Sessions.Routed()?.directory;
      if (directory) openGhostty(directory);
    },
  });
});
