import { expect, test } from 'claude-code/testing'

import type { Limit } from '../types'
import { dueOf, noticeOf, toldAfter } from '../hooks/alarms'
import { DEFAULTS } from '../hooks/preferences'

const NOW = Date.parse('2026-10-22T10:00:00Z')
const session = (percentUsed: number, resetsAt = '2026-10-22T12:00:00Z'): Limit => ({
  kind: 'five_hour',
  percentUsed,
  resetsAt,
})
const week = (percentUsed: number, resetsAt = '2026-10-23T15:00:00Z'): Limit => ({
  kind: 'seven_day',
  percentUsed,
  resetsAt,
})
const on = { ...DEFAULTS, notifySession: true, notifyWeek: true }

test('a window is due once its share used reaches its threshold, each window with its own', () => {
  expect(dueOf([session(89.9), week(95)], on, {})).toEqual([week(95)])
  expect(dueOf([session(90), week(70)], on, {})).toEqual([session(90)])
  expect(dueOf([session(60), week(80)], { ...on, notifySessionFrom: 60, notifyWeekFrom: 81 }, {})).toEqual([
    session(60),
  ])
})

test('a window whose notification is off is never due', () => {
  expect(dueOf([session(99), week(99)], DEFAULTS, {})).toEqual([])
  expect(dueOf([session(99), week(99)], { ...on, notifySession: false }, {})).toEqual([week(99)])
  expect(dueOf([session(99), week(99)], { ...on, notifyWeek: false }, {})).toEqual([session(99)])
})

test('a window already told of is not due again until it resets, whatever its reset time drifts by', () => {
  const told = toldAfter({}, [session(95), week(95)])

  expect(told).toEqual({ five_hour: '2026-10-22T12:00:00Z', seven_day: '2026-10-23T15:00:00Z' })
  expect(dueOf([session(97, '2026-10-22T12:00:01.4Z'), week(99, '2026-10-23T14:59:59Z')], on, told)).toEqual([])
  // The next window: told again once it reaches the threshold.
  expect(dueOf([session(95, '2026-10-22T17:00:00Z')], on, told)).toEqual([session(95, '2026-10-22T17:00:00Z')])
  // What one window told keeps the other's.
  expect(toldAfter(told, [session(95, '2026-10-22T17:00:00Z')])).toEqual({
    five_hour: '2026-10-22T17:00:00Z',
    seven_day: '2026-10-23T15:00:00Z',
  })
})

test('a window with no reset time is told of once, until one with a reset time', () => {
  const unknown: Limit = { kind: 'five_hour', percentUsed: 95 }
  const told = toldAfter({}, [unknown])

  expect(told).toEqual({ five_hour: '' })
  expect(dueOf([unknown], on, told)).toEqual([])
  expect(dueOf([session(95)], on, told)).toEqual([session(95)])
})

test('what the store holds of another kind tells of no window', () => {
  expect(dueOf([session(95)], on, 'roto')).toEqual([session(95)])
  expect(dueOf([session(95)], on, { five_hour: 3 })).toEqual([session(95)])
  expect(toldAfter(null, [session(95)])).toEqual({ five_hour: '2026-10-22T12:00:00Z' })
  expect(toldAfter({ seven_day: 3 }, [session(95)])).toEqual({ five_hour: '2026-10-22T12:00:00Z' })
})

test('the notification names the window, the share used and the time to its reset', () => {
  expect(noticeOf(session(92.7), NOW)).toEqual({
    title: 'Límites · Sesión (5 h)',
    text: 'Llevas el 92% del límite; se reinicia en 2h0m.',
  })
  expect(noticeOf(week(90), NOW)).toEqual({
    title: 'Límites · Semana (7 d)',
    text: 'Llevas el 90% del límite; se reinicia en 1d5h.',
  })
  expect(noticeOf({ kind: 'seven_day', percentUsed: 90 }, NOW).text).toBe('Llevas el 90% del límite.')
})
