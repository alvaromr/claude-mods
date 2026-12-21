import { expect, test } from 'claude-code/testing'
import type { RenderElement, RenderNode } from 'claude-code'

import { banded, laysIn, marked } from '../hooks/band'

type Node = { type: string; props: Record<string, unknown>; children?: (Node | string)[] }

const box = (key: string | undefined, children: (Node | string)[] = []): Node => ({
  type: 'Box',
  props: key === undefined ? {} : { key },
  children,
})
const draw = (node: Node) => node as unknown as RenderElement
const row = (plugin: string, tree: Node) => ({ plugin, tree: tree as unknown as RenderNode })

test('a mod lays its part in its own row, and in another only when that row carries the mark', () => {
  expect(laysIn('mine', 'mine', draw(box(undefined)))).toBe(true)
  expect(laysIn('mine', 'other', draw(box(undefined, [box('slot:1.1:other')])))).toBe(false)
  expect(laysIn('mine', 'other', draw(box(undefined, ['text', box('band:other')])))).toBe(true)
  expect(laysIn('mine', undefined, 'text')).toBe(false)
})

test('the mark is the key of the row laid, and the rest of the row is kept', () => {
  const laid = draw(box(undefined, [box('slot:1.1:mine')]))

  expect(marked('mine', laid)).toEqual({ type: 'Box', props: { key: 'band:mine' }, children: [box('slot:1.1:mine')] })
})

test('of marked rows alike only the last stays, and one a wider row holds is left out wherever it is', () => {
  const narrow = row('a', box('band:a', [box('slot:1.1:a')]))
  const wide = row('b', box('band:b', [box('band:a'), box('slot:1.1:a'), box('slot:1.2:b')]))
  const alike = row('c', box('band:c', [box('band:a'), box('slot:1.1:a'), box('slot:1.2:b')]))

  expect(banded([narrow, wide, alike])).toEqual([alike])
  expect(banded([wide, narrow])).toEqual([wide])
})

test('a row without the mark stays, even when a marked row holds the same elements', () => {
  const older = row('old', box('slot:1.4:old'))
  const foreign = row('foreign', box(undefined, ['foreign']))
  const shared = row('mine', box('band:mine', [box('slot:1.1:mine'), box('slot:1.4:old')]))

  expect(banded([older, foreign, shared])).toEqual([older, foreign, shared])
})

test('marked rows that each hold something the others lack all stay', () => {
  const one = row('a', box('band:a', [box('slot:1.1:a')]))
  const other = row('b', box('band:b', [box('slot:1.2:b')]))

  expect(banded([one, other])).toEqual([one, other])
})
