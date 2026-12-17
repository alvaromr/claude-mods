import { expect, test } from 'claude-code/testing'

import { openersIn, opens } from '../hooks/openers'

test('the folders that open the pet are read from its own folder', () => {
  expect(openersIn('/Users/me')).toBe('/Users/me/Library/Application Support/claude-pet/openers.json')
})

test('a session in one of the folders listed, or under it, opens the pet', () => {
  const listed = JSON.stringify(['/work/bots', '/elsewhere'])

  expect(opens(listed, '/work/bots')).toBe(true)
  expect(opens(listed, '/work/bots/nemo')).toBe(true)
  expect(opens(listed, '/work/bots-old')).toBe(false)
  expect(opens(listed, '/work')).toBe(false)
})

test('a file that lists no folders opens for none', () => {
  expect(opens('[]', '/work')).toBe(false)
  expect(opens('{}', '/work')).toBe(false)
  expect(opens('[1]', '/work')).toBe(false)
})
