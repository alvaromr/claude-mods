import type { SessionRateLimit } from 'claude-code'

// The usage limits bar-limits shows, read the same way (docs/decisions/shared-code.md
// keeps each mod's helpers its own), for the pet app to draw: the app has no engine.

/**
 * One limit window as last read: the 5-hour session, the week, or a model's
 * week by its name; its share used, 0 to 100, and when it resets, ISO 8601.
 */
export type Limit = { kind: 'five_hour' | 'seven_day' | 'model'; name?: string; percentUsed: number; resetsAt?: string }

/** The session's and the week's windows, from what the engine measured. */
export const windowsOf = (rateLimits: readonly SessionRateLimit[]): Limit[] =>
  (['five_hour', 'seven_day'] as const).flatMap(kind => {
    const found = rateLimits.find(limit => limit.kind === kind)

    return found === undefined ? [] : [{ kind, percentUsed: found.percentUsed, resetsAt: found.resetsAt }]
  })

type Scoped = { kind?: unknown; percent?: unknown; resets_at?: unknown; scope?: { model?: { display_name?: unknown } } }

/** Each model's weekly limit in the usage endpoint's answer. */
export const modelsOf = (body: string): Limit[] =>
  ((JSON.parse(body) as { limits?: Scoped[] }).limits ?? []).flatMap(limit => {
    const name = limit.scope?.model?.display_name

    return limit.kind === 'weekly_scoped' && typeof name === 'string' && typeof limit.percent === 'number'
      ? [
          {
            kind: 'model' as const,
            name,
            percentUsed: limit.percent,
            resetsAt: typeof limit.resets_at === 'string' && limit.resets_at !== '' ? limit.resets_at : undefined,
          },
        ]
      : []
  })

/**
 * The files the pet app reads the limits from, in its own folder (app/launch.sh):
 * the windows, which every session measures, and the models, which the endpoint
 * tells; one file each, so neither write has to keep the other's.
 */
export const filesIn = (home: string) => {
  const folder = `${home}/Library/Application Support/claude-pet`

  return { windows: `${folder}/limits.json`, models: `${folder}/model-limits.json` }
}

const FETCH_EVERY_MS = 60_000

/**
 * The milliseconds to wait before the usage endpoint may be read again, from
 * when it was last read; none (0) once the wait is over, or when it never was.
 */
export const fetchWait = (now: number, fetchedAt: number) => Math.max(0, fetchedAt + FETCH_EVERY_MS - now)
