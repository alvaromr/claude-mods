import type { RenderElement, RenderNode } from 'claude-code'

/**
 * The desktop app's band above the prompt, laid as the terminal's footer.
 *
 * The app asks each plugin for a row of its own and draws a rule and a gap
 * between every two, so one row per mod fills the screen. Instead, each mod that
 * shares the band marks the row it lays, and lays its own part, by the slot
 * convention, in its row and in every row drawn beneath it that carries the
 * mark; those rows come out alike, and each such mod's list hook leaves out the
 * rows that only repeat what another one shows. Each mod does both by itself,
 * so the band reads the same with any of them loaded, alone or all, and a row of
 * a plugin that does not share it, an older release of a mod among them, is left
 * as it was drawn.
 */
const MARK = 'band:'

type Tree = { props?: { key?: unknown }; children?: RenderNode[] }

const keysOf = (node: RenderNode): string[] => {
  if (typeof node !== 'object') {
    return []
  }

  const { props, children } = node as Tree
  const own = typeof props?.key === 'string' ? [props.key] : []

  return [...own, ...(children ?? []).flatMap(keysOf)]
}

const isShared = (node: RenderNode): boolean => keysOf(node).some(key => key.startsWith(MARK))

/** Whether `mod` lays its part in the row asked of `plugin`, given what is drawn beneath it there. */
export const laysIn = (mod: string, plugin: string | undefined, beneath: RenderNode): boolean =>
  plugin === mod || isShared(beneath)

/** The row `mod` laid, marked as one of a mod that shares the band. */
export const marked = (mod: string, row: RenderElement): RenderElement =>
  ({ ...row, props: { ...(row as Tree).props, key: `${MARK}${mod}` } }) as RenderElement

/**
 * The rows with each marked one left out when every element it addresses is in
 * another marked row too, a wider one or, of rows alike, a later one; any other
 * row stays. The engine draws each row under the hooks of the plugins before
 * its own, so the last marked row is the one that holds every part.
 */
export const banded = <Row extends { tree: RenderNode }>(rows: readonly Row[]): Row[] => {
  const all = rows.map(row => ({
    row,
    keys: isShared(row.tree) ? new Set(keysOf(row.tree).filter(key => !key.startsWith(MARK))) : null,
  }))
  const covers = (wide: Set<string>, narrow: Set<string>) => [...narrow].every(key => wide.has(key))
  const isRepeated = (own: Set<string>, at: number) =>
    all.some(({ keys }, by) => keys !== null && by !== at && covers(keys, own) && (by > at || !covers(own, keys)))

  return all.filter(({ keys }, at) => keys === null || !isRepeated(keys, at)).map(({ row }) => row)
}
