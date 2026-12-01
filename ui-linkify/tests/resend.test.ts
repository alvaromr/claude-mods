import { expect, test } from 'claude-code/testing'

import { isAfterPause, isBack, isInferred, marked, staggerOf } from '../hooks/resend'

test('a picture marked is the same picture in other bytes: an empty private chunk before the last 12 bytes', () => {
  const bytes = 'HEADERBYTES0123456789ab' + 'END-CHUNK-12'
  const png = btoa(bytes)

  expect(atob(marked(png))).toBe('HEADERBYTES0123456789ab' + '\x00\x00\x00\x00reSd\x75\x27\x15\x16' + 'END-CHUNK-12')
  expect(marked(png)).not.toBe(png)
})

test('the first key typed is no return, nor one after less than five seconds', () => {
  expect(isAfterPause(undefined, 10_000)).toBe(false)
  expect(isAfterPause(1000, 5999)).toBe(false)
  expect(isAfterPause(1000, 1000)).toBe(false)
})

test('a key typed five seconds or more after the last is the person back', () => {
  expect(isAfterPause(1000, 6000)).toBe(true)
  expect(isAfterPause(0, 60_000)).toBe(true)
  expect(isAfterPause(0, 5000)).toBe(true)
})

test('the person is back when the window gets the focus after losing it, not when it keeps, loses or first learns it', () => {
  expect(isBack('blurred', 'focused')).toBe(true)
  expect(isBack('focused', 'focused')).toBe(false)
  expect(isBack('focused', 'blurred')).toBe(false)
  expect(isBack('blurred', 'blurred')).toBe(false)
  expect(isBack(undefined, 'focused')).toBe(false)
  expect(isBack('unknown', 'focused')).toBe(false)
  expect(isBack('blurred', 'unknown')).toBe(false)
})

test('the return is inferred from the typing only where the terminal does not say its focus', () => {
  expect(isInferred('unknown')).toBe(true)
  expect(isInferred(undefined)).toBe(true)
  expect(isInferred('focused')).toBe(false)
  expect(isInferred('blurred')).toBe(false)
})

test('each picture waits 50 ms more than the one before to be sent again', () => {
  expect([0, 1, 2, 10].map(staggerOf)).toEqual([0, 50, 100, 500])
})
