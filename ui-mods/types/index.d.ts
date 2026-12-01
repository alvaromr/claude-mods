/**
 * A mod, by its `plugin@marketplace` id: an installed one as `claude plugin list` reports it,
 * with the description and the author its plugin.json gives, or one built into Claude Code
 * (`<name>@builtin`). `scope`: where it is installed (`user`, `project`, `local`), as the CLI says it,
 * for a plugin may be installed in more than one; `isLocked`: no switch turns it off.
 */
export type Mod = {
  id: string
  isEnabled: boolean
  description: string
  author?: string
  scope?: string
  isLocked?: true
}

declare module 'claude-code' {
  interface PluginState {
    'ui-mods': {
      /** The installed mods, as `claude plugin list --json` and each plugin's hooks.json give them. */
      mods: Mod[]
      /**
       * The plugins the session runs, as the engine last said (its `plugins` value): `null` before the pane has
       * read it, `'unknown'` where the engine gives no list. The built-in mods are drawn from it.
       */
      plugins: NonNullable<PluginState['engine']['plugins']> | 'unknown' | null
      /** The keys (id and scope) of the mods whose description is unfolded under their name. */
      shown: string[]
      /** The keys of the mods switched since the last reload, which the session does not run as shown yet. */
      pending: string[]
      /**
       * The built-in mods the reload under way applies, by id, each with the state it was switched to: drawn so
       * until the reload is done and the engine says what it loaded.
       */
      applying: Record<string, boolean>
      error: string | null
    }
  }
}
