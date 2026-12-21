import { expect, mock, test } from 'claude-code/testing'
import type { Engine } from 'claude-code/testing'
import type { On, PromptCacheMissCause, SessionContextBreakdown, SessionPromptCache } from 'claude-code'

const PANE = {
  plugin: 'bar-context',
  component: 'Pane',
  requestId: 'bar-context',
  props: {
    title: 'Contexto',
    isFocused: false,
    bodyColumns: 60,
    placement: 'dock',
    scroll: { offset: 0, bodyRows: 40 },
    view: {},
  },
} as const
const FOOTER = { plugin: 'bar-context', component: 'SessionMode', props: { modes: [] } } as const

// A session on Opus 5.5 at high effort, a fifth of its window used; the engine's
// footer holds its mode line and another mod's slot row; panes and toasts recorded.
const stage = (
  $: Engine,
  on: On,
  isStoreDown: boolean | 'unwritable' = false,
  /** What the store holds before the session starts. */
  saved: Record<string, unknown> = {},
) => {
  const open = new Set<string>()
  const it = {
    clock: mock.clock(on, { now: 1_700_000_000_000 }),
    open,
    toasts: [] as string[],
    /** The slash commands the row ran, as typed. */
    ran: [] as string[],
    /** Why a slash command cannot run, as a hook that denies it says; none when it can. */
    refusal: null as string | null,
    /** The state refuses to keep the settings, so a start fails. */
    isStateDown: false,
    /** Why the surface places no panes, as a screen of the desktop app answers; null where it places them. */
    unplaced: null as string | null,
    /** What went to the debug log. */
    logged: [] as string[],
    start: () => $.session.start({ cwd: '/repo', surface: 'terminal', isInteractive: true }),
    /**
     * How long the next request takes to be answered, its output tokens, what it reads from and writes to the cache,
     * and the likely causes of the last miss, as the engine tells them after it.
     */
    answer: { ms: 0, tokens: 0, read: 0, write: 0 } as {
      ms: number
      tokens: number
      read: number
      write: number
      causes?: PromptCacheMissCause[]
    },
    /** The main conversation's cache as the engine tells it, for an hour after each response; nothing before the first. */
    told: undefined as SessionPromptCache | undefined,
    /** The window's fill as the engine has it; none before a response of this session. */
    fill: { tokens: 38_000, window: 200_000, percent: 19 } as { tokens?: number; window: number; percent?: number },
    /** The window compaction measures against, as the summary breakdown tells it; none where it tells none. */
    compactsAt: undefined as number | undefined,
    /** What the session has cost in dollars; none where the engine keeps no ledger. */
    cost: undefined as number | undefined,
    /** A request of the main conversation to that model, read to its end. */
    step: async (model = 'claude-opus-5-5', agentId?: string) => {
      const stream = $.turn.step({
        turnId: 't1',
        index: 0,
        model,
        effort: 'xhigh',
        messageCount: 1,
        ...(agentId === undefined ? {} : { agentId }),
      })

      let next = await stream.next()

      while (next.done !== true) {
        next = await stream.next()
      }
    },
  }

  if (isStoreDown === 'unwritable') {
    // A project with saved settings, in a store that keeps and drops nothing.
    on('session.root', () => ({ value: '/repo' }))
    on('store.get', (_, e) => ({ value: e.key === 'settings:/repo' ? {} : undefined }))
    on('store.set', () => ({ deny: 'disk full' }))
    on('store.delete', () => ({ deny: 'disk full' }))
  } else if (isStoreDown) {
    on('store.get', () => ({ deny: 'store down' }))
  } else {
    // The store as `saved` stands whenever it is read.
    on('store.get', (_, e) => ({ value: saved[e.key] }))
    on('store.set', (_, e) => ((saved[e.key] = e.value), { value: undefined }))
    on('store.delete', (_, e) => (Reflect.deleteProperty(saved, e.key), { value: undefined }))
  }

  on('session.start', (_, e) => ({ cwd: e.cwd }))
  on('classic.SessionStart', () => ({}))
  on('classic.PostModelSwitch', () => ({}))
  on('session.measure', (_, e) => ({ context: e.context, rateLimits: e.rateLimits, changed: e.changed }))
  on('session.model', () => ({ value: 'claude-opus-5-5' }))
  on('settings.read', () => ({ value: { effortLevel: 'high' } }))
  on('session.usage', (_, e) => ({
    value: {
      startedAt: 0,
      context:
        e.breakdown === undefined || it.compactsAt === undefined
          ? it.fill
          : { ...it.fill, breakdown: { rawMaxTokens: it.compactsAt } as SessionContextBreakdown },
      rateLimits: [
        { kind: 'five_hour', percentUsed: 10 },
        { kind: 'seven_day', percentUsed: 10 },
      ],
      ...(it.cost === undefined ? {} : { cost: { usd: it.cost } }),
      ...(it.told === undefined ? {} : { promptCache: it.told }),
    },
  }))
  on('turn.step', async function* (_, e) {
    await it.clock.advance(it.answer.ms)
    // A response that read and wrote no cache leaves nothing in it.
    it.told =
      it.answer.read + it.answer.write === 0
        ? { isWarm: false, ttl: '1h' }
        : {
            isWarm: true,
            expiresAt: it.clock.now() + 60 * 60_000,
            ttl: '1h',
            recacheTokens: 10 + it.answer.read + it.answer.write,
            ...(it.answer.causes === undefined ? {} : { lastMissCauses: it.answer.causes }),
          }

    return {
      turnId: e.turnId,
      index: e.index,
      answer: '',
      toolUses: [],
      stopReason: 'end_turn',
      usage: {
        model: e.model,
        input_tokens: 10,
        output_tokens: it.answer.tokens,
        cache_read_input_tokens: it.answer.read,
        cache_creation_input_tokens: it.answer.write,
      },
    }
  })
  // As on a terminal too narrow for a pane nobody asked for: an open is placed
  // only while the press that asked for it is still running.
  let pressing = 0
  on('ui.press', { plugin: '*' }, async (_, e, next) => {
    pressing++
    try {
      return await next(e)
    } finally {
      pressing--
    }
  })
  // Where no pane is placed, an open still leaves the pane open, undrawn.
  on('ui.open', ($, e) =>
    it.unplaced !== null
      ? (open.add(e.id), { value: { isPlaced: false, reason: it.unplaced } })
      : pressing > 0
        ? (open.add(e.id), { value: { isPlaced: true } })
        : { value: { isPlaced: false, reason: 'unasked' } },
  )
  on('ui.close', ($, e) => (open.delete(e.id), { value: undefined }))
  on('ui.panes', () => ({
    value: [...open].map(id => ({ id, title: id, isShown: true, isFocused: false, isPlaced: true })),
  }))
  on('ui.toast', (_, e) => (it.toasts.push(e.text), { value: undefined }))
  on('ui.log', (_, e) => (it.logged.push(e.text), { value: undefined }))
  on('state.set', (_, e, next) => (it.isStateDown && e.key === 'settings' ? { deny: 'state down' } : next(e)))
  on('command.run', (_, e) => {
    if (it.refusal !== null) {
      throw new Error(it.refusal)
    }

    it.ran.push(`/${e.command} ${e.args}`)

    return { text: '' }
  })
  on('ui.render', { component: 'SessionMode' }, (engine, e) => {
    const { Box, Button, Text } = engine.ui.resolve(e)

    return (
      <Box flexDirection="column">
        <Text>auto mode on</Text>
        <Box width="100%">
          <Box key="slot:1.1:other">
            <Button key="other" plain label="other" onPress={() => undefined} />
          </Box>
        </Box>
      </Box>
    )
  })

  return it
}

type Drawn = {
  findAll: (query: { type: 'Text' }) => Promise<readonly { text: string; children: readonly unknown[] }[]>
}

// The words drawn, each once, a Text that holds others told by them: the
// engine's mode line, then the row as it reads, its buttons' words in it.
const texts = async (ui: Drawn) => {
  const words = (await ui.findAll({ type: 'Text' }))
    .filter(found => found.children.every(child => typeof child === 'string'))
    .map(found => found.text)

  return [words[0], words.slice(1).join('')]
}

test('the row shows model, effort, context and speed after the mode line and before the slot rows', async ($, on) => {
  const it = stage($, on)

  await it.start()

  const footer = await $.ui.mount({ ...FOOTER, surface: 'terminal' })
  expect((await texts(footer)).slice(0, 2)).toEqual(['auto mode on', 'Opus 5.5 high · Context ▰▱▱▱▱▱▱▱▱▱ 19%'])
  expect((await footer.findAll({ type: 'Button' })).map(button => button.props.label)).toEqual([
    'Opus 5.5',
    'high',
    '⚙',
    'other',
  ])

  // 500 tokens in 2 s, then 300 in 10 s: the last one's speed, and the session's.
  it.answer = { ms: 2000, tokens: 500, read: 0, write: 0 }
  await it.step()
  it.answer = { ms: 10_000, tokens: 300, read: 0, write: 0 }
  await it.step()
  expect((await texts(footer))[1]).toBe('Opus 5.5 xhigh · Context ▰▱▱▱▱▱▱▱▱▱ 19% · ⚡ 30 tok/s (ø 66)')
  await footer.unmount()
})

test('the model shown is the one switched to, before the session has it, and the one each request runs on', async ($, on) => {
  const it = stage($, on)

  await it.start()

  const footer = await $.ui.mount({ ...FOOTER, surface: 'terminal' })
  // The session still says Opus 5.5 when the switch to Fable 5.2 is told.
  await $.classic.PostModelSwitch({
    session_id: 'abc',
    cwd: '/repo',
    transcript_path: '/repo/abc.jsonl',
    from_model: 'claude-opus-5-5',
    to_model: 'claude-fable-5-2',
    requested_model: 'fable',
    source: 'command',
    context_tokens: 0,
    prompt_cache_warm: false,
    cache_ttl: '1h',
    estimated_cache_write_usd: 0,
    pricing: 'catalog',
  })
  expect((await texts(footer))[1]).toMatch(/^Fable 5\.2 high · /)

  // A switch no event told of: the next request's model.
  await it.step('claude-sonnet-5-5')
  expect((await texts(footer))[1]).toMatch(/^Sonnet 5\.5 xhigh · /)

  // A subagent's request runs on its own model, not the conversation's.
  await it.step('claude-haiku-5-5', 'agent-1')
  expect((await texts(footer))[1]).toMatch(/^Sonnet 5\.5 xhigh · /)
  await footer.unmount()
})

test('the cache counts down, turns red near its end and cold after, and a miss tells the causes the engine gives', async ($, on) => {
  const it = stage($, on)
  const cachePart = async (footer: Parameters<typeof texts>[0]) => (await texts(footer))[1]?.split(' · ')[2]

  await it.start()

  // An hour, as the engine tells it; 261k tokens in it.
  it.answer = { ms: 0, tokens: 0, read: 250_990, write: 10_000 }
  await it.step()

  const footer = await $.ui.mount({ ...FOOTER, surface: 'terminal' })
  expect(await cachePart(footer)).toBe('Cache 1h0m (261k)')
  await it.clock.advance(55 * 60_000)
  expect(await cachePart(footer)).toBe('Cache 5m (261k)')
  expect((await footer.find({ type: 'Text', text: /^Cache 5m$/ }))?.props.color).toBe('red')
  await it.clock.advance(5 * 60_000)
  expect(await cachePart(footer)).toBe('Cache fría (261k)')

  // The next request writes it all again, which the engine puts down to the hour that lapsed.
  it.answer = { ms: 0, tokens: 0, read: 0, write: 261_000, causes: ['ttl_expired_1h'] }
  await it.step()
  expect(await cachePart(footer)).toBe('Cache 1h0m (261k) ⚠ miss ttl_expired_1h')

  // A request that reads it back is no miss, though the engine still names the last; that one stays ten minutes.
  it.answer = { ms: 0, tokens: 0, read: 260_000, write: 1000, causes: ['ttl_expired_1h'] }
  await it.step()
  await it.clock.advance(10 * 60_000)
  expect(await cachePart(footer)).toBe('Cache 50m (261k)')

  // A miss with more than one likely cause names them all.
  it.answer = { ms: 0, tokens: 0, read: 0, write: 261_000, causes: ['model_changed', 'effort_changed'] }
  await it.step('claude-sonnet-5-5')
  expect(await cachePart(footer)).toBe('Cache 1h0m (261k) ⚠ miss model_changed, effort_changed')

  // One the engine could not examine shows alone.
  await it.clock.advance(60 * 60_000)
  it.answer = { ms: 0, tokens: 0, read: 0, write: 261_000 }
  await it.step()
  expect(await cachePart(footer)).toBe('Cache 1h0m (261k) ⚠ miss')
  await footer.unmount()
})

test('a resumed session drawn before session.start reached the mod: the row fills in at the start, its window as the resume left it', async ($, on) => {
  const it = stage($, on)

  it.fill = { window: 200_000 }
  await $.classic.SessionStart({
    session_id: 'abc',
    cwd: '/repo',
    transcript_path: '/repo/abc.jsonl',
    source: 'resume',
    seconds_since_last_response: 60,
    context_tokens: 50_000,
  })

  const footer = await $.ui.mount({ ...FOOTER, surface: 'terminal' })

  await it.clock.settle()
  await it.start()
  // A minute on, its cache lives for a time not known until a response tells it.
  expect((await texts(footer))[1]).toBe('Opus 5.5 high · Context ▰▰▱▱▱▱▱▱▱▱ 25% · Cache ? (50k)')

  // A response of this session reports the window again.
  it.fill = { tokens: 52_000, window: 200_000, percent: 26 }
  await $.session.measure({ context: it.fill, rateLimits: [], changed: ['context'] })
  expect((await texts(footer))[1]).toMatch(/Context ▰▰▱▱▱▱▱▱▱▱ 26%/)
  await footer.unmount()
})

test('the pane takes a label of 1 to 24 characters and a color it can paint, and says why it refuses others', async ($, on) => {
  const it = stage($, on)

  await it.start()

  const footer = await $.ui.mount({ ...FOOTER, surface: 'terminal' })
  const pane = await $.ui.mount({ ...PANE, surface: 'terminal' })
  const typed = (key: string, text: string) => $.ui.input({ plugin: 'bar-context', key, text })

  await typed('contextLabel', '   ')
  await typed('contextLabel', 'x'.repeat(25))
  await typed('lowColor', 'not a color')
  expect(it.toasts).toEqual([
    'Entre 1 y 24 caracteres',
    'Entre 1 y 24 caracteres',
    '«not a color» no es un color: usa #rrggbb, red o warning',
  ])

  await typed('contextLabel', ' Ctx ')
  await typed('lowColor', '#00ff00')
  expect(it.toasts).toHaveLength(3)
  expect((await texts(footer))[1]).toBe('Opus 5.5 high · Ctx ▰▱▱▱▱▱▱▱▱▱ 19%')
  await pane.unmount()
  await footer.unmount()
})

test('a screen of the desktop app that places no panes gets a toast for ⚙, and no panel left undrawn', async ($, on) => {
  const it = stage($, on)
  it.unplaced = 'the desktop app places no panes here'

  await $.session.start({ cwd: '/repo', surface: 'desktop', isInteractive: true })

  const band = await $.ui.mount({
    plugin: 'bar-context',
    component: 'AbovePrompt',
    surface: 'desktop',
    props: {
      hasSurvey: false,
      isCollapsed: false,
      isWorking: false,
      maxRows: 10,
      bodyColumns: 80,
      scroll: { offset: 0, bodyRows: 10 },
      view: {},
    },
  })
  await band.press({ key: 'bar-context-settings' })
  expect([...it.open]).toEqual([])
  expect(it.toasts).toEqual(['Los ajustes no se pueden abrir aquí: the desktop app places no panes here'])
  await band.unmount()

  // The terminal's ⚙ does as it always did.
  const footer = await $.ui.mount({ ...FOOTER, surface: 'terminal' })
  await footer.press({ key: 'bar-context-settings' })
  expect([...it.open]).toEqual(['bar-context'])
  expect(it.toasts).toHaveLength(1)
  await footer.unmount()
})

test('in the desktop app the row joins the row of another mod that shares the band, and one row is left', async ($, on) => {
  const it = stage($, on)
  // The row of another plugin, the test's own hook: marked while it shares the band.
  let isShared = false
  on('ui.render', { component: 'AbovePrompt' }, (engine, e) => {
    const { Box, Text } = engine.ui.resolve(e)

    return (
      <Box key={isShared ? 'band:other' : 'other'}>
        <Text>other</Text>
      </Box>
    )
  })

  await it.start()

  type Drawn = { type: string; props?: { label?: string }; children?: (Drawn | string)[]; part?: unknown }
  // The words of each row of the band, a button's by its label.
  const words = (node: Drawn | string): string[] =>
    typeof node === 'string'
      ? [node]
      : node.type === 'Button'
        ? [node.props?.label ?? '']
        : (node.children ?? []).flatMap(words)
  const band = async (surface: 'terminal' | 'desktop') => {
    const ui = await $.ui.mount({
      plugin: 'bar-context',
      component: 'AbovePrompt',
      surface,
      props: {
        hasSurvey: false,
        isCollapsed: false,
        isWorking: false,
        maxRows: 10,
        bodyColumns: 80,
        scroll: { offset: 0, bodyRows: 10 },
        view: {},
      },
    })
    const drawn = (await ui.drawn()) as unknown as Drawn

    await ui.unmount()

    return (drawn.part === undefined ? (drawn.children as Drawn[]) : [drawn]).map(words)
  }

  const [own = [], other] = await band('desktop')
  // No blank between the model and the effort: the app pads each button. The bar is of boxes, with no glyphs.
  expect(own.join('')).toBe('Opus 5.5high · Context 19%⚙')
  expect(other).toEqual(['other'])
  expect(await band('terminal')).toEqual([['other']])
  isShared = true
  expect(await band('desktop')).toEqual([['other', ...own]])
})

test('in the desktop app the row is monospaced and keeps to one row, its bar of boxes, where the terminal cuts it', async ($, on) => {
  const it = stage($, on)

  await it.start()

  type Drawn = {
    props?: { key?: string; mono?: boolean; wrap?: string; overflow?: string; flexWrap?: string; height?: number }
    children?: (Drawn | string)[]
  }
  // Whether any Box is monospaced, how each Text with a wrap of its own wraps,
  // the Boxes that clip a second row they wrap onto (one round the bar, which
  // hides it where too little room is left), and the bars of boxes.
  const looks = async (surface: 'terminal' | 'desktop') => {
    const ui = await $.ui.mount(
      surface === 'terminal'
        ? { ...FOOTER, surface }
        : {
            plugin: 'bar-context',
            component: 'AbovePrompt',
            surface,
            props: {
              hasSurvey: false,
              isCollapsed: false,
              isWorking: false,
              maxRows: 10,
              bodyColumns: 80,
              scroll: { offset: 0, bodyRows: 10 },
              view: {},
            },
          },
    )
    const all = (node: Drawn | string): Drawn[] =>
      typeof node === 'string' ? [] : [node, ...(node.children ?? []).flatMap(all)]
    const nodes = all((await ui.drawn()) as unknown as Drawn)

    await ui.unmount()

    return {
      isMono: nodes.some(node => node.props?.mono === true),
      wraps: nodes.flatMap(node => (node.props?.wrap === undefined ? [] : [node.props.wrap])),
      clips: nodes.filter(
        ({ props }) => props?.flexWrap === 'wrap' && props.overflow === 'hidden' && props.height === 1,
      ).length,
      bars: nodes.filter(node => node.props?.key === 'bar').length,
    }
  }

  expect(await looks('desktop')).toEqual({ isMono: true, wraps: [], clips: 1, bars: 1 })
  expect(await looks('terminal')).toEqual({ isMono: false, wraps: ['truncate-end'], clips: 0, bars: 0 })
})

test('⚙ opens the pane, whose changes hold for the session, and saved as global, for the next one', async ($, on) => {
  const it = stage($, on)

  await it.start()

  const footer = await $.ui.mount({ ...FOOTER, surface: 'terminal' })
  await footer.press({ key: 'bar-context-settings' })
  expect([...it.open]).toEqual(['bar-context'])

  const pane = await $.ui.mount({ ...PANE, surface: 'terminal' })
  await pane.press({ key: 'showModel' })
  await pane.press({ key: 'showTokens' })
  expect((await texts(footer))[1]).toBe('high · Context ▰▱▱▱▱▱▱▱▱▱ 19% (38k/200k)')

  // Unsaved, the next session starts from the defaults again.
  await it.start()
  expect((await texts(footer))[1]).toBe('Opus 5.5 high · Context ▰▱▱▱▱▱▱▱▱▱ 19%')

  // Saved as global, the next session starts with it.
  await pane.press({ key: 'showModel' })
  await pane.press({ key: 'save-global' })
  await it.start()
  expect((await texts(footer))[1]).toBe('high · Context ▰▱▱▱▱▱▱▱▱▱ 19%')

  await pane.press({ key: 'reset' })
  expect((await texts(footer))[1]).toBe('Opus 5.5 high · Context ▰▱▱▱▱▱▱▱▱▱ 19%')
  await pane.unmount()
  await footer.press({ key: 'bar-context-settings' })
  expect([...it.open]).toEqual([])
  await footer.unmount()
})

test('the pane shows its fields in the mobile app too', async ($, on) => {
  await stage($, on).start()

  const pane = await $.ui.mount({ ...PANE, surface: 'mobile' })

  expect(await pane.find({ type: 'Input', key: 'contextLabel' })).toBeDefined()
  await pane.unmount()
})

type Pressable = {
  findAll: (query: { type: 'Button' }) => Promise<readonly { props: { label?: string } }[]>
}

const labels = async (ui: Pressable) => (await ui.findAll({ type: 'Button' })).map(found => found.props.label)

// What Claude Code tells once /model has switched the session.
const SWITCHED = {
  session_id: 'abc',
  cwd: '/repo',
  transcript_path: '/repo/abc.jsonl',
  from_model: 'claude-opus-5-5',
  to_model: 'claude-sonnet-5-5',
  requested_model: 'sonnet',
  source: 'command',
  context_tokens: 0,
  prompt_cache_warm: false,
  cache_ttl: '1h',
  estimated_cache_write_usd: 0,
  pricing: 'catalog',
} as const

test('a click on the model offers the models, and the one picked is switched to as /model does', async ($, on) => {
  const it = stage($, on)

  await it.start()

  const footer = await $.ui.mount({ ...FOOTER, surface: 'terminal' })

  expect(await labels(footer)).toEqual(['Opus 5.5', 'high', '⚙', 'other'])
  await footer.press({ key: 'bar-context-model' })
  // The current model a pill, the others and a way out to press; the effort stays.
  expect(await labels(footer)).toEqual(['default', 'sonnet', 'haiku', 'fable', '✕', 'high', '⚙', 'other'])
  expect((await texts(footer))[1]).toMatch(/^Modelo opus {2}high · Context/)
  expect(it.ran).toEqual([])

  await footer.press({ key: 'pick-model-sonnet' })
  expect(it.ran).toEqual(['/model sonnet'])
  // Closed at once; the name follows the switch, which tells it before the session does.
  expect(await labels(footer)).toEqual(['Opus 5.5', 'high', '⚙', 'other'])
  await $.classic.PostModelSwitch(SWITCHED)
  expect((await texts(footer))[1]).toMatch(/^Sonnet 5\.5 high · /)
  expect(it.toasts).toEqual([])
  await footer.unmount()
})

test('a click on the effort offers the levels, and the one picked is switched to as /effort does', async ($, on) => {
  const it = stage($, on)

  await it.start()

  const footer = await $.ui.mount({ ...FOOTER, surface: 'terminal' })

  await footer.press({ key: 'bar-context-effort' })
  expect(await labels(footer)).toEqual(['Opus 5.5', 'low', 'medium', 'xhigh', 'max', '✕', '⚙', 'other'])
  expect((await texts(footer))[1]).toMatch(/^Opus 5\.5 Esfuerzo high {2}· Context/)

  await footer.press({ key: 'pick-effort-low' })
  expect(it.ran).toEqual(['/effort low'])
  // The row shows the level asked for at once, before a request tells.
  expect((await texts(footer))[1]).toMatch(/^Opus 5\.5 low · /)
  expect(await labels(footer)).toEqual(['Opus 5.5', 'low', '⚙', 'other'])
  await footer.unmount()
})

test('the options go away with ✕ or a second click, and a click on the other one moves them', async ($, on) => {
  const it = stage($, on)

  await it.start()

  const footer = await $.ui.mount({ ...FOOTER, surface: 'terminal' })

  await footer.press({ key: 'bar-context-model' })
  await footer.press({ key: 'bar-context-pick-close' })
  expect(await labels(footer)).toEqual(['Opus 5.5', 'high', '⚙', 'other'])

  await footer.press({ key: 'bar-context-model' })
  await footer.press({ key: 'bar-context-effort' })
  expect((await labels(footer)).slice(0, 3)).toEqual(['Opus 5.5', 'low', 'medium'])
  await footer.press({ key: 'bar-context-pick-close' })
  expect(it.ran).toEqual([])
  await footer.unmount()
})

test('a switch Claude Code refuses says so, and the row stays as it was', async ($, on) => {
  const it = stage($, on)

  it.refusal = 'a turn is running'
  await it.start()

  const footer = await $.ui.mount({ ...FOOTER, surface: 'terminal' })

  await footer.press({ key: 'bar-context-effort' })
  await footer.press({ key: 'pick-effort-max' })
  expect(it.toasts).toHaveLength(1)
  expect(it.toasts[0]).toMatch(/^No se pudo ejecutar \/effort max: /)
  expect((await texts(footer))[1]).toMatch(/^Opus 5\.5 high · /)
  await footer.unmount()
})

test('with the model hidden, only the effort is a click', async ($, on) => {
  const it = stage($, on)

  await it.start()

  const footer = await $.ui.mount({ ...FOOTER, surface: 'terminal' })
  const pane = await $.ui.mount({ ...PANE, surface: 'terminal' })

  await pane.press({ key: 'showModel' })
  expect(await labels(footer)).toEqual(['high', '⚙', 'other'])
  await pane.press({ key: 'showEffort' })
  expect(await labels(footer)).toEqual(['⚙', 'other'])
  await pane.unmount()
  await footer.unmount()
})

test('a model id with its window, claude-opus-4-6[1m], reads as Opus 4.6', async ($, on) => {
  const it = stage($, on)

  await it.start()

  const footer = await $.ui.mount({ ...FOOTER, surface: 'terminal' })

  await it.step('claude-opus-4-6[1m]')
  expect((await texts(footer))[1]).toMatch(/^Opus 4\.6 xhigh · /)
  // Ids with a date, or with no minor, still read as they did.
  await it.step('claude-sonnet-4-5-20250929')
  expect((await texts(footer))[1]).toMatch(/^Sonnet 4\.5 xhigh · /)
  await it.step('claude-opus-4-20250514')
  expect((await texts(footer))[1]).toMatch(/^Opus 4 xhigh · /)
  await footer.unmount()
})

test('a threshold takes plain digits only: not an empty text, 0x10 or 1e2', async ($, on) => {
  const it = stage($, on)

  await it.start()

  const pane = await $.ui.mount({ ...PANE, surface: 'terminal' })
  const typed = (key: string, text: string) => $.ui.input({ plugin: 'bar-context', key, text })

  await typed('midFrom', '')
  await typed('midFrom', '   ')
  await typed('midFrom', '0x10')
  await typed('midFrom', '1e2')
  await typed('midFrom', '-5')
  await typed('midFrom', '101')
  await typed('midFrom', '12.5')
  expect(it.toasts).toEqual(Array(7).fill('Un número entero de 0 a 100'))

  await typed('midFrom', ' 0 ')
  await typed('midFrom', '40')
  expect(it.toasts).toHaveLength(7)
  expect(await pane.find({ type: 'Input', key: 'midFrom' })).toMatchObject({ props: { value: '40' } })
  await pane.unmount()
})

test('changes pressed together all land', async ($, on) => {
  const it = stage($, on)

  await it.start()

  const footer = await $.ui.mount({ ...FOOTER, surface: 'terminal' })
  const pane = await $.ui.mount({ ...PANE, surface: 'terminal' })

  await Promise.all([
    pane.press({ key: 'showModel' }),
    pane.press({ key: 'showEffort' }),
    pane.press({ key: 'showBar' }),
  ])
  expect((await texts(footer))[1]).toBe('Context 19%')
  await pane.unmount()
  await footer.unmount()
})

test('a save or a forget the store refuses says so, and the pane does not mark it done', async ($, on) => {
  const it = stage($, on, 'unwritable')

  await it.start()

  const pane = await $.ui.mount({ ...PANE, surface: 'terminal' })
  const source = async () => (await pane.find({ type: 'Text', text: /^Ajustes/ }))?.text

  await pane.press({ key: 'showTokens' })
  await pane.press({ key: 'save-project' })
  await pane.press({ key: 'save-global' })
  await pane.press({ key: 'forget-project' })
  expect(it.toasts).toEqual([
    'No se pudieron guardar los ajustes: bar-context: $.store.set: disk full',
    'No se pudieron guardar los ajustes: bar-context: $.store.set: disk full',
    'No se pudieron olvidar los ajustes del proyecto: bar-context: $.store.delete: disk full',
  ])
  expect(it.logged).toContain('saving the settings failed: bar-context: $.store.set: disk full')
  expect(it.logged).toContain("forgetting the project's settings failed: bar-context: $.store.delete: disk full")
  // Still the project's, still unsaved, and the project's settings still there to forget.
  expect(await source()).toBe('Ajustes de este proyecto · cambios sin guardar')
  expect(await pane.find({ key: 'forget-project' })).toBeDefined()
  await pane.unmount()
})

test('a start that fails says why in the debug log, and the next start fills the row in', async ($, on) => {
  const it = stage($, on)

  it.isStateDown = true
  await it.start()
  expect(it.logged).toContain('starting failed: bar-context: $.state.set: state down')

  it.isStateDown = false

  // Drawing writes no state, so it starts nothing: the row waits.
  const footer = await $.ui.mount({ ...FOOTER, surface: 'terminal' })

  await it.clock.settle()
  expect((await texts(footer))[1]).not.toMatch(/^Opus 5\.5 high · Context/)

  await it.start()
  expect((await texts(footer))[1]).toMatch(/^Opus 5\.5 high · Context/)
  await footer.unmount()
})

test('a store that cannot be read leaves the session on its defaults, and says why in the debug log', async ($, on) => {
  const it = stage($, on, true)

  await it.start()

  const footer = await $.ui.mount({ ...FOOTER, surface: 'terminal' })

  expect((await texts(footer))[1]).toMatch(/^Opus 5\.5 high · Context/)
  expect(it.logged).toContain('reading the saved settings failed: bar-context: $.store.get: store down')
  await footer.unmount()
})

test('the row is drawn again every 15 seconds, by one timer however often the session starts', async ($, on) => {
  const it = stage($, on)
  let invalidated = 0

  on('ui.invalidate', (_, e, next) => {
    invalidated++

    return next(e)
  })
  await it.start()
  await it.start()
  invalidated = 0
  await it.clock.advance(14_999)
  expect(invalidated).toBe(0)
  await it.clock.advance(1)
  expect(invalidated).toBe(1)
  await it.clock.advance(15_000)
  expect(invalidated).toBe(2)
})

const SOURCE = /^Ajustes/

test('a session that tells no project has no project settings, to load or to save', async ($, on) => {
  const it = stage($, on, false, { 'settings:null': { showBar: false }, settings: { showPercent: false } })

  await it.start()

  const footer = await $.ui.mount({ ...FOOTER, surface: 'terminal' })
  const pane = await $.ui.mount({ ...PANE, surface: 'terminal' })

  expect((await texts(footer))[1]).toBe('Opus 5.5 high · Context ▰▱▱▱▱▱▱▱▱▱')
  await pane.press({ key: 'save-project' })
  expect(it.toasts).toEqual(['Esta sesión no dice cuál es su proyecto'])
  expect(await pane.find({ key: 'forget-project' })).toBeUndefined()
  await pane.unmount()
  await footer.unmount()
})

test('a session starts with its project’s settings before the global ones', async ($, on) => {
  const it = stage($, on, false, { settings: { showBar: false }, 'settings:/repo': { showPercent: false } })

  on('session.root', () => ({ value: '/repo' }))
  await it.start()

  const footer = await $.ui.mount({ ...FOOTER, surface: 'terminal' })

  expect((await texts(footer))[1]).toBe('Opus 5.5 high · Context ▰▱▱▱▱▱▱▱▱▱')
  await footer.unmount()
})

test('the pane tells where the settings came from, and what changed in them or was saved', async ($, on) => {
  const it = stage($, on, false, { 'settings:/repo': { showTokens: true } })

  on('session.root', () => ({ value: '/repo' }))
  await it.start()

  const pane = await $.ui.mount({ ...PANE, surface: 'terminal' })
  const source = async () => (await pane.find({ type: 'Text', text: SOURCE }))?.text
  const projectSave = async () => (await pane.find({ key: 'save-project' }))?.props.variant

  // As the project saved them, whatever the global ones are.
  expect(await source()).toBe('Ajustes de este proyecto')
  expect(await projectSave()).toBe('secondary')
  expect(await pane.find({ key: 'forget-project' })).toBeDefined()
  expect(await pane.find({ type: 'Text', text: /tiene los suyos/ })).toBeUndefined()

  // Changed, they are unsaved; changed back to what the project saved, they are not.
  await pane.press({ key: 'showModel' })
  expect(await source()).toBe('Ajustes de este proyecto · cambios sin guardar')
  expect(await projectSave()).toBe('primary')
  await pane.press({ key: 'showModel' })
  expect(await source()).toBe('Ajustes de este proyecto')

  // Saved as global, the session is on those, and the project's own are said to stand over them.
  await pane.press({ key: 'save-global' })
  expect(await source()).toBe('Ajustes globales')
  expect(
    await pane.find({ type: 'Text', text: 'Este proyecto tiene los suyos, que mandan al arrancar.' }),
  ).toBeDefined()
  await pane.unmount()
})

test('saved for the project, the settings are the project’s and it has some to forget', async ($, on) => {
  const it = stage($, on)

  on('session.root', () => ({ value: '/repo' }))
  await it.start()

  const pane = await $.ui.mount({ ...PANE, surface: 'terminal' })

  expect(await pane.find({ key: 'forget-project' })).toBeUndefined()
  await pane.press({ key: 'showTokens' })
  await pane.press({ key: 'save-project' })
  expect((await pane.find({ type: 'Text', text: SOURCE }))?.text).toBe('Ajustes de este proyecto')
  expect(await pane.find({ key: 'forget-project' })).toBeDefined()
  await pane.unmount()
})

test('settings that came from the defaults are unsaved against the defaults, not against what the store holds now', async ($, on) => {
  const saved: Record<string, unknown> = {}
  const it = stage($, on, false, saved)

  await it.start()
  // Another session saved some global settings since this one started.
  saved.settings = { showTokens: true }

  const pane = await $.ui.mount({ ...PANE, surface: 'terminal' })

  await pane.press({ key: 'showTokens' })
  expect((await pane.find({ type: 'Text', text: SOURCE }))?.text).toBe('Ajustes por defecto · cambios sin guardar')
  await pane.unmount()
})

test('the options of the effort or the model close on a second click, and the effort already known stays through a start', async ($, on) => {
  const it = stage($, on)

  await it.start()

  const footer = await $.ui.mount({ ...FOOTER, surface: 'terminal' })

  // Two clicks that land together: the second finds the options up.
  await Promise.all([footer.press({ key: 'bar-context-model' }), footer.press({ key: 'bar-context-model' })])
  expect(await labels(footer)).toEqual(['Opus 5.5', 'high', '⚙', 'other'])

  // The request's effort is the one shown; a start does not take it back to the settings'.
  await it.step()
  await it.start()
  expect((await texts(footer))[1]).toMatch(/^Opus 5\.5 xhigh · /)
  await footer.unmount()
})

test('the tier of the window turns bold from the high share', async ($, on) => {
  const it = stage($, on)

  await it.start()

  const footer = await $.ui.mount({ ...FOOTER, surface: 'terminal' })
  const context = async () => (await footer.find({ type: 'Text', text: /^Context/ }))?.props.weight

  expect(await context()).toBeUndefined()
  it.fill = { tokens: 160_000, window: 200_000, percent: 80 }
  await $.session.measure({ context: it.fill, rateLimits: [], changed: ['context'] })
  expect(await context()).toBe('semibold')
  await footer.unmount()
})

test('the share is of the window the conversation compacts at, as /context tells it, the tokens over it', async ($, on) => {
  const it = stage($, on, false, { settings: { showTokens: true } })

  // A model of a million tokens that compacts at 400k, a fifth of its window used.
  it.fill = { tokens: 200_000, window: 1_000_000, percent: 20 }
  it.compactsAt = 400_000
  await it.start()

  const footer = await $.ui.mount({ ...FOOTER, surface: 'terminal' })

  expect((await texts(footer))[1]).toMatch(/Context ▰▰▰▰▰▱▱▱▱▱ 50% \(200k\/400k\)/)

  // A response that reports more; an auto-compact window switched off measures against the whole model's.
  it.fill = { tokens: 300_000, window: 1_000_000, percent: 30 }
  await $.session.measure({ context: it.fill, rateLimits: [], changed: ['context'] })
  expect((await texts(footer))[1]).toMatch(/Context ▰▰▰▰▰▰▰▱▱▱ 75% \(300k\/400k\)/)
  it.compactsAt = undefined
  await $.session.measure({ context: it.fill, rateLimits: [], changed: ['context'] })
  expect((await texts(footer))[1]).toMatch(/Context ▰▰▰▱▱▱▱▱▱▱ 30% \(300k\/1\.0M\)/)
  await footer.unmount()
})

test('a resumed conversation takes up its share of the window it compacts at', async ($, on) => {
  const it = stage($, on)

  it.fill = { window: 1_000_000 }
  it.compactsAt = 400_000
  await $.classic.SessionStart({
    session_id: 'abc',
    cwd: '/repo',
    transcript_path: '/repo/abc.jsonl',
    source: 'resume',
    seconds_since_last_response: 60,
    context_tokens: 100_000,
  })
  await it.start()

  const footer = await $.ui.mount({ ...FOOTER, surface: 'terminal' })

  expect((await texts(footer))[1]).toMatch(/Context ▰▰▱▱▱▱▱▱▱▱ 25%/)
  await footer.unmount()
})

test('a measure with no fill keeps the one a resume told', async ($, on) => {
  const it = stage($, on)

  it.fill = { window: 200_000 }
  await $.classic.SessionStart({
    session_id: 'abc',
    cwd: '/repo',
    transcript_path: '/repo/abc.jsonl',
    source: 'resume',
    seconds_since_last_response: 60,
    context_tokens: 50_000,
  })
  await it.start()

  const footer = await $.ui.mount({ ...FOOTER, surface: 'terminal' })

  await $.session.measure({ context: { window: 200_000 }, rateLimits: [], changed: ['context'] })
  expect((await texts(footer))[1]).toMatch(/Context ▰▰▱▱▱▱▱▱▱▱ 25%/)
  await footer.unmount()
})

test('a conversation that starts has no cache and no fill of a last response to take up', async ($, on) => {
  const it = stage($, on)

  it.fill = { window: 200_000 }
  await $.classic.SessionStart({
    session_id: 'abc',
    cwd: '/repo',
    transcript_path: '/repo/abc.jsonl',
    source: 'startup',
    seconds_since_last_response: 60,
    context_tokens: 50_000,
  })
  await it.start()

  const footer = await $.ui.mount({ ...FOOTER, surface: 'terminal' })

  expect((await texts(footer))[1]).toBe('Opus 5.5 high')
  await footer.unmount()
})

test('a resumed conversation brings no miss of the one before, and keeps the window size it knows', async ($, on) => {
  const it = stage($, on)

  await it.start()
  it.answer = { ms: 0, tokens: 0, read: 0, write: 10_000 }
  await it.step()
  await it.clock.advance(2 * 60 * 60_000)
  await it.step()

  const footer = await $.ui.mount({ ...FOOTER, surface: 'terminal' })

  expect((await texts(footer))[1]).toContain('⚠ miss')

  // A window of another size, which the session now reports, is not the one known.
  it.fill = { window: 1_000_000 }
  await $.classic.SessionStart({
    session_id: 'abc',
    cwd: '/repo',
    transcript_path: '/repo/abc.jsonl',
    source: 'resume',
    seconds_since_last_response: 60,
    context_tokens: 100_000,
  })
  expect((await texts(footer))[1]).not.toContain('⚠ miss')
  expect((await texts(footer))[1]).toContain('Context ▰▰▰▰▰▱▱▱▱▱ 50%')
  await footer.unmount()
})

test('a response that put out nothing, or took no time, says no speed', async ($, on) => {
  const it = stage($, on)

  await it.start()

  const footer = await $.ui.mount({ ...FOOTER, surface: 'terminal' })

  it.answer = { ms: 2000, tokens: 0, read: 0, write: 0 }
  await it.step()
  expect((await texts(footer))[1]).not.toContain('⚡')
  it.answer = { ms: 0, tokens: 500, read: 0, write: 0 }
  await it.step()
  expect((await texts(footer))[1]).not.toContain('⚡')
  await footer.unmount()
})

test('the session’s cost is off until the pane turns it on, then follows the ledger in the muted color', async ($, on) => {
  const it = stage($, on)

  it.cost = 0.4
  await it.start()

  const footer = await $.ui.mount({ ...FOOTER, surface: 'terminal' })
  const pane = await $.ui.mount({ ...PANE, surface: 'terminal' })

  expect((await texts(footer))[1]).toBe('Opus 5.5 high · Context ▰▱▱▱▱▱▱▱▱▱ 19%')
  expect((await pane.find({ key: 'showCost' }))?.text).toBe('□ Coste estimado de la sesión ($0.42)')

  await pane.press({ key: 'showCost' })
  expect((await texts(footer))[1]).toBe('Opus 5.5 high · Context ▰▱▱▱▱▱▱▱▱▱ 19% · $0.40')
  expect((await footer.find({ type: 'Text', text: /^\$0\.40$/ }))?.props.color).toBe('#8a8a8a')

  // The ledger's total as each measurement tells it.
  await $.session.measure({ context: it.fill, rateLimits: [], cost: { usd: 12.345 }, changed: ['cost'] })
  expect((await texts(footer))[1]).toMatch(/ · \$12\.35$/)
  await $.session.measure({ context: it.fill, rateLimits: [], cost: { usd: 0 }, changed: ['cost'] })
  expect((await texts(footer))[1]).toMatch(/ · \$0\.00$/)

  // An engine with no ledger has none to show.
  await $.session.measure({ context: it.fill, rateLimits: [], changed: ['context'] })
  expect((await texts(footer))[1]).toBe('Opus 5.5 high · Context ▰▱▱▱▱▱▱▱▱▱ 19%')
  await pane.unmount()
  await footer.unmount()
})

test('a session that starts with its cost on shows what the engine has spent so far', async ($, on) => {
  const it = stage($, on, false, { settings: { showCost: true } })

  it.cost = 1.5
  await it.start()

  const footer = await $.ui.mount({ ...FOOTER, surface: 'terminal' })

  expect((await texts(footer))[1]).toBe('Opus 5.5 high · Context ▰▱▱▱▱▱▱▱▱▱ 19% · $1.50')
  await footer.unmount()
})

test('the pane marks each switch with a square, each color with a swatch, and each field with a ground in the terminal', async ($, on) => {
  const it = stage($, on)

  await it.start()

  const terminal = await $.ui.mount({ ...PANE, surface: 'terminal' })
  const mobile = await $.ui.mount({ ...PANE, surface: 'mobile' })
  const grounded = async (ui: typeof terminal | typeof mobile) =>
    (await ui.findAll({ type: 'Box' })).filter(found => found.props.backgroundColor === 'subtle').length

  expect((await terminal.find({ key: 'showBar' }))?.text).toBe('■ Barra del contexto')
  await terminal.press({ key: 'showBar' })
  expect((await terminal.find({ key: 'showBar' }))?.text).toBe('□ Barra del contexto')
  expect((await terminal.findAll({ type: 'Text', text: '■' })).map(found => found.props.color)).toEqual(COLOR_DEFAULTS)
  expect(await grounded(terminal)).toBe(20)
  expect(await grounded(mobile)).toBe(0)
  await terminal.unmount()
  await mobile.unmount()
})

const COLOR_DEFAULTS = [
  '#8787d7',
  '#8787d7',
  '#8a8a8a',
  '#d78700',
  'red',
  '#5f5f5f',
  '#d7af5f',
  '#8a8a8a',
  'red',
  '#8a8a8a',
  'error',
  '#cc0000',
]
