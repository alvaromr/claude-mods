import type { PluginState } from 'claude-code'

import type { Mod } from '../types'
import { TEXT } from './text'

/** A plugin as `claude plugin list --json` reports it. */
export type Installed = { id: string; enabled: boolean; installPath: string; scope?: string }

/** What a plugin is told apart by: installed in two scopes, it is two switches. */
export const keyOf = ({ id, scope }: Mod) => (scope === undefined ? id : `${id}:${scope}`)

/** The scopes `claude plugin enable|disable` takes; a session's own (`--plugin-dir`) has none to name. */
export const SCOPES = ['user', 'project', 'local']

/** The plugins as the engine says the session last loaded them; `undefined` where it says none. */
export type EnginePlugins = PluginState['engine']['plugins']

/**
 * The built-in mods with no switch, which the engine does not say: the
 * security one's order is the organization's, as the table "Mods built into
 * Claude Code" at https://code.claude.com/docs/en/plugins/mods/overview says.
 */
const LOCKED = ['cc-plugin-sec-default']

/**
 * The mods built into Claude Code, as the engine lists the plugins the session
 * loaded (`plugins`): `claude plugin list` leaves them out, and the CLI
 * switches them as `<name>@builtin`. The engine's value is what the session
 * runs, so each is drawn as it says, the other way round if its key is in
 * `pending`: switched since the last reload; and as it was switched to if a
 * reload is applying it (`applying`), till the engine says what the reload
 * loaded. `failed` is on, with an error. One this mod has no description for
 * shows its name and says so.
 */
export const builtinMods = (
  plugins: EnginePlugins,
  pending: readonly string[],
  applying: Readonly<Record<string, boolean>> = {},
): Mod[] =>
  (plugins ?? [])
    .filter(({ scope }) => scope === 'builtin')
    .sort((a, b) => a.name.localeCompare(b.name))
    .map(({ name, state }) => {
      const id = `${name}@builtin`
      const isLocked = LOCKED.includes(name)

      return {
        id,
        isEnabled: isLocked ? state !== 'disabled' : (applying[id] ?? (state !== 'disabled') !== pending.includes(id)),
        description: TEXT.builtins[name] ?? TEXT.noDescription,
        author: TEXT.builtinAuthor,
        ...(isLocked ? { isLocked: true as const } : {}),
      }
    })

/** Whether a plugin is a mod: its hooks.json names a hooks module; plain hook commands, skills or MCP servers alone are not. */
export const isMod = (hooks: Record<string, unknown> | undefined) => Array.isArray(hooks?.modules)

/** The mod an installed plugin is, from what its plugin.json (`manifest`) says of it. */
export const modOf = ({ id, enabled, scope }: Installed, manifest: Record<string, unknown> | undefined): Mod => {
  const { description, author } = manifest ?? {}
  // An author is a name, or an object that carries one.
  const by = typeof author === 'string' ? author : (author as { name?: unknown } | undefined)?.name

  return {
    id,
    isEnabled: enabled,
    description: typeof description === 'string' ? description : TEXT.noDescription,
    ...(typeof by === 'string' && by !== '' ? { author: by } : {}),
    ...(scope === undefined ? {} : { scope }),
  }
}

/**
 * The built-in mods a reload applies: those switched since the last one, each
 * with the state it is drawn switched to, by id. An installed mod's switch is
 * read back from the CLI, so it needs none.
 */
export const applyingOf = (listed: readonly Mod[], pending: readonly string[]): Record<string, boolean> =>
  Object.fromEntries(
    listed
      .filter(each => each.id.endsWith('@builtin') && pending.includes(keyOf(each)))
      .map(each => [each.id, each.isEnabled]),
  )

/** The mods the pane lists: the installed ones by id and scope, then the built-in ones, which are Claude Code's own. */
export const listedMods = (
  installed: readonly Mod[],
  plugins: EnginePlugins,
  pending: readonly string[],
  applying: Readonly<Record<string, boolean>> = {},
): Mod[] => {
  const sorted = [...installed].sort((a, b) => a.id.localeCompare(b.id) || (a.scope ?? '').localeCompare(b.scope ?? ''))

  return [...sorted, ...builtinMods(plugins, pending, applying)]
}
