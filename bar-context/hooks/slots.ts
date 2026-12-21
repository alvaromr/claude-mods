import type { RenderElement, RenderNode } from 'claude-code'

type Tree = { type: string; props?: { key?: unknown }; children?: RenderNode[] }

/**
 * The footer's shared rows, and in the desktop app the band's above the
 * prompt. An element keyed `slot:<row>.<place>:<mod>`, of any
 * mod, is taken out of the tree drawn beneath, with any Box it leaves empty, and
 * laid with this mod's in its row: rows in their numbers' order after the rest,
 * each in its places' order, first come first served where two share one or
 * give none. Every mod drawing there does the same, so the footer comes out
 * alike whatever order the mods run in.
 */
const SLOT = /^slot:(\d+)(?:\.(\d+))?:/

const unslot = (node: RenderNode): { rest?: RenderNode; taken: RenderNode[] } => {
  if (typeof node === 'string') {
    return { rest: node, taken: [] }
  }

  const { props, children } = node as Tree

  if (typeof props?.key === 'string' && SLOT.test(props.key)) {
    return { taken: [node] }
  }

  if (children === undefined || children.length === 0) {
    return { rest: node, taken: [] }
  }

  const parts = children.map(unslot)
  const taken = parts.flatMap(part => part.taken)
  const kept = parts.flatMap(part => (part.rest === undefined ? [] : [part.rest]))

  if (taken.length === 0) {
    return { rest: node, taken }
  }

  return { rest: kept.length === 0 ? undefined : ({ ...(node as Tree), children: kept } as RenderNode), taken }
}

/** The props of a row of slots. */
type RowLook = { width: string; gap: number; mono?: boolean }

/** A row of the terminal's footer: two columns between its elements. */
export const FOOTER_ROW: RowLook = { width: '100%', gap: 2 }

/**
 * A row of the desktop app's band: in the monospaced font, as the terminal
 * draws it, and with no gap, as the app pads each button.
 */
export const BAND_ROW: RowLook = { width: '100%', gap: 0, mono: true }

/**
 * The row ahead of every slot row, where the status line drew it: unkeyed, it
 * is part of the rest each mod laying the slots keeps first, so it stays right
 * after what the engine draws whatever order the mods run in. Each slot row
 * takes the props of `look`.
 */
export const placed = (beneath: RenderNode, own: RenderNode, look: RowLook = FOOTER_ROW): RenderElement => {
  const { rest, taken } = unslot(beneath)
  const rows = new Map<number, { place: number; item: RenderNode }[]>()

  for (const item of taken) {
    const [, row, place] = SLOT.exec(String((item as Tree).props?.key)) ?? []
    const n = Number(row)
    rows.set(n, [...(rows.get(n) ?? []), { place: place === undefined ? Infinity : Number(place), item }])
  }

  // Sorting is stable: equal places keep their order of arrival.
  const laid = [...rows]
    .sort(([a], [b]) => a - b)
    .map(([, items]) => ({
      type: 'Box',
      props: look,
      children: items.sort((a, b) => a.place - b.place).map(({ item }) => item),
    }))

  return {
    type: 'Box',
    props: { flexDirection: 'column' },
    children: [...(rest === undefined ? [] : [rest]), own, ...laid],
  } as RenderElement
}
