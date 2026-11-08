import { unwatchFile, watchFile } from "node:fs"
import { Plugin } from "@opencode/plugin/tui"
import { createSignal, Show } from "solid-js"
import { NAMES_FILE, type Names, invalidName, messageText, nameOf, normalizeName, readNames, updateNames } from "./names"

export default Plugin.define({
  id: "send-message",
  setup(context) {
    const [names, setNames] = createSignal(readNames())
    const onChange = () => setNames(readNames())
    watchFile(NAMES_FILE, { interval: 1000 }, onChange)
    const save = (update: (names: Names) => void) => setNames(updateNames(update))

    const toast = (message: string, variant: "success" | "error" | "info" = "success") =>
      context.ui.toast.show({ message, variant })

    const currentSession = () => {
      const route = context.ui.router.current()
      return route.type === "session" ? route.sessionID : undefined
    }

    async function run(action: (sessionID: string) => unknown) {
      const sessionID = currentSession()
      if (!sessionID) return toast("Open a session first", "error")
      try {
        await action(sessionID)
      } catch (error) {
        toast(error instanceof Error ? error.message : String(error), "error")
      }
    }

    async function name(sessionID: string, input: string | undefined) {
      const entered = input?.trim() ? input : await context.ui.dialog.prompt({ title: "Name this session", placeholder: "reviewer" })
      const value = normalizeName(entered ?? "")
      if (!value) return
      const invalid = invalidName(value)
      if (invalid) return toast(invalid, "error")
      const owner = names()[value]
      if (owner && owner !== sessionID) {
        return toast(`@${value} already names another session. Run /unname ${value} first.`, "error")
      }

      const previous = nameOf(names(), sessionID)
      save((current) => {
        for (const [key, target] of Object.entries(current)) if (target === sessionID) delete current[key]
        current[value] = sessionID
      })
      toast(`This session is now @${value}${previous && previous !== value ? ` (was @${previous})` : ""}`)
    }

    function unname(sessionID: string, input: string | undefined) {
      const value = normalizeName(input ?? "") || nameOf(names(), sessionID)
      if (!value) return toast("This session has no name", "info")
      if (!names()[value]) return toast(`No session is named @${value}`, "error")
      save((current) => {
        delete current[value]
      })
      toast(`Removed @${value}`)
    }

    async function list(sessionID: string) {
      const entries = Object.entries(names())
      if (entries.length === 0) return toast("No sessions are named. Use /name <name> to name one.", "info")
      const options = await Promise.all(
        entries.map(async ([key, target]) => {
          const session = await context.client.session.get({ sessionID: target }).catch(() => undefined)
          const detail = target === sessionID ? "this session" : session ? (session.title ?? target) : "not found"
          return { title: `@${key}`, value: target, description: detail, disabled: !session }
        }),
      )
      const target = await context.ui.dialog.select({ title: "Named sessions", options })
      if (!target) return
      if (context.ui.tabs.enabled()) context.ui.tabs.focus(target)
      else context.ui.router.navigate({ type: "session", sessionID: target })
    }

    async function send(sessionID: string, key: string, target: string, input: string | undefined) {
      const message = input?.trim()
      if (!message) return toast(`Usage: /to-${key} <message>`, "info")
      if (target === sessionID) return toast(`@${key} is this session`, "error")
      const [sender, recipient] = await Promise.all([
        context.client.session.get({ sessionID }),
        context.client.session.get({ sessionID: target }).catch(() => undefined),
      ])
      if (!recipient) return toast(`@${key} (${target}) was not found. Run /unname ${key} to remove it.`, "error")

      await context.client.session.synthetic({
        sessionID: target,
        text: messageText(names(), sender, `user (via /to-${key})`, message),
        description: `Message from ${sender.id}`,
        metadata: { source: "send-message", senderSessionID: sender.id },
        delivery: "queue",
      })
      // Waits in this session's inbox and reaches its agent with the next turn.
      await context.client.session.synthetic({
        sessionID,
        text: `[The user sent this message to @${key} (session ${target}) with /to-${key}. It has already been delivered; do not resend it.]\n→ @${key}: ${message}`,
        metadata: { source: "send-message" },
        resume: false,
      })
      toast(`Sent to @${key}`)
    }

    const unregisterCommands = context.ui.slot({
      append: "app",
      render: () => {
        context.keymap.layer(() => ({
          mode: "global",
          commands: [
            {
              id: "send-message.name",
              title: "Name this session",
              group: "Session",
              palette: true,
              slash: { name: "name", arguments: true },
              run: (input?: string) => run((sessionID) => name(sessionID, input)),
            },
            {
              id: "send-message.unname",
              title: "Remove a session name",
              group: "Session",
              palette: true,
              slash: { name: "unname", arguments: true },
              run: (input?: string) => run((sessionID) => unname(sessionID, input)),
            },
            {
              id: "send-message.names",
              title: "List named sessions",
              group: "Session",
              palette: true,
              slash: { name: "names" },
              run: () => run(list),
            },
            ...Object.entries(names()).map(([key, target]) => ({
              id: `send-message.to.${key}`,
              title: `Send a message to @${key}`,
              group: "Session",
              slash: { name: `to-${key}`, arguments: true },
              run: (input?: string) => run((sessionID) => send(sessionID, key, target, input)),
            })),
          ],
        }))
        return null
      },
    })

    const unregisterLabel = context.ui.slot({
      prepend: "sidebar.content",
      render: (input) => (
        <Show when={nameOf(names(), input.sessionID)}>
          {(name) => <text fg={context.theme.text.muted}>@{name()}</text>}
        </Show>
      ),
    })

    return () => {
      unregisterCommands()
      unregisterLabel()
      unwatchFile(NAMES_FILE, onChange)
    }
  },
})
