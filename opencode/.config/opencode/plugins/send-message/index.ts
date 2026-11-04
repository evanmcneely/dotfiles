import { Plugin } from "@opencode/plugin"

export default Plugin.define({
  id: "send-message",
  async setup(ctx) {
    await ctx.tool.transform((editor) => {
      editor.add({
        name: "send_message",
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
        async execute(input, context) {
          const args = input as { sessionID: string; message: string; delivery?: "queue" | "steer" }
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
  },
})
