import { createEffect, createMemo, createSignal, For, on, onCleanup, Show } from "solid-js"
import { Plugin, usePlugin } from "@opencode/plugin/tui"

// Lists the automations of the current session's project in the sidebar,
// styled like the built-in MCP section. There are no automation events, so
// the list is polled while the sidebar is showing.

const POLL_MS = 15_000

function until(at: number, now: number) {
  const minutes = Math.round((at - now) / 60_000)
  if (minutes < 1) return "<1m"
  if (minutes < 60) return `${minutes}m`
  const hours = Math.round(minutes / 60)
  if (hours < 48) return `${hours}h`
  return `${Math.round(hours / 24)}d`
}

function Automations(props: { sessionID: string }) {
  const context = usePlugin()
  const theme = context.theme
  type Automation = Awaited<ReturnType<typeof context.client.experimental.automation.list>>[number]

  const [view, setView] = context.storage.store("view", { initial: { open: true } })
  const [all, setAll] = createSignal<Automation[]>([])
  const [now, setNow] = createSignal(Date.now())
  const directory = () => context.data.session.get(props.sessionID)?.location.directory

  async function refresh() {
    const dir = directory()
    if (!dir) return
    try {
      setAll(await context.client.experimental.automation.list({ directory: dir }))
    } catch {
      // Automations may be disabled for this directory; show nothing.
      setAll([])
    }
    setNow(Date.now())
  }

  createEffect(on(directory, refresh))
  const timer = setInterval(refresh, POLL_MS)
  onCleanup(() => clearInterval(timer))

  const items = createMemo(() =>
    all()
      .filter((a) => a.status !== "done")
      .toSorted((a, b) => (a.nextDueAt ?? Infinity) - (b.nextDueAt ?? Infinity)),
  )
  const active = () => items().filter((a) => a.status === "active").length
  const collapsible = () => items().length > 2

  const dot = (a: Automation) => {
    if (a.lastOutcome === "failed") return theme.text.feedback.error.base
    if (a.status === "paused") return theme.text.feedback.warning.base
    return theme.text.feedback.success.base
  }
  const detail = (a: Automation) => {
    if (a.status === "paused") return "Paused"
    if (a.nextDueAt) return until(a.nextDueAt, now())
    if (a.trigger.type === "event") return "On event"
    return a.status
  }

  return (
    <Show when={items().length > 0}>
      <box>
        <box
          flexDirection="row"
          gap={1}
          onMouseDown={() => {
            if (!collapsible()) return
            setView((draft) => {
              draft.open = !draft.open
            }).catch((error) => console.error("Failed to persist automations sidebar state", error))
          }}
        >
          <Show when={collapsible()}>
            <text fg={theme.text.base}>{view.open ? "▼" : "▶"}</text>
          </Show>
          <text fg={theme.text.base}>
            <b>Automations</b>
            <Show when={!view.open}>
              <span style={{ fg: theme.text.muted }}> ({active()} active)</span>
            </Show>
          </text>
        </box>
        <Show when={!collapsible() || view.open}>
          <For each={items()}>
            {(a) => (
              <box
                flexDirection="row"
                gap={1}
                minWidth={0}
                onMouseUp={() => {
                  if (a.sessionID) context.ui.router.navigate({ type: "session", sessionID: a.sessionID })
                }}
              >
                <text flexShrink={0} style={{ fg: dot(a) }}>
                  •
                </text>
                <text fg={theme.text.base} wrapMode="none" truncate flexGrow={1} flexShrink={1} minWidth={0}>
                  {a.name}
                </text>
                <text
                  fg={a.lastOutcome === "failed" ? theme.text.feedback.error.base : theme.text.muted}
                  wrapMode="none"
                  flexShrink={0}
                >
                  {detail(a)}
                </text>
              </box>
            )}
          </For>
        </Show>
      </box>
    </Show>
  )
}

export default Plugin.define({
  id: "automations",
  setup(context) {
    return context.ui.slot({
      prepend: "sidebar.content",
      render: (input) => <Automations sessionID={input.sessionID} />,
    })
  },
})
