import { unwatchFile, watchFile } from "node:fs"
import { Plugin } from "@opencode/plugin"
import { NAMES_FILE, type Names, messageText, nameOf, normalizeName, readNames } from "./names"

type Delivery = "queue" | "steer"

// "@reviewer" but not "me@reviewer.com" or "@reviewer/file.ts".
const MENTION = /(?<![\w.])@([a-z0-9][a-z0-9_-]*)(?![\w/-]|\.\w)/gi

// Naming commands live in the TUI part so their feedback is a toast, not a message that wakes the agent.
export default Plugin.define({
  id: "send-message",
  async setup(ctx) {
    let names: Names = readNames()

    // Other processes and projects share the file, so follow its changes.
    const onChange = () => {
      names = readNames()
      void ctx.tool.reload().catch(console.error)
    }
    watchFile(NAMES_FILE, { interval: 1000 }, onChange)

    await ctx.tool.transform((editor) => {
      const known = Object.keys(names).map((name) => `@${name}`)
      editor.add({
        name: "send_message",
        description:
          "Send a message to another OpenCode session by @name or session ID. The message is added to that session as a synthetic message, prefixed with this session's ID and details so the recipient knows who sent it and can reply with send_message. " +
          (known.length > 0 ? `Named sessions: ${known.join(", ")}.` : "No sessions are named yet."),
        input: {
          type: "object",
          properties: {
            to: {
              type: "string",
              minLength: 1,
              description: "Recipient: a session name such as @reviewer, or a session ID (ses_...)",
            },
            message: { type: "string", minLength: 1, description: "Message to send" },
            delivery: {
              type: "string",
              enum: ["queue", "steer"],
              description:
                "queue (default) waits for the recipient's current turn to finish; steer delivers into the turn in progress",
            },
          },
          required: ["to", "message"],
          additionalProperties: false,
        },
        async execute(input, context) {
          const args = input as { to: string; message: string; delivery?: Delivery }
          const to = args.to.trim()
          const sessionID = to.startsWith("ses_") ? to : names[normalizeName(to)]
          const recipient = sessionID ? await ctx.session.get({ sessionID }).catch(() => undefined) : undefined
          if (!recipient) return { content: `Error: No session found for "${args.to}".` }
          if (recipient.id === context.sessionID) {
            return { content: "Error: Cannot send a message to the current session." }
          }

          const sender = await ctx.session.get({ sessionID: context.sessionID })
          await ctx.session.synthetic({
            sessionID: recipient.id,
            text: messageText(names, sender, `agent ${context.agent}`, args.message),
            description: `Message from session ${sender.id}`,
            metadata: { source: "send-message", senderSessionID: sender.id },
            delivery: args.delivery ?? "queue",
          })

          const name = nameOf(names, recipient.id)
          const label = [name && `@${name}`, recipient.title && `"${recipient.title}"`].filter(Boolean).join(" ")
          return { content: `Message sent to session ${recipient.id}${label ? ` (${label})` : ""}.` }
        },
      })
    })

    // Resolve @name mentions in user prompts so the agent knows which session is meant.
    await ctx.session.hook("prompt", (event) => {
      const mentioned = [...new Set([...event.prompt.text.matchAll(MENTION)].map((match) => match[1].toLowerCase()))]
        .filter((name) => names[name] && names[name] !== event.sessionID)
      if (mentioned.length === 0) return
      const resolved = mentioned.map((name) => `@${name} = session ${names[name]}`).join(", ")
      event.prompt.text += `\n\n[${resolved}. Reach them with send_message.]`
    })

    return () => unwatchFile(NAMES_FILE, onChange)
  },
})
