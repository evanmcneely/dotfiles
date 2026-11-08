import { mkdirSync, readFileSync, renameSync, writeFileSync } from "node:fs"
import { homedir } from "node:os"
import { dirname, join } from "node:path"

// name -> sessionID. Shared by every OpenCode process and project.
export type Names = Record<string, string>

export const NAMES_FILE = join(
  process.env.XDG_DATA_HOME ?? join(homedir(), ".local/share"),
  "opencode/session-names.json",
)

const NAME_PATTERN = /^[a-z0-9][a-z0-9_-]{0,31}$/

export const normalizeName = (value: string) => value.trim().replace(/^@/, "").toLowerCase()

export function invalidName(name: string) {
  if (name.startsWith("ses_")) return "Names cannot start with ses_."
  if (!NAME_PATTERN.test(name)) return "Names use a-z, 0-9, _ and -, start with a letter or digit, and are at most 32 characters."
}

export const nameOf = (names: Names, sessionID: string) => Object.keys(names).find((name) => names[name] === sessionID)

interface Sender {
  id: string
  title?: string
  model?: { providerID: string; id: string }
  location: { directory: string }
}

export function messageText(names: Names, sender: Sender, from: string, message: string) {
  const name = nameOf(names, sender.id)
  const header = [
    "[MESSAGE FROM ANOTHER SESSION]",
    `from: ${from}`,
    `session: ${sender.id}${name ? ` (@${name})` : ""}`,
    sender.title && `title: ${sender.title}`,
    sender.model && `model: ${sender.model.providerID}/${sender.model.id}`,
    `directory: ${sender.location.directory}`,
    `reply: send_message to "${name ? `@${name}` : sender.id}", only if a response is needed (no acknowledgments)`,
  ]
    .filter(Boolean)
    .join("\n")
  return `${header}\n\n${message}`
}

export function readNames(): Names {
  try {
    const parsed = JSON.parse(readFileSync(NAMES_FILE, "utf8"))
    return parsed && typeof parsed === "object" && !Array.isArray(parsed) ? parsed : {}
  } catch {
    return {}
  }
}

// Re-read before writing so another process's names are not clobbered.
export function updateNames(update: (names: Names) => void) {
  const names = readNames()
  update(names)
  const sorted = Object.fromEntries(Object.entries(names).sort(([a], [b]) => a.localeCompare(b)))
  mkdirSync(dirname(NAMES_FILE), { recursive: true })
  const tmp = `${NAMES_FILE}.${process.pid}.tmp`
  writeFileSync(tmp, JSON.stringify(sorted, null, 2) + "\n")
  renameSync(tmp, NAMES_FILE)
  return sorted
}
