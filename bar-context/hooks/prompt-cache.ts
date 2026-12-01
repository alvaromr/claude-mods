import type { SessionPromptCache } from 'claude-code'

import type { Cold, PromptCache } from '../types'

const FIVE_MINUTES_S = 300
const HOUR_S = 3600

/** What a response said it read and wrote, as the API counts it. */
type Tokens = {
  cache_read_input_tokens?: number
  cache_creation_input_tokens?: number
}

/**
 * The cache as the engine tells it (`told`), none where it says nothing is
 * cached; the one `kept` while it tells nothing yet, as before a resumed
 * conversation's first response.
 */
export const cacheTold = (told: SessionPromptCache | undefined, kept: PromptCache | null): PromptCache | null =>
  told === undefined
    ? kept
    : told.expiresAt === undefined
      ? null
      : { expiresAt: told.expiresAt, tokens: told.recacheTokens ?? null }

/**
 * The cache a resumed or forked conversation takes up, from what Claude Code
 * says as it starts: lapsed where it says so; else, more than five minutes on,
 * the rest of an hour, the one lifetime that outlasts them; else alive for a
 * time not known until its next response. None where it tells no time.
 */
export const resumed = (
  now: number,
  said: { secondsAgo: number | undefined; isExpired: boolean; tokens: number | null },
): PromptCache | null => {
  const { secondsAgo, isExpired, tokens } = said

  if (secondsAgo === undefined) {
    return null
  }

  return isExpired
    ? { expiresAt: now, tokens }
    : secondsAgo > FIVE_MINUTES_S
      ? { expiresAt: now + (HOUR_S - secondsAgo) * 1000, tokens }
      : { expiresAt: null, tokens }
}

/** Whether a session that starts takes up a conversation that went before, resumed or forked. */
export const isResume = (source: string) => source === 'resume' || source === 'fork'

/** Whole seconds the cache has left, nothing or less once it has lapsed; none while that is not known. */
export const secondsLeft = (cache: PromptCache, now: number) =>
  cache.expiresAt === null ? null : Math.floor((cache.expiresAt - now) / 1000)

/** The cache as the warning above the prompt draws it, none while it lives or may. */
export const coldOf = (cache: PromptCache | null, now: number): Cold | null =>
  cache?.expiresAt != null && cache.expiresAt <= now ? { tokens: cache.tokens } : null

/**
 * A miss: the request wrote again most of what the cache held before it,
 * reading back less than half of it.
 */
export const isMiss = (
  before: PromptCache | null,
  { cache_read_input_tokens = 0, cache_creation_input_tokens = 0 }: Tokens,
) => before?.tokens != null && cache_creation_input_tokens > 0 && cache_read_input_tokens < before.tokens / 2
