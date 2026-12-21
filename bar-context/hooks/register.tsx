import { atom, read, update } from 'claude-code'
import type { EngineInterface, Register, RenderSurface, SessionContextUsage, Timer } from 'claude-code'

import type { Preferences } from '../types'
import { reasonOf } from './failure'
import { EFFORTS, MODELS, aliasOf, clickable, toggled } from './picker'
import { cacheTold, coldOf, isMiss, isResume, resumed } from './prompt-cache'
import {
  COLORS,
  COUNTS,
  DEFAULTS,
  LABELS,
  PARTS,
  colorProblem,
  countOf,
  differs,
  entered,
  labelProblem,
  loaded,
  projectKeyOf,
  provenanceOf,
  savedAs,
} from './preferences'
import type { Words } from './preferences'
import { compactShare, runsOf, short, warningShown } from './readout'
import type { Bar, Run } from './readout'
import { banded, laysIn, marked } from './band'
import { BAND_ROW, placed } from './slots'
import { TEXT } from './text'
import { effortStarted, fillAfter, fillAtStart, fillOf, isTimed, modelAsked, modelNamed, speedAfter } from './usage'

const PANE = 'bar-context'
const EVERY_MS = 15_000

// The main conversation's prompt cache as the engine tells it after each
// response, and before a resumed conversation's first one, which the engine
// tells nothing of, as Claude Code says it was left. The band draws it as cold
// once it has lapsed, worked out as it is drawn from it and the clock.
const promptCache = atom({ plugin: 'bar-context', key: 'promptCache' } as const, null)
const miss = atom({ plugin: 'bar-context', key: 'miss' } as const, null)
const fill = atom({ plugin: 'bar-context', key: 'fill' } as const, null)
const speed = atom({ plugin: 'bar-context', key: 'speed' } as const, { last: null, tokens: 0, ms: 0 })
const cost = atom({ plugin: 'bar-context', key: 'cost' } as const, null)
const model = atom({ plugin: 'bar-context', key: 'model' } as const, { name: null, effort: null })
const picker = atom({ plugin: 'bar-context', key: 'picker' } as const, null)
const settings = atom({ plugin: 'bar-context', key: 'settings' } as const, DEFAULTS)
const origin = atom({ plugin: 'bar-context', key: 'origin' } as const, {
  source: 'defaults',
  isChanged: false,
  hasProject: false,
})

type Elements = ReturnType<EngineInterface['ui']['resolve']>

/** A call that failed gives `fallback`, the mod showing less, and its cause goes to the debug log. */
const orElse =
  <T,>($: EngineInterface, doing: string, fallback: T) =>
  (failure: unknown): T => {
    $.ui.log(`${doing} failed: ${reasonOf(failure)}`, { to: 'debug' })

    return fallback
  }

// --- Settings: this session's, saved for its project or for every project ---

// The store's key for the session's project, by its root folder; none where
// the session tells no root.
const projectKey = async ($: EngineInterface) => {
  const root = await $.session.root().catch(orElse($, 'reading the project root', null))

  return projectKeyOf(root)
}

// The settings a session starts with: its project's, else the global ones,
// else the defaults.
const loadSettings = async ($: EngineInterface) => {
  const key = await projectKey($)
  const reading = orElse($, 'reading the saved settings', undefined)
  const project = key === undefined ? undefined : await $.store.get(key).catch(reading)
  const global = await $.store.get('settings').catch(reading)

  await update($, settings, () => loaded(project ?? global))
  await update($, origin, () => provenanceOf(project, global))
}

// Unsaved while the session's settings differ from what they came from: the
// project's saved ones, the global ones or the defaults.
const isUnsaved = async ($: EngineInterface, now: Preferences) => {
  const { source } = await read($, origin)
  const key = source === 'project' ? await projectKey($) : 'settings'
  const saved =
    source === 'defaults' || key === undefined
      ? DEFAULTS
      : loaded(await $.store.get(key).catch(orElse($, 'reading the saved settings', undefined)))

  return differs(now, saved)
}

// A change holds for this session alone, until it is saved.
const change = async ($: EngineInterface, patch: Partial<Preferences>) => {
  // The patch lands on the settings as they stand when it is written, so quick clicks keep each other's.
  const changed = await update($, settings, current => ({ ...current, ...patch }))
  const unsaved = await isUnsaved($, changed)
  await update($, origin, now => ({ ...now, isChanged: unsaved }))
}

const save = async ($: EngineInterface, where: 'project' | 'global') => {
  const key = where === 'project' ? await projectKey($) : 'settings'

  if (key === undefined) {
    $.ui.toast(TEXT.noProject)

    return
  }

  // A save that fails is not marked as saved: the pane keeps showing the changes as unsaved.
  try {
    await $.store.set(key, await read($, settings))
  } catch (failure) {
    orElse($, 'saving the settings', undefined)(failure)
    $.ui.toast(TEXT.cannotSave(reasonOf(failure)))

    return
  }

  await update($, origin, now => savedAs(now, where))
}

// The project's saved settings dropped: the session takes the global ones,
// else the defaults. Where they cannot be dropped, the session keeps its own.
const forgetProject = async ($: EngineInterface) => {
  const key = await projectKey($)

  if (key !== undefined) {
    try {
      await $.store.delete(key)
    } catch (failure) {
      orElse($, "forgetting the project's settings", undefined)(failure)
      $.ui.toast(TEXT.cannotForget(reasonOf(failure)))

      return
    }
  }

  await loadSettings($)
}

const nameModel = async ($: EngineInterface, id?: string) => {
  const known = id ?? (await $.session.model().catch(orElse($, "reading the session's model", null)))
  await update($, model, current => modelNamed(current, known))
}

// The usage with the window the conversation compacts at, the one /context
// and the status line measure the fill against: smaller than the model's
// where an auto-compact window is set. Its summary is counted locally, a few
// milliseconds, and asks the API nothing.
const usageNow = ($: EngineInterface) =>
  $.session.usage({ breakdown: 'summary' }).catch(orElse($, "reading the session's usage", undefined))

// The fill of `context` in the window the conversation compacts at; the
// model's where the breakdown tells none, as before a session is bound.
const filledIn = (context: SessionContextUsage) =>
  fillOf(context.tokens, context.breakdown?.rawMaxTokens ?? context.window)

// The window and the prompt cache as the engine has them now, and what the
// session has cost. Until the first response of a resumed session the window
// has no fill, and at the start the one the resume told is kept; after a
// compaction none is right, and the call drops it.
const measure = async ($: EngineInterface, moment: 'start' | 'compaction') => {
  const usage = await usageNow($)

  if (usage !== undefined) {
    await update($, fill, current => fillAfter(current, filledIn(usage.context), moment === 'start'))
    await update($, cost, () => usage.cost?.usd ?? null)
    await update($, promptCache, kept => cacheTold(usage.promptCache, kept))
  }
}

let ticker: Timer | undefined

// The settings, the effort, the model and the window read again; the cache's
// time left counting down. Run by session.start, which every fresh load of
// this mod raises, a reload's too; a drawing before it shows the defaults, as
// drawing writes no state. A start that fails says why in the debug log.
const start = async ($: EngineInterface) => {
  try {
    await loadSettings($)

    const { effortLevel } = await $.settings
      .read()
      .catch(orElse($, "reading Claude Code's settings", { effortLevel: undefined }))
    await update($, model, current => effortStarted(current, effortLevel))
    await nameModel($)
    await measure($, 'start')
    // The cache's time left counts down against the clock: drawn again every so often.
    ticker?.cancel()
    ticker = $.clock.every(EVERY_MS, () => {
      $.ui.invalidate('ui.render')
    })
  } catch (failure) {
    orElse($, 'starting', undefined)(failure)
  }
}

// The panel away when it is up, back when it is not. A screen of the desktop
// app that places no panes leaves the panel open but undrawn, so the press
// would seem to do nothing and the next would close what nobody saw: there it
// is closed again and a toast says why.
const togglePane = async ($: EngineInterface, surface: RenderSurface) => {
  if ((await $.ui.panes()).some(pane => pane.id === PANE)) {
    await $.ui.close({ id: PANE })

    return
  }

  const opened = await $.ui.open({ id: PANE, title: TEXT.title })

  if (surface === 'desktop' && !opened.isPlaced) {
    await $.ui.close({ id: PANE })
    $.ui.toast(TEXT.cannotOpen(opened.reason))
  }
}

// Compacts as `/compact` does, between turns; while one runs it cannot, and a
// hook that vetoes it leaves the window as it was.
const compact = async ($: EngineInterface) => {
  const done = await $.session.compact().catch(orElse($, 'compacting', undefined))

  if (done === undefined) {
    $.ui.toast(TEXT.cannotCompact)

    return
  }

  if (done.skip !== undefined) {
    $.ui.toast(TEXT.compactVetoed(done.skip))

    return
  }

  await measure($, 'compaction')
}

// The model or the effort switched as the person typing `/model opus` or
// `/effort low` would, so Claude Code keeps it as it does theirs. The choice
// closes at once: the command runs when the session is idle, which may be a
// turn away. The effort shown is the one asked for until a request tells.
const switchTo = async ($: EngineInterface, what: 'model' | 'effort', value: string) => {
  await update($, picker, () => null)

  try {
    await $.command.run({ command: what, args: value })

    if (what === 'effort') {
      await update($, model, current => ({ ...current, effort: value }))
    }
  } catch (failure) {
    $.ui.toast(TEXT.cannotSwitch(`/${what} ${value}`, reasonOf(failure)))
  }
}

// A bar of boxes, in the band's row: the share used as a thin line in its
// run's color, then what is left. It takes the room the row's text leaves, and
// below 4 columns it is hidden: an empty Box before it lets it wrap onto a
// second row, which its own Box clips.
const BAR_HEIGHT = 0.25

const barDrawn = (Box: Elements['Box'], color: string, { used, emptyColor }: Bar) => {
  const share = Math.min(Math.max(used, 0), 100)

  return (
    <Box
      key="bar"
      flexGrow={1}
      flexShrink={1}
      minWidth={0}
      height={1}
      flexWrap="wrap"
      overflow="hidden"
      alignItems="center"
    >
      <Box key="before" width={0} />
      <Box key="line" flexGrow={1} minWidth={4} height={1} marginLeft={1} alignItems="center">
        <Box key="used" flexGrow={share} height={BAR_HEIGHT} backgroundColor={color} />
        <Box key="left" flexGrow={100 - share} height={BAR_HEIGHT} backgroundColor={emptyColor} />
      </Box>
    </Box>
  )
}

// The parts joined by a dim dot, the model and the effort first, each one a
// click that offers the others; once the window is full enough, the button
// that compacts it, on a block of its color (a Button takes no color of its
// own); and the ⚙ that opens the settings, which stays when no part is shown.
// In the desktop app it is set in the monospaced font, as the terminal draws
// it; the app pads each button, so there no gap or blank is added beside one;
// and it keeps to one row, where the terminal cuts it: the context's bar is of
// boxes and takes the room the text leaves, and hides where it leaves too
// little; the text is never hidden, and only past the band's edge is it
// clipped.
const drawn = async (
  $: EngineInterface,
  { Box, Button, Text }: Pick<Elements, 'Box' | 'Button' | 'Text'>,
  surface: RenderSurface,
) => {
  const isDesktop = surface === 'desktop'
  const s = await read($, settings)
  const window = await read($, fill)
  const cacheNow = { cache: await read($, promptCache), miss: await read($, miss), now: await $.clock.now() }
  const parts = runsOf(s, window, cacheNow, await read($, speed), await read($, cost), isDesktop ? 'boxes' : 'glyphs')
  const full = compactShare(s, window)
  const shown = await read($, model)
  const choosing = await read($, picker)
  // The options as exclusive buttons: the current one a pill, the others dim to press.
  const choices = (what: 'model' | 'effort', label: string, values: string[], current: string | undefined) => (
    <Box key={`bar-context-${what}`} flexDirection="row" columnGap={isDesktop ? 0 : 1}>
      <Text dimColor>{label}</Text>
      {values.map(value =>
        value === current ? (
          <Text key={`pick-${what}-${value}`} weight="semibold" inverse>{` ${value} `}</Text>
        ) : (
          <Button
            key={`pick-${what}-${value}`}
            plain
            dimColor
            label={value}
            onPress={() => void switchTo($, what, value)}
          />
        ),
      )}
      <Button
        key="bar-context-pick-close"
        plain
        dimColor
        label="✕"
        onPress={() => void update($, picker, () => null)}
      />
    </Box>
  )
  const click = (what: 'model' | 'effort', text: string, color: string) => (
    <Button key={`bar-context-${what}`} plain onPress={() => void update($, picker, current => toggled(current, what))}>
      <Text color={color}>{text}</Text>
    </Button>
  )
  const picks = clickable(s, shown).map(({ what, text, color }) =>
    choosing !== what
      ? click(what, text, color)
      : what === 'model'
        ? choices('model', TEXT.pickModel, MODELS, aliasOf(text))
        : choices('effort', TEXT.pickEffort, EFFORTS, text),
  )
  const named = picks.flatMap((part, at) => (at > 0 && !isDesktop ? [<Text key="blank"> </Text>, part] : [part]))
  const texts = (runs: Run[], at: number | string) =>
    runs.map((run, i) => (
      <Text key={`${at}.${i}`} color={run.color} weight={run.isBold ? 'semibold' : undefined}>
        {run.text}
      </Text>
    ))
  const dot = (at: number) =>
    at > 0 || named.length > 0
      ? [
          <Text key={`sep.${at}`} dimColor>
            {' · '}
          </Text>,
        ]
      : []
  // In the desktop app each part keeps its text's width round its bar, which
  // takes the room the row leaves.
  const ofBoxes = (runs: Run[], at: number) => {
    const where = runs.findIndex(run => run.bar !== undefined)
    const barRun = runs[where]
    const after = where < 0 ? [] : runs.slice(where + 1)

    return (
      <Box key={`part.${at}`} flexGrow={where < 0 ? 0 : 1} flexShrink={where < 0 ? 0 : 1} alignItems="center">
        <Box flexShrink={0}>
          {dot(at)}
          {texts(where < 0 ? runs : runs.slice(0, where), at)}
        </Box>
        {barRun?.bar !== undefined && barDrawn(Box, barRun.color, barRun.bar)}
        {after.length > 0 && <Box flexShrink={0}>{texts(after, `${at}.after`)}</Box>}
      </Box>
    )
  }

  return (
    <Box flexDirection="row" gap={isDesktop ? 0 : 1} mono={isDesktop || undefined}>
      {(named.length > 0 || parts.length > 0) && (
        <Box flexShrink={1} flexGrow={isDesktop ? 1 : undefined} minWidth={isDesktop ? 0 : undefined}>
          {named.length > 0 && <Box flexShrink={0}>{named}</Box>}
          {parts.length > 0 &&
            (isDesktop ? (
              <Box flexGrow={1} flexShrink={1} minWidth={0} overflow="hidden" alignItems="center">
                {parts.map(ofBoxes)}
              </Box>
            ) : (
              <Box flexShrink={1}>
                <Text wrap="truncate-end">{parts.flatMap((runs, at) => [...dot(at), ...texts(runs, at)])}</Text>
              </Box>
            ))}
        </Box>
      )}
      {full !== null && (
        <Box flexShrink={0} backgroundColor={s.compactColor}>
          <Text color="#ffffff" weight="semibold">
            {' ⚠ '}
          </Text>
          <Button key="compact" plain label={`${s.compactLabel} ${full}%`} onPress={() => void compact($)} />
          <Text> </Text>
        </Box>
      )}
      <Box flexShrink={0}>
        <Button key="bar-context-settings" plain dimColor label="⚙" onPress={press => togglePane($, press.surface)} />
      </Box>
    </Box>
  )
}

export const register: Register = on => {
  on('session.start', async ($, e, next) => {
    await start($)

    return next(e)
  })

  // A measurement with no fill keeps the one a resume told until a response
  // reports one: what starts a conversation over drops it (classic.SessionStart).
  // The cost is the ledger's total, which the measurement carries as it grows,
  // and the prompt cache moves with each request.
  on('session.measure', async ($, e, next) => {
    // The measurement tells the model's window; the usage, the one it compacts at.
    const compactsAt = (await usageNow($))?.context.breakdown?.rawMaxTokens

    await update($, fill, current => fillAfter(current, fillOf(e.context.tokens, compactsAt ?? e.context.window), true))
    await update($, cost, () => e.cost?.usd ?? null)
    await update($, promptCache, kept => cacheTold(e.promptCache, kept))

    return next(e)
  })

  // The model switched to, as the switch tells it: the session may not have it yet.
  on('classic.PostModelSwitch', async ($, e, next) => {
    const done = await next(e)
    await nameModel($, e.to_model)

    return done
  }).catch(($, e, next) => next(e))

  // A conversation that starts, or starts over, has no cache to lose yet. One
  // resumed has the cache its last response left, which Claude Code tells of.
  on('classic.SessionStart', async ($, e, next) => {
    const isResumed = isResume(e.source)
    const left = isResumed
      ? resumed(await $.clock.now(), {
          secondsAgo: e.seconds_since_last_response,
          isExpired: e.prompt_cache_likely_expired === true,
          tokens: e.context_tokens ?? null,
        })
      : null

    await update($, promptCache, () => left)
    // A miss of the conversation before is no news of this one.
    await update($, miss, () => null)

    // The window's fill: the one the resumed conversation's last response
    // left, until a response of this session reports it; none for one that
    // starts, or starts over.
    const window =
      (await read($, fill))?.window ?? (await usageNow($).then(usage => usage && filledIn(usage.context).window))
    const tokens = isResumed ? e.context_tokens : undefined

    await update($, fill, current => fillAtStart(current, tokens, window))

    return next(e)
  }).catch(($, e, next) => next(e))

  // After each request of the main conversation the engine tells the cache as
  // the response left it, and the likely causes of its last miss; a subagent's
  // cache is its own. The request's output over the time it took is the
  // speed, and its model and effort the ones shown.
  on('turn.step', async function* ($, e, next) {
    if (e.agentId !== undefined) {
      return yield* next(e)
    }

    const sentAt = await $.clock.now()
    const before = await read($, promptCache)

    await update($, model, current => modelAsked(current, e.model, e.effort))

    const response = yield* next(e)
    const answeredAt = await $.clock.now()
    const usage = response.usage ?? {}
    const output_tokens = response.usage?.output_tokens ?? 0
    const ms = answeredAt - sentAt

    if (isTimed(output_tokens, ms)) {
      await update($, speed, sum => speedAfter(sum, output_tokens, ms))
    }

    const told = (await $.session.usage().catch(orElse($, "reading the session's usage", undefined)))?.promptCache

    await update($, promptCache, kept => cacheTold(told, kept))

    if (isMiss(before, usage)) {
      await update($, miss, () => ({ at: answeredAt, causes: told?.lastMissCauses ?? [] }))
    }

    return response
  })

  on('ui.render', { component: 'SessionMode' }, async ($, e, next) => {
    const beneath = await next(e)

    return e.surface === 'desktop' ? beneath : placed(beneath, await drawn($, $.ui.resolve(e), e.surface))
  })

  // The band holds a row for each mod, which core stacks: what is drawn beneath
  // this one (core's own) stays, after the warning and on the row below where
  // both do not fit. The desktop app's footer is one short line that hides
  // what does not fit: there the row is in the band too, with the warning, in
  // the row of every mod that shares it, and the list leaves one of those rows
  // (hooks/band.ts).
  on('ui.render', { component: 'AbovePrompt', plugin: '*' }, async ($, e, next) => {
    const beneath = await next(e)
    const isShared = e.surface === 'desktop' && !e.props.hasSurvey

    if (isShared ? !laysIn('bar-context', e.plugin, beneath) : e.plugin !== 'bar-context') {
      return beneath
    }

    const cold = coldOf(await read($, promptCache), await $.clock.now())
    const s = await read($, settings)
    const found = warningShown(e.props, cold, s)
    const { Box, Text } = $.ui.resolve(e)
    const warned =
      found === null ? (
        beneath
      ) : (
        <Box flexWrap="wrap" columnGap={2}>
          <Text color={s.warningColor}>
            {TEXT.cacheExpired}
            {found.tokens !== null && TEXT.cacheRefill(short(found.tokens))}
          </Text>
          {beneath}
        </Box>
      )

    return isShared
      ? marked('bar-context', placed(warned, await drawn($, $.ui.resolve(e), e.surface), BAND_ROW))
      : warned
  })

  on('ui.render', { component: 'AbovePromptList' }, async ($, e, next) =>
    e.surface === 'desktop' ? next({ ...e, props: { ...e.props, rows: banded(e.props.rows) } }) : next(e),
  )

  on('ui.render', { component: 'Pane', requestId: PANE }, async ($, e) => {
    const { Box, Button, Input, Text } = $.ui.resolve(e)
    const s = await read($, settings)
    const o = await read($, origin)
    // No surface draws a native checkbox. As in the companion's pane: a switch
    // on a full square, one off an empty square, dim.
    const check = (key: string, label: string, isChecked: boolean, toggle: () => void) => (
      <Button key={key} plain dimColor={!isChecked} onPress={toggle}>
        {isChecked ? '■' : '□'} {label}
      </Button>
    )
    // The terminal draws a field as bare text: a ground of its own marks it, its label beside.
    const field = (key: string, label: string, input: JSX.Element) => (
      <Box key={`field-${key}`} flexDirection="row" gap={1}>
        <Text>{label}</Text>
        <Box backgroundColor={e.surface === 'terminal' ? 'subtle' : undefined}>{input}</Box>
      </Box>
    )
    const heading = (text: string) => <Text weight="semibold">{text}</Text>
    // `refusal` says what is wrong with a text the field cannot hold, nothing for one it can.
    const words = (key: Words, label: string, refusal: (text: string) => string | undefined) =>
      field(
        key,
        label,
        <Input
          key={key}
          value={s[key]}
          onSubmit={value => {
            const { text, refused } = entered(value, refusal)

            if (refused !== undefined) {
              $.ui.toast(refused)

              return
            }

            void change($, { [key]: text })
          }}
        />,
      )
    const count = ([key, label, min, max]: (typeof COUNTS)[number]) =>
      field(
        key,
        label,
        <Input
          key={key}
          value={String(s[key])}
          onSubmit={value => {
            const n = countOf(value, min, max)

            if (n === undefined) {
              $.ui.toast(TEXT.badCount(min, max))

              return
            }

            void change($, { [key]: n })
          }}
        />,
      )

    return (
      <Box flexDirection="column" paddingTop={1} rowGap={1}>
        <Box flexDirection="column">
          <Text>
            {TEXT.sources[o.source]}
            {o.isChanged && <Text color="warning">{TEXT.unsaved}</Text>}
          </Text>
          {o.hasProject && o.source !== 'project' && <Text dimColor>{TEXT.projectHasOwn}</Text>}
          <Text dimColor>{TEXT.scope}</Text>
        </Box>
        <Box flexDirection="column">
          {heading(TEXT.parts)}
          {PARTS.map(([key, label]) => check(key, label, s[key], () => void change($, { [key]: !s[key] })))}
        </Box>
        <Box flexDirection="column">
          {heading(TEXT.labels)}
          {LABELS.map(([key, label]) => words(key, label, labelProblem))}
        </Box>
        <Box flexDirection="column">
          {heading(TEXT.colors)}
          <Text dimColor>{TEXT.colorsNote}</Text>
          {COLORS.map(([key, label]) => (
            <Box key={`swatch.${key}`} flexDirection="row" gap={1}>
              <Text color={s[key]}>■</Text>
              {words(key, label, colorProblem)}
            </Box>
          ))}
        </Box>
        <Box flexDirection="column">
          {heading(TEXT.thresholds)}
          {COUNTS.map(count)}
        </Box>
        <Box flexDirection="row" flexWrap="wrap" columnGap={2}>
          <Button
            key="save-project"
            variant={o.isChanged ? 'primary' : 'secondary'}
            label={TEXT.saveProject}
            onPress={() => void save($, 'project')}
          />
          <Button
            key="save-global"
            variant="secondary"
            label={TEXT.saveGlobal}
            onPress={() => void save($, 'global')}
          />
          {o.hasProject && (
            <Button
              key="forget-project"
              variant="secondary"
              label={TEXT.forgetProject}
              onPress={() => void forgetProject($)}
            />
          )}
          <Button key="reset" variant="secondary" label={TEXT.reset} onPress={() => void change($, DEFAULTS)} />
        </Box>
      </Box>
    )
  })
}
