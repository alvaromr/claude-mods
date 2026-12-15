import { expect, test } from 'claude-code/testing'

import { exitFailure, reasonOf } from '../hooks/reason'

test('an error says its message, anything else as it prints', () => {
  expect(reasonOf(new Error('no space left'))).toBe('no space left')
  expect(reasonOf('plain')).toBe('plain')
  expect(reasonOf(3)).toBe('3')
  expect(reasonOf(undefined)).toBe('undefined')
})

test('a program that failed says why: the error it printed, else its exit code; one that went well says nothing', () => {
  expect(exitFailure('pbcopy', 0, 'ignored')).toBeUndefined()
  expect(exitFailure('pbcopy', 1, '  boom \n')).toBe('boom')
  expect(exitFailure('pbcopy', 2, '')).toBe('pbcopy: exit 2')
  expect(exitFailure('open', 1, '  \n')).toBe('open: exit 1')
})
