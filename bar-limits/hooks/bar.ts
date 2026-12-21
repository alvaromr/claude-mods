/** A stretch of a bar drawn of boxes: of the share used or of what is left, sized by `grow`, or the cursor. */
export type Stretch = { kind: 'used' | 'left'; grow: number } | { kind: 'cursor' }

const clamped = (percent: number) => Math.min(Math.max(percent, 0), 100)

/**
 * The stretches of a bar, left to right, each as wide as its share of 100,
 * so the bar keeps its proportions at any width; the cursor, where the time
 * elapsed is, splits the stretch it falls in. Empty stretches are left out.
 */
export const stretchesOf = ({ used, elapsed }: { used: number; elapsed?: number }): Stretch[] => {
  const u = clamped(used)
  const sized = (kind: 'used' | 'left', grow: number): Stretch[] => (grow > 0 ? [{ kind, grow }] : [])

  if (elapsed === undefined) {
    return [...sized('used', u), ...sized('left', 100 - u)]
  }

  const e = clamped(elapsed)

  return e < u
    ? [...sized('used', e), { kind: 'cursor' }, ...sized('used', u - e), ...sized('left', 100 - u)]
    : [...sized('used', u), ...sized('left', e - u), { kind: 'cursor' }, ...sized('left', 100 - e)]
}
