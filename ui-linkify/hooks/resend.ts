import type { EngineState } from 'claude-code'

// An empty private PNG chunk, `reSd`, that decoders skip.
const RESEND_CHUNK = '\x00\x00\x00\x00reSd\x75\x27\x15\x16'

// A terminal that rebuilds its screen, as Orca on a tab or app switch
// (stablyai/orca#30383), drops every picture and tells nobody. The window
// getting the focus back, as the engine's `focus` says, is the sign the person
// is back: every picture drawn is sent again then, one every STAGGER_MS, so no
// burst holds up the terminal. Where the engine's `focus` is `unknown`, the sign
// is the first key typed after a pause.
const PAUSE_MS = 5000
const STAGGER_MS = 50

/** The same picture in other bytes, the chunk before IEND, the last 12: the engine sends nothing for a source equal to the one it drew last. */
export const marked = (png: string) => {
  const bytes = atob(png)

  return btoa(bytes.slice(0, -12) + RESEND_CHUNK + bytes.slice(-12))
}

/** Whether a key typed at `now` comes after a pause since the one typed at `typedAt`, none yet being no pause. */
export const isAfterPause = (typedAt: number | undefined, now: number) =>
  typedAt !== undefined && now - typedAt >= PAUSE_MS

/** Whether the person is back: the window has the focus `now` that it had lost. */
export const isBack = (previous: EngineState['focus'] | undefined, now: EngineState['focus']) =>
  previous === 'blurred' && now === 'focused'

/** Whether the terminal does not say its focus (or the engine serves none), so only the typing tells that the person is back. */
export const isInferred = (focus: EngineState['focus'] | undefined) => focus === undefined || focus === 'unknown'

/** How long the `n`th picture waits to be sent again. */
export const staggerOf = (n: number) => n * STAGGER_MS
