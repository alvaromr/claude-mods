import { expect, test } from 'claude-code/testing'

import type { Mod } from '../types'
import { applyingOf, builtinMods, isMod, keyOf, listedMods, modOf, SCOPES } from '../hooks/mods'
import { TEXT } from '../hooks/text'

const PLUGIN = { id: 'pet@market', enabled: true, installPath: '/cache/pet' }
const mod = (id: string, scope?: string): Mod => ({
  id,
  isEnabled: true,
  description: 'x',
  ...(scope === undefined ? {} : { scope }),
})

test('a mod is told apart by its id, and by its scope where it has one', () => {
  expect(keyOf(mod('pet@market'))).toBe('pet@market')
  expect(keyOf(mod('pet@market', 'project'))).toBe('pet@market:project')
})

test('the scopes the CLI takes are the user’s, the project’s and the local one', () => {
  expect(SCOPES).toEqual(['user', 'project', 'local'])
})

test('a plugin is a mod when its hooks.json names a hooks module', () => {
  expect(isMod({ modules: ['hooks/register.tsx'] })).toBe(true)
  expect(isMod({ modules: [] })).toBe(true)
})

test('a plugin with plain hook commands, no hooks.json or an unreadable one is no mod', () => {
  expect(isMod({ hooks: {} })).toBe(false)
  expect(isMod({ modules: 'hooks/register.tsx' })).toBe(false)
  expect(isMod(undefined)).toBe(false)
})

test('an installed mod carries its id, its switch and what its plugin.json says of it', () => {
  expect(modOf({ ...PLUGIN, scope: 'user' }, { description: 'A pet.', author: 'Ana' })).toEqual({
    id: 'pet@market',
    isEnabled: true,
    description: 'A pet.',
    author: 'Ana',
    scope: 'user',
  })
  expect(modOf({ ...PLUGIN, enabled: false }, { description: 'A pet.' }).isEnabled).toBe(false)
})

test('a mod with no scope, as a session’s own, carries none', () => {
  expect('scope' in modOf(PLUGIN, { description: 'A pet.' })).toBe(false)
})

test('a mod with no description, or one of another kind, says so', () => {
  expect(modOf(PLUGIN, {}).description).toBe(TEXT.noDescription)
  expect(modOf(PLUGIN, undefined).description).toBe(TEXT.noDescription)
  expect(modOf(PLUGIN, { description: 3 }).description).toBe(TEXT.noDescription)
})

test('an author written as a name, or as an object that carries one, is the author', () => {
  expect(modOf(PLUGIN, { author: 'Ana' }).author).toBe('Ana')
  expect(modOf(PLUGIN, { author: { name: 'Ana', email: 'a@b.c' } }).author).toBe('Ana')
})

test('a mod with no author, an empty one or one of another kind has none', () => {
  expect('author' in modOf(PLUGIN, {})).toBe(false)
  expect('author' in modOf(PLUGIN, { author: '' })).toBe(false)
  expect('author' in modOf(PLUGIN, { author: { name: '' } })).toBe(false)
  expect('author' in modOf(PLUGIN, { author: { name: 4 } })).toBe(false)
  expect('author' in modOf(PLUGIN, { author: 7 })).toBe(false)
  expect('author' in modOf(PLUGIN, { author: null })).toBe(false)
})

const engine = (name: string, state: 'enabled' | 'disabled' | 'failed' = 'enabled', scope = 'builtin') => ({
  name,
  scope,
  state,
})

test('the built-in mods are the engine’s plugins of the builtin scope, by name, each by Claude Code', () => {
  const all = builtinMods(
    [
      engine('cc-plugin-telemetry'),
      engine('pet', 'enabled', 'user'),
      engine('cc-plugin-agents-md'),
      engine('cc-plugin-easel'),
      engine('skills', 'disabled', 'project'),
    ],
    [],
  )

  expect(all.map(each => each.id)).toEqual([
    'cc-plugin-agents-md@builtin',
    'cc-plugin-easel@builtin',
    'cc-plugin-telemetry@builtin',
  ])
  expect(all[0]).toEqual({
    id: 'cc-plugin-agents-md@builtin',
    isEnabled: true,
    description: TEXT.builtins['cc-plugin-agents-md'],
    author: TEXT.builtinAuthor,
  })
})

test('a built-in mod the engine lists but this mod has no description for says so', () => {
  expect(builtinMods([engine('cc-plugin-easel')], [])).toEqual([
    {
      id: 'cc-plugin-easel@builtin',
      isEnabled: true,
      description: TEXT.noDescription,
      author: TEXT.builtinAuthor,
    },
  ])
})

test('no built-in mod is listed while the engine gives no plugins, or none of the builtin scope', () => {
  expect(builtinMods(undefined, [])).toEqual([])
  expect(builtinMods([], [])).toEqual([])
  expect(builtinMods([engine('pet', 'enabled', 'user')], [])).toEqual([])
})

test('a built-in mod is on when the engine says enabled or failed, and off when it says disabled', () => {
  const isOn = (state: 'enabled' | 'disabled' | 'failed') =>
    builtinMods([engine('cc-plugin-diff', state)], [])[0]?.isEnabled

  expect(isOn('enabled')).toBe(true)
  expect(isOn('failed')).toBe(true)
  expect(isOn('disabled')).toBe(false)
})

test('a built-in mod switched since the last reload is drawn the other way round, and back when switched twice', () => {
  const plugins = [engine('cc-plugin-diff'), engine('cc-plugin-you-should-know', 'disabled')]
  const isOn = (pending: string[]) => builtinMods(plugins, pending).map(each => each.isEnabled)

  expect(isOn([])).toEqual([true, false])
  expect(isOn(['cc-plugin-diff@builtin'])).toEqual([false, false])
  expect(isOn(['cc-plugin-you-should-know@builtin'])).toEqual([true, true])
  expect(isOn(['cc-plugin-diff@builtin', 'cc-plugin-you-should-know@builtin'])).toEqual([false, true])
})

test('a built-in mod a reload is applying is drawn as it was switched to, whatever the engine and the pending say', () => {
  const plugins = [engine('cc-plugin-diff'), engine('cc-plugin-telemetry')]
  const isOn = (pending: string[]) =>
    builtinMods(plugins, pending, { 'cc-plugin-diff@builtin': false }).map(each => each.isEnabled)

  expect(isOn([])).toEqual([false, true])
  expect(isOn(['cc-plugin-diff@builtin'])).toEqual([false, true])
})

test('a reload applies the built-in mods pending, each as it is drawn switched to, and no installed one', () => {
  const listed = [
    mod('pet@market', 'user'),
    { ...mod('cc-plugin-diff@builtin'), isEnabled: false },
    mod('cc-plugin-telemetry@builtin'),
  ]

  expect(applyingOf(listed, ['pet@market:user', 'cc-plugin-diff@builtin'])).toEqual({ 'cc-plugin-diff@builtin': false })
  expect(applyingOf(listed, [])).toEqual({})
})

test('the security mod is locked, which the engine does not say, and no other is', () => {
  const locked = builtinMods([engine('cc-plugin-diff'), engine('cc-plugin-sec-default')], []).filter(
    each => each.isLocked === true,
  )

  expect(locked.map(each => each.id)).toEqual(['cc-plugin-sec-default@builtin'])
})

test('a locked built-in mod is drawn as the engine says, whatever is pending for it', () => {
  const [sec] = builtinMods([engine('cc-plugin-sec-default', 'disabled')], ['cc-plugin-sec-default@builtin'])

  expect(sec?.isEnabled).toBe(false)
})

test('the installed mods are listed by id, then by scope, before the built-in ones', () => {
  const listed = listedMods(
    [mod('pet@market', 'user'), mod('a@market'), mod('pet@market', 'local'), mod('pet@market', 'project')],
    [engine('cc-plugin-diff'), engine('cc-plugin-agents-md')],
    [],
  )

  expect(listed.map(keyOf)).toEqual([
    'a@market',
    'pet@market:local',
    'pet@market:project',
    'pet@market:user',
    'cc-plugin-agents-md@builtin',
    'cc-plugin-diff@builtin',
  ])
})

test('a list of installed mods is not reordered in place', () => {
  const installed = [mod('b@market'), mod('a@market')]

  listedMods(installed, [], [])

  expect(installed.map(each => each.id)).toEqual(['b@market', 'a@market'])
})

test('the built-in mods in the list follow the engine and what is pending', () => {
  expect(
    listedMods([], [engine('cc-plugin-diff')], ['cc-plugin-diff@builtin']).find(
      each => each.id === 'cc-plugin-diff@builtin',
    ),
  ).toMatchObject({ isEnabled: false })
})
