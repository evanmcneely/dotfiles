import { Plugin } from "@opencode/plugin"

const TOOL = "send_message"

export default Plugin.define({
  id: "send-message",
  async setup(ctx) {
    // A session's parent never changes, so remember which sessions are subagents.
    const subagents = new Map<string, boolean>()
    async function isSubagent(sessionID: string) {
      let known = subagents.get(sessionID)
      if (known === undefined) {
        known = (await ctx.session.get({ sessionID })).parentID !== undefined
        subagents.set(sessionID, known)
      }
      return known
    }

    await ctx.tool.transform((editor) => {
      editor.add({
        name: TOOL,
        description:
          "Send a message to another OpenCode session by ID. The message is added to that session as a synthetic message, prefixed with this session's ID and details so the recipient knows who sent it and can reply with send_message.",
        input: {
          type: "object",
          properties: {
            sessionID: { type: "string", minLength: 1, description: "ID of the session to send the message to" },
            message: { type: "string", minLength: 1, description: "Message to send" },
            delivery: {
              type: "string",
              enum: ["queue", "steer"],
              description:
                "queue (default) waits for the recipient's current turn to finish; steer delivers into the turn in progress",
            },
          },
          required: ["sessionID", "message"],
          additionalProperties: false,
        },
        // A direct tool, so the context hook below can hide it from subagents.
        options: { codemode: false },
        async execute(input, context) {
          const args = input as { sessionID: string; message: string; delivery?: "queue" | "steer" }
          if (await isSubagent(context.sessionID)) {
            return { content: "Error: Subagents cannot send messages to other sessions." }
          }
          if (args.sessionID === context.sessionID) {
            return { content: "Error: Cannot send a message to the current session." }
          }

          const recipient = await ctx.session.get({ sessionID: args.sessionID }).catch(() => undefined)
          if (!recipient) return { content: `Error: No session found with ID "${args.sessionID}".` }
          const sender = await ctx.session.get({ sessionID: context.sessionID })

          const details = [
            `session: ${sender.id}`,
            sender.title && `title: ${sender.title}`,
            `agent: ${context.agent}`,
            sender.model && `model: ${sender.model.providerID}/${sender.model.id}`,
            `directory: ${sender.location.directory}`,
            `reply: ${TOOL} to "${sender.id}", only if a response is needed (no acknowledgments)`,
          ]
            .filter(Boolean)
            .join("\n")

          await ctx.session.synthetic({
            sessionID: recipient.id,
            text: `[MESSAGE FROM ANOTHER SESSION]\n${details}\n\n${args.message}`,
            description: `Message from session ${sender.id}`,
            metadata: { source: "send-message", senderSessionID: sender.id },
            delivery: args.delivery ?? "queue",
          })

          return { content: `Message sent to session ${recipient.id}${recipient.title ? ` ("${recipient.title}")` : ""}.` }
        },
      })
    })

    await ctx.session.hook("context", async (event) => {
      if (await isSubagent(event.sessionID)) delete event.tools[TOOL]
    })
  },
})
