import { expect, test } from 'claude-code/testing'

import { cacheTold, coldOf, isMiss, isResume, resumed, secondsLeft } from '../hooks/prompt-cache'

const MINUTE = 60_000
const HOUR = 60 * MINUTE
const NOW = 10 * HOUR

test('the cache is the one the engine tells: when it lapses and the tokens a next request writes again', () => {
  const told = { isWarm: true, expiresAt: NOW + HOUR, ttl: '1h', recacheTokens: 261_000 } as const

  expect(cacheTold(told, null)).toEqual({ expiresAt: NOW + HOUR, tokens: 261_000 })
  // The engine's word replaces a resumed conversation's own, and a cache that has lapsed stays one.
  expect(cacheTold({ ...told, isWarm: false, expiresAt: NOW - 1 }, { expiresAt: null, tokens: 5 })).toEqual({
    expiresAt: NOW - 1,
    tokens: 261_000,
  })
})

test('the tokens are not known while the engine tells none, as after a compaction', () => {
  expect(cacheTold({ isWarm: true, expiresAt: NOW, ttl: '5m' }, { expiresAt: NOW, tokens: 5 })).toEqual({
    expiresAt: NOW,
    tokens: null,
  })
})

test('a cache the engine says holds nothing is none', () => {
  expect(cacheTold({ isWarm: false, ttl: '1h' }, { expiresAt: NOW, tokens: 5 })).toBeNull()
})

test('while the engine tells nothing yet, the cache kept stays', () => {
  const kept = { expiresAt: null, tokens: 50_000 }

  expect(cacheTold(undefined, kept)).toBe(kept)
  expect(cacheTold(undefined, null)).toBeNull()
})

test('a resumed conversation Claude Code says has lapsed has a cold cache, with the tokens it held', () => {
  expect(resumed(NOW, { secondsAgo: 400, isExpired: true, tokens: 287_974 })).toEqual({
    expiresAt: NOW,
    tokens: 287_974,
  })
})

test('one not lapsed after more than five minutes has the hour less the time since, the one lifetime that outlasts it', () => {
  expect(resumed(NOW, { secondsAgo: 3000, isExpired: false, tokens: 287_974 })).toEqual({
    expiresAt: NOW + 10 * MINUTE,
    tokens: 287_974,
  })
  expect(resumed(NOW, { secondsAgo: 301, isExpired: false, tokens: null })).toEqual({
    expiresAt: NOW + 3299 * 1000,
    tokens: null,
  })
})

test('one not lapsed within five minutes lives on for a time not known until its next response', () => {
  expect(resumed(NOW, { secondsAgo: 300, isExpired: false, tokens: 50_000 })).toEqual({
    expiresAt: null,
    tokens: 50_000,
  })
  expect(resumed(NOW, { secondsAgo: 0, isExpired: false, tokens: null })).toEqual({ expiresAt: null, tokens: null })
})

test('nothing is known of a cache Claude Code tells no time of', () => {
  expect(resumed(NOW, { secondsAgo: undefined, isExpired: true, tokens: 287_974 })).toBeNull()
})

test('the cache has the time until it lapses, in whole seconds, and none that is known while that is not', () => {
  const cache = { expiresAt: 300_000, tokens: null }

  expect(secondsLeft(cache, 100_500)).toBe(199)
  expect(secondsLeft(cache, 5 * MINUTE)).toBe(0)
  expect(secondsLeft(cache, 5 * MINUTE + 100_000)).toBe(-100)
  expect(secondsLeft({ expiresAt: null, tokens: null }, 0)).toBeNull()
})

test('the cache is cold from the moment it lapses, with the tokens a next request writes again', () => {
  const cache = { expiresAt: 1000 + 5 * MINUTE, tokens: 261_000 }

  expect(coldOf(null, 10 * HOUR)).toBeNull()
  expect(coldOf(cache, 1000 + 5 * MINUTE - 1)).toBeNull()
  expect(coldOf(cache, 1000 + 5 * MINUTE)).toEqual({ tokens: 261_000 })
  expect(coldOf({ ...cache, tokens: null }, 10 * HOUR)).toEqual({ tokens: null })
})

test('a cache whose end is not known is never cold', () => {
  expect(coldOf({ expiresAt: null, tokens: 261_000 }, 10 * HOUR)).toBeNull()
})

test('a request that wrote again and read back less than half of the cache is a miss', () => {
  const before = { expiresAt: 0, tokens: 1000 }

  expect(isMiss(before, { cache_creation_input_tokens: 600, cache_read_input_tokens: 499 })).toBe(true)
  expect(isMiss(before, { cache_creation_input_tokens: 600, cache_read_input_tokens: 500 })).toBe(false)
  expect(isMiss(before, { cache_creation_input_tokens: 0, cache_read_input_tokens: 0 })).toBe(false)
})

test('there is no miss to speak of without a cache whose size is known', () => {
  const usage = { cache_creation_input_tokens: 600, cache_read_input_tokens: 0 }

  expect(isMiss(null, usage)).toBe(false)
  expect(isMiss({ expiresAt: 0, tokens: null }, usage)).toBe(false)
})

test('a session that resumes or forks takes up a conversation that went before', () => {
  expect(['resume', 'fork'].every(isResume)).toBe(true)
  expect(['startup', 'clear', 'compact', ''].some(isResume)).toBe(false)
})
