import { expect, mock, test } from 'claude-code/testing'
import type { Engine } from 'claude-code/testing'
import type { On, SessionPromptCache, TurnUsage } from 'claude-code'

const SURFACES = ['terminal', 'desktop'] as const
const PROPS = {
  hasSurvey: false,
  isCollapsed: false,
  isWorking: false,
  maxRows: 10,
  bodyColumns: 80,
  scroll: { offset: 0, bodyRows: 10 },
  view: {},
}

/** What a response that read and wrote the cache cost. */
const CACHED: TurnUsage = {
  model: 'm',
  input_tokens: 9,
  output_tokens: 5_000,
  cache_read_input_tokens: 470_000,
  cache_creation_input_tokens: 250,
}

// What every classic event says of the session.
const SESSION = { session_id: 'abc', cwd: '/repo', transcript_path: '/home/me/.claude/projects/repo/abc.jsonl' }
const NOW = 1_700_000_000_000
const EVERY_MS = 15_000
const FIVE_MINUTES_MS = 300_000
const HOUR_MS = 3_600_000
const WARNING = '⚠ Caché caducada'
const COLD = [`${WARNING} · el próximo prompt vuelve a cachear 470k tokens`, 'engine']

// A session as the mod reads it, with no response yet, and the band above the
// prompt with what the engine draws there. The model, the speed and the cache's
// part of the row are hidden, so the desktop app's band, which holds the mod's
// row too, draws the warning alone. Each response of the main conversation
// leaves the cache as the engine tells it: lapsing `lifetimeMs` after the
// response, with `tokens` to write again, or holding nothing.
const stage = (
  $: Engine,
  on: On,
  surface: (typeof SURFACES)[number] = 'terminal',
  /** Settings over those that hide the row's parts. */
  more: Readonly<Record<string, unknown>> = {},
) => {
  mock.store(on, {
    settings: { showModel: false, showSpeed: false, showCache: false, showMiss: false, ...more },
  })

  const it = {
    clock: mock.clock(on, { now: NOW }),
    /** How long a request takes to be answered. */
    answeredInMs: 0,
    /** How long the cache a response leaves lives, and the tokens a next request writes again once it has lapsed. */
    lifetimeMs: HOUR_MS,
    tokens: 470_259 as number | undefined,
    /** Whether a response leaves anything in the cache. */
    isCaching: true,
    /** The main conversation's cache as the engine tells it; nothing before its first response. */
    told: undefined as SessionPromptCache | undefined,
    start: () => $.session.start({ cwd: '/repo', surface, isInteractive: true }),
    /** A request of the main conversation, or of that subagent, read to its end. */
    step: async (agentId?: string) => {
      const stream = $.turn.step({ turnId: 't1', index: 0, model: 'm', messageCount: 1, agentId })

      let next = await stream.next()

      while (next.done !== true) {
        next = await stream.next()
      }
    },
    /** The texts of the band, drawn with those props over the usual ones. */
    drawn: async (props: Partial<typeof PROPS> = {}) => {
      const ui = await $.ui.mount({
        plugin: 'bar-context',
        surface,
        component: 'AbovePrompt',
        props: { ...PROPS, ...props },
      })
      const texts = (await ui.findAll({ type: 'Text' })).map(found => found.text)

      await ui.unmount()

      return texts
    },
  }

  on('session.usage', () => ({
    value: {
      startedAt: 0,
      context: { window: 1_000_000 },
      rateLimits: [],
      ...(it.told === undefined ? {} : { promptCache: it.told }),
    },
  }))
  on('session.measure', (_, e) => ({ changed: e.changed }))
  on('settings.read', () => ({ value: {} }))
  on('session.start', (_, e) => ({ cwd: e.cwd }))
  on('classic.SessionStart', () => ({}))
  on('turn.step', async function* (_, e) {
    await it.clock.advance(it.answeredInMs)

    if (e.agentId === undefined) {
      it.told = it.isCaching
        ? {
            isWarm: true,
            expiresAt: it.clock.now() + it.lifetimeMs,
            ttl: it.lifetimeMs === HOUR_MS ? '1h' : '5m',
            ...(it.tokens === undefined ? {} : { recacheTokens: it.tokens }),
          }
        : { isWarm: false, ttl: '1h' }
    }

    return { turnId: e.turnId, index: e.index, answer: 'Done.', toolUses: [], stopReason: 'end_turn', usage: CACHED }
  })
  on('ui.render', { component: 'AbovePrompt' }, (engine, e) => {
    const { Text } = engine.ui.resolve(e)

    return <Text>engine</Text>
  })

  return it
}

for (const surface of SURFACES) {
  test(`${surface}: warns above the prompt once the cache the engine tells of has lapsed`, async ($, on) => {
    const it = stage($, on, surface)

    await it.start()
    await it.clock.advance(2 * HOUR_MS)
    expect(await it.drawn(), 'before any response').toEqual(['engine'])

    it.answeredInMs = 2 * EVERY_MS
    await it.step()
    await it.clock.advance(HOUR_MS - EVERY_MS)
    expect(await it.drawn()).toEqual(['engine'])

    // What is drawn beneath stays, after the warning.
    await it.clock.advance(EVERY_MS)
    expect(await it.drawn()).toEqual(COLD)

    // The next response warms it again, at once.
    await it.step()
    expect(await it.drawn()).toEqual(['engine'])
    await it.clock.advance(HOUR_MS - EVERY_MS)
    expect(await it.drawn()).toEqual(['engine'])
  })
}

test('a request that lands while the warning is up takes it down in the drawing that shows it', async ($, on) => {
  const it = stage($, on)

  await it.start()
  await it.step()
  await it.clock.advance(HOUR_MS)

  const band = await $.ui.mount({ plugin: 'bar-context', surface: 'terminal', component: 'AbovePrompt', props: PROPS })
  const texts = async () => (await band.findAll({ type: 'Text' })).map(found => found.text)

  expect(await texts()).toEqual(COLD)
  // Worked out as it is drawn from what the engine last told: no stale check can bring it back.
  await it.step()
  expect(await texts()).toEqual(['engine'])
  await it.clock.advance(EVERY_MS)
  expect(await texts()).toEqual(['engine'])
  await band.unmount()
})

test('says how much the next prompt caches again, as the engine tells it', async ($, on) => {
  const it = stage($, on)
  const CASES: readonly (readonly [tokens: number, said: string])[] = [
    [999, '999'],
    [436_291, '436k'],
    [1_250_000, '1.2M'],
  ]

  await it.start()

  for (const [tokens, said] of CASES) {
    it.tokens = tokens
    await it.step()
    await it.clock.advance(HOUR_MS)
    expect(await it.drawn(), `${tokens}`).toEqual([
      `${WARNING} · el próximo prompt vuelve a cachear ${said} tokens`,
      'engine',
    ])
  }
})

test('a warning says no tokens while the engine tells none', async ($, on) => {
  const it = stage($, on)

  it.tokens = undefined
  await it.start()
  await it.step()
  await it.clock.advance(HOUR_MS)
  expect(await it.drawn()).toEqual([WARNING, 'engine'])
})

test('keeps quiet while a turn runs or a survey is up', async ($, on) => {
  const it = stage($, on)

  await it.start()
  await it.step()
  await it.clock.advance(HOUR_MS)
  expect(await it.drawn({ isWorking: true })).toEqual(['engine'])
  expect(await it.drawn({ hasSurvey: true })).toEqual(['engine'])
  expect(await it.drawn()).toEqual(COLD)
})

test('the warning is in the color set', async ($, on) => {
  const colored = stage($, on, 'terminal', { warningColor: '#ff00ff' })

  await colored.start()
  await colored.step()
  await colored.clock.advance(HOUR_MS)

  const band = await $.ui.mount({ plugin: 'bar-context', surface: 'terminal', component: 'AbovePrompt', props: PROPS })

  expect((await band.find({ type: 'Text', text: /^⚠ Caché caducada/ }))?.props.color).toBe('#ff00ff')
  await band.unmount()
})

test('the warning is left out when hidden', async ($, on) => {
  const it = stage($, on, 'terminal', { showCacheWarning: false })

  await it.start()
  await it.step()
  await it.clock.advance(HOUR_MS)
  expect(await it.drawn()).toEqual(['engine'])
})

test('in the desktop app a survey up keeps the band free of the row, and in the terminal the band never has it', async ($, on) => {
  const row = async (surface: 'terminal' | 'desktop', props: Partial<typeof PROPS> = {}) => {
    const band = await $.ui.mount({
      plugin: 'bar-context',
      surface,
      component: 'AbovePrompt',
      props: { ...PROPS, ...props },
    })
    const found = await band.find({ key: 'bar-context-settings' })

    await band.unmount()

    return found !== undefined
  }

  stage($, on)
  expect(await row('desktop')).toBe(true)
  expect(await row('desktop', { hasSurvey: true })).toBe(false)
  expect(await row('terminal')).toBe(false)
})

for (const [lifetime, lifetimeMs] of [
  ['five minutes', FIVE_MINUTES_MS],
  ['an hour', HOUR_MS],
] as const) {
  test(`the cache lives as long as the engine says: ${lifetime}`, async ($, on) => {
    const it = stage($, on)

    it.lifetimeMs = lifetimeMs
    await it.start()
    await it.step()
    await it.clock.advance(lifetimeMs - EVERY_MS)
    expect(await it.drawn()).toEqual(['engine'])
    await it.clock.advance(EVERY_MS)
    expect(await it.drawn()).toEqual(COLD)
  })
}

test('a subagent’s request leaves the conversation’s cache as the engine last told it', async ($, on) => {
  const it = stage($, on)

  await it.start()
  await it.step()
  await it.clock.advance(HOUR_MS - EVERY_MS)
  await it.step('a1')
  await it.clock.advance(EVERY_MS)
  expect(await it.drawn()).toEqual(COLD)
})

test('a measurement that moves the cache, between responses, is the one drawn', async ($, on) => {
  const it = stage($, on)

  await it.start()
  await it.step()
  await it.clock.advance(HOUR_MS)
  expect(await it.drawn()).toEqual(COLD)

  it.told = { isWarm: true, expiresAt: it.clock.now() + HOUR_MS, ttl: '1h', recacheTokens: 470_259 }
  await $.session.measure({
    context: { window: 1_000_000 },
    rateLimits: [],
    promptCache: it.told,
    changed: ['promptCache'],
  })
  expect(await it.drawn()).toEqual(['engine'])
})

test('a cache the engine says holds nothing raises no warning', async ($, on) => {
  const it = stage($, on)

  it.isCaching = false
  await it.start()
  await it.step()
  await it.clock.advance(2 * HOUR_MS)
  expect(await it.drawn()).toEqual(['engine'])
})

test('a mod loaded into a running session takes the cache the engine tells', async ($, on) => {
  const it = stage($, on)

  it.told = { isWarm: true, expiresAt: NOW + FIVE_MINUTES_MS, ttl: '5m', recacheTokens: 470_259 }
  await it.start()
  await it.clock.advance(FIVE_MINUTES_MS - EVERY_MS)
  expect(await it.drawn()).toEqual(['engine'])
  await it.clock.advance(EVERY_MS)
  expect(await it.drawn()).toEqual(COLD)
})

test('a resumed conversation has the cache its last response left, until the engine tells it', async ($, on) => {
  const it = stage($, on)
  // A resumed conversation, which the engine tells nothing of until its first response.
  const begin = (fields: object) => {
    it.told = undefined

    return $.classic.SessionStart({ ...SESSION, source: 'resume', ...fields })
  }
  const LEFT = [`${WARNING} · el próximo prompt vuelve a cachear 287k tokens`, 'engine']

  await it.start()

  // Not lapsed fifty minutes on: in its hour, with ten minutes left.
  await begin({ seconds_since_last_response: 3000, context_tokens: 287_974 })
  expect(await it.drawn()).toEqual(['engine'])
  await it.clock.advance(10 * 60_000)
  expect(await it.drawn()).toEqual(LEFT)

  // Not lapsed two minutes on: its time left is not known, so nothing warns, until a response tells it.
  await begin({ seconds_since_last_response: 120, context_tokens: 287_974 })
  await it.clock.advance(2 * HOUR_MS)
  expect(await it.drawn()).toEqual(['engine'])
  it.lifetimeMs = FIVE_MINUTES_MS
  await it.step()
  await it.clock.advance(FIVE_MINUTES_MS)
  expect(await it.drawn()).toEqual(COLD)

  // Claude Code's own word that it has lapsed.
  await begin({
    source: 'fork',
    seconds_since_last_response: 400,
    context_tokens: 287_974,
    prompt_cache_likely_expired: true,
  })
  expect(await it.drawn()).toEqual(LEFT)

  // Nothing is known of one it says nothing of.
  await begin({})
  expect(await it.drawn()).toEqual(['engine'])
})

for (const source of ['startup', 'clear', 'compact'] as const) {
  test(`a conversation that starts over has no cache to lose: ${source}`, async ($, on) => {
    const it = stage($, on)

    await it.start()
    await it.step()
    await it.clock.advance(HOUR_MS)
    expect(await it.drawn()).toEqual(COLD)

    await $.classic.SessionStart({ ...SESSION, source })
    expect(await it.drawn()).toEqual(['engine'])
    await it.clock.advance(2 * HOUR_MS)
    expect(await it.drawn()).toEqual(['engine'])
  })
}
