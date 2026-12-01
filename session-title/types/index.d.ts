/** A session's title as this mod writes one, `Comparar facturas de luz`. */
export type Title = string

declare module 'claude-code' {
  interface PluginState {
    // All four belong to the conversation, kept with it (`lasts: 'transcript'`): a resume or a fork brings them
    // back, a rewind puts back what they were, and a /clear starts without them.
    // prompts: the person's own prompts a title is made from, the first two and the last five.
    // counted: how many of their prompts the conversation has had, so far.
    // given: the title this mod last gave the session; null while it gave none.
    // isTitled: this conversation has its title; a /clear starts another one.
    'session-title': { prompts: readonly string[]; counted: number; given: Title | null; isTitled: boolean }
  }
}
