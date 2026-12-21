import type { Limit, Preferences } from '../types'
import { TEXT } from './text'

const CELLS = 10
// The share of the window that must have elapsed before its pace is judged.
const PACE_MIN_ELAPSED = 2
const WINDOW_SECONDS: Record<Limit['kind'], number> = { five_hour: 18_000, seven_day: 604_800, model: 604_800 }

/**
 * A bar drawn of boxes, not glyphs: the share used, the share of the window
 * elapsed where the cursor is shown, whether the pace is fast, which makes the
 * cursor solid, and the color of what is left; what is used, and the cursor,
 * take their run's color.
 */
export type Bar = { used: number; elapsed?: number; isFast: boolean; emptyColor: string }

/** A stretch of the line of one color, or a bar of boxes, which has no text. */
export type Run = { text: string; color: string; isBold?: boolean; bar?: Bar }

/** How a surface draws the bar: as the terminal's glyphs, or of boxes. */
export type BarDrawing = 'glyphs' | 'boxes'

/** 1d6h, 3h53m, 53m: how long until `seconds` from now. */
export const until = (seconds: number) => {
  if (seconds <= 0) {
    return 'now'
  }

  const days = Math.floor(seconds / 86_400)
  const hours = Math.floor((seconds % 86_400) / 3600)
  const minutes = Math.floor((seconds % 3600) / 60)

  return days > 0 ? `${days}d${hours}h` : hours > 0 ? `${hours}h${minutes}m` : `${minutes}m`
}

/**
 * A window as runs of one color: its label, the bar with the elapsed time as a
 * cursor, the share used, its pace with its percent and the time to reset, each part as the
 * settings say. All of it takes the color of its pace's tier, the low one while the pace is not judged; past its
 * reset, before a response reports the new one, the window counts as unused. Drawn of `'boxes'`, the bar is one run
 * that the surface draws.
 */
export const runsOf = (limit: Limit, s: Preferences, now: number, drawing: BarDrawing = 'glyphs'): Run[] => {
  const window = WINDOW_SECONDS[limit.kind]
  const parsed = limit.resetsAt === undefined ? NaN : Date.parse(limit.resetsAt.replace(/\.\d+/, ''))
  const resetsAt = Number.isNaN(parsed) || parsed <= now ? undefined : Math.floor(parsed / 1000)
  const pct = Number.isNaN(parsed) || parsed > now ? Math.floor(limit.percentUsed) : 0
  const seconds = Math.floor(now / 1000)
  const label =
    limit.kind === 'five_hour' ? s.sessionLabel : limit.kind === 'seven_day' ? s.weekLabel : (limit.name ?? '')
  const elapsed = resetsAt === undefined ? undefined : Math.min(Math.max(seconds - (resetsAt - window), 0), window)
  const timePct = elapsed === undefined ? undefined : Math.floor((elapsed * 100) / window)
  // The share used against the share of the window elapsed: 100 is the fair pace. Always drawn where it can be
  // reckoned; judged, for the color and the arrows, only once enough of the window has elapsed. Judged whole, as
  // it is drawn, so its color matches the number shown.
  const pace = timePct === undefined || timePct === 0 ? undefined : Math.floor((pct * 100) / timePct)
  const ratio = timePct !== undefined && timePct >= PACE_MIN_ELAPSED && pct > 0 ? pace : undefined
  const isFast = ratio !== undefined && ratio > s.paceHighAbove
  const color = isFast ? s.highColor : ratio !== undefined && ratio >= s.paceMidFrom ? s.midColor : s.lowColor
  const tier = { color, isBold: isFast }
  const runs: Run[] = [{ ...tier, text: label }]

  if (s.showBar && drawing === 'boxes') {
    const elapsedShown = s.showCursor ? timePct : undefined

    runs.push({
      ...tier,
      text: '',
      bar: {
        used: pct,
        ...(elapsedShown === undefined ? {} : { elapsed: elapsedShown }),
        isFast,
        emptyColor: s.emptyColor,
      },
    })
  } else if (s.showBar) {
    const filled = Math.min(Math.floor(pct / 10), CELLS)
    const cursor = s.showCursor && timePct !== undefined ? Math.min(Math.floor(timePct / 10), CELLS - 1) : -1
    runs.push({ ...tier, text: ' ' })

    for (let i = 0; i < CELLS; i++) {
      runs.push(
        i === cursor
          ? { ...tier, text: isFast ? '◆' : '◇' }
          : i < filled
            ? { ...tier, text: '▰' }
            : { color: s.emptyColor, text: '▱' },
      )
    }
  }

  if (s.showPercent) {
    runs.push({ ...tier, text: ` ${pct}%` })
  }

  // The arrow, with the pace in percent beside it whenever that shows, and after it, for a fast pace, when the
  // limit runs out.
  const words =
    s.showPace && isFast && elapsed !== undefined ? TEXT.runsOut(until((elapsed * 100) / pct - elapsed)) : undefined
  const shownPace = s.showRatio ? pace : undefined

  if (words !== undefined || shownPace !== undefined) {
    const isUp = isFast || (shownPace !== undefined && shownPace >= 100)
    const percent = shownPace === undefined ? '' : TEXT.ratio(shownPace)

    runs.push({ ...tier, text: ` ${isUp ? '↑' : '↓'}${percent}` })

    if (words !== undefined) {
      runs.push({ color: s.mutedColor, text: words })
    }
  }

  if (s.showReset && resetsAt !== undefined) {
    runs.push({ color: s.mutedColor, text: ` (${until(resetsAt - seconds)})` })
  }

  // Neighbours of one look drawn as one Text, so the tree stays small.
  return runs.reduce<Run[]>((joined, run) => {
    const last = joined.at(-1)

    if (
      last !== undefined &&
      last.bar === undefined &&
      run.bar === undefined &&
      last.color === run.color &&
      last.isBold === run.isBold
    ) {
      return [...joined.slice(0, -1), { ...last, text: last.text + run.text }]
    }

    return [...joined, run]
  }, [])
}

/** The windows the settings show, the session's and the week's first. */
export const shownOf = (engine: Limit[], perModel: Limit[], s: Preferences) => [
  ...engine.filter(limit => (limit.kind === 'five_hour' ? s.showSession : s.showWeek)),
  ...(s.showModels ? perModel : []),
]

/** The window the line shows while it cycles: the `at`-th, counted up without end, round the windows shown. */
export const cycled = (shown: Limit[], s: Preferences, at: number) =>
  s.cycle && shown.length > 0 ? shown[at % shown.length] : undefined
