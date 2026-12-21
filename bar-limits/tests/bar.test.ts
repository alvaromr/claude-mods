import { expect, test } from 'claude-code/testing'

import { stretchesOf } from '../hooks/bar'

test('a bar with no cursor is the share used and the rest', () => {
  expect(stretchesOf({ used: 23 })).toEqual([
    { kind: 'used', grow: 23 },
    { kind: 'left', grow: 77 },
  ])
})

test('the cursor stands where the time elapsed is, in the share used or past it', () => {
  expect(stretchesOf({ used: 32, elapsed: 25 })).toEqual([
    { kind: 'used', grow: 25 },
    { kind: 'cursor' },
    { kind: 'used', grow: 7 },
    { kind: 'left', grow: 68 },
  ])
  expect(stretchesOf({ used: 10, elapsed: 43 })).toEqual([
    { kind: 'used', grow: 10 },
    { kind: 'left', grow: 33 },
    { kind: 'cursor' },
    { kind: 'left', grow: 57 },
  ])
})

test('an empty stretch is left out, and a share past either end draws as that end', () => {
  expect(stretchesOf({ used: 0, elapsed: 0 })).toEqual([{ kind: 'cursor' }, { kind: 'left', grow: 100 }])
  expect(stretchesOf({ used: 130, elapsed: 100 })).toEqual([{ kind: 'used', grow: 100 }, { kind: 'cursor' }])
  expect(stretchesOf({ used: -5 })).toEqual([{ kind: 'left', grow: 100 }])
})
