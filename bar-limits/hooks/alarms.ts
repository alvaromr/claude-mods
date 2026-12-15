import type { Limit, Preferences } from '../types'
import { until } from './readout'
import { TEXT } from './text'

/**
 * The windows a notification watches, each with the settings that turn it on
 * and set its threshold, and its name.
 */
const WATCHED = [
  { kind: 'five_hour', isOn: 'notifySession', from: 'notifySessionFrom', name: TEXT.showSession },
  { kind: 'seven_day', isOn: 'notifyWeek', from: 'notifyWeekFrom', name: TEXT.showWeek },
] as const

// A window's reset time moves a little between readings; the next window's is
// at least five hours on.
const SAME_WINDOW_MS = 3_600_000

/** Each window's reset time when it was last told of, by its kind, from what the store holds. */
type Told = Partial<Record<Limit['kind'], string>>

const toldOf = (held: unknown): Told =>
  typeof held === 'object' && held !== null
    ? Object.fromEntries(Object.entries(held).filter(([, resetsAt]) => typeof resetsAt === 'string'))
    : {}

/** The key a window is told of under: its reset time, or none when the engine gives none. */
const keyOf = (limit: Limit) => limit.resetsAt ?? ''

const isSameWindow = (told: string, limit: Limit) =>
  told === keyOf(limit) || Math.abs(Date.parse(told) - Date.parse(keyOf(limit))) < SAME_WINDOW_MS

/**
 * The windows to notify of: those whose notification is on and whose share
 * used reached its threshold, not yet told of in this window, `told` being
 * what the store holds.
 */
export const dueOf = (found: Limit[], s: Preferences, told: unknown): Limit[] => {
  const before = toldOf(told)

  return WATCHED.flatMap(({ kind, isOn, from }) =>
    found.filter(limit => {
      const last = before[kind]

      return (
        limit.kind === kind &&
        s[isOn] &&
        limit.percentUsed >= s[from] &&
        (last === undefined || !isSameWindow(last, limit))
      )
    }),
  )
}

/** What the store is to hold once `due` is told of: their windows', the others' as they were. */
export const toldAfter = (told: unknown, due: Limit[]): Told => ({
  ...toldOf(told),
  ...Object.fromEntries(due.map(limit => [limit.kind, keyOf(limit)])),
})

/** The notification of a window: its name, the share used and the time until it resets. */
export const noticeOf = (limit: Limit, now: number) => {
  const name = WATCHED.find(watched => watched.kind === limit.kind)?.name ?? limit.name ?? ''
  const resetsAt = limit.resetsAt === undefined ? NaN : Date.parse(limit.resetsAt)

  return {
    title: `${TEXT.title} · ${name}`,
    text: TEXT.notice(
      Math.floor(limit.percentUsed),
      Number.isNaN(resetsAt) ? undefined : until(Math.floor((resetsAt - now) / 1000)),
    ),
  }
}
