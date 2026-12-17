import { expect, mock, test } from 'claude-code/testing'
import type { Engine } from 'claude-code/testing'
import type { On, SessionRateLimit } from 'claude-code'

const START = { cwd: '/tmp', surface: 'terminal', isInteractive: true } as const
const RUN = {
  command: 'pet',
  origin: { kind: 'composer' },
  presentation: { isFullscreen: false, columns: 120 },
} as const
const RAN = { exitCode: 0, stdout: '', stderr: '', isStdoutTruncated: false, isStderrTruncated: false }
// 22-10-2026 08:07 UTC.
const NOW = Date.parse('2026-10-22T08:07:00Z')
const FOLDER = '/Users/me/Library/Application Support/claude-pet'
const OPENERS = `${FOLDER}/openers.json`
const SESSION: SessionRateLimit = { kind: 'five_hour', percentUsed: 2, resetsAt: '2026-10-22T12:00:00Z' }
const WEEK: SessionRateLimit = { kind: 'seven_day', percentUsed: 19.4, resetsAt: '2026-10-23T15:00:00Z' }
const fable = (percent: number) => ({
  kind: 'weekly_scoped',
  percent,
  resets_at: '2026-10-23T15:00:00+00:00',
  scope: { model: { display_name: 'Fable' } },
})
const FABLE = { kind: 'model', name: 'Fable', resetsAt: '2026-10-23T15:00:00+00:00' }

// The engine beneath the mod and the launcher (app/launch.sh) it runs: what the
// launcher was asked, and how it answers; what the limits are read from (the
// engine's windows and the account's usage endpoint), and the files they are left
// in for the app. Every session reads the limits unawaited as it starts, so a test
// that starts one settles the clock before it ends.
const world = (on: On) => {
  const it = {
    /** What followed `sh` in each run of the launcher. */
    runs: [] as string[],
    /** The time the launcher was given to run, in each run. */
    timeouts: [] as (number | undefined)[],
    /** The names the command was registered under. */
    registered: [] as string[],
    logged: [] as string[],
    ran: RAN,
    /** Why the launcher may not be run at all, when something refuses it. */
    refusal: null as string | null,
    /** Why the command may not be registered, when something refuses it. */
    registerRefusal: null as string | null,
    clock: mock.clock(on, { now: NOW }),
    /** The windows the engine has measured. */
    windows: [SESSION, WEEK],
    /** The usage endpoint's answer: its status and its limits. */
    endpoint: { status: 200, limits: [fable(7)] },
    /** The times the usage endpoint was read. */
    fetches: 0,
    /** Each file as last moved into place, parsed, by its path. */
    files: {} as Record<string, unknown>,
    /** Why a file cannot be written, when something refuses it. */
    writeRefusal: null as string | null,
    /** The home folder, none where HOME is not set. */
    home: '/Users/me' as string | undefined,
    /** Each move of a file into place: from where, to where. */
    moves: [] as string[][],
    /** Why the session's usage cannot be read, when something refuses it. */
    usageRefusal: null as string | null,
    /** When each file was last moved into place, by this session or another, by its path. */
    mtimes: {} as Record<string, number>,
    /** Why a file's age cannot be read, when something refuses it. */
    statRefusal: null as string | null,
    /** The times a file's age was read. */
    looks: 0,
    /** What the file of the folders that open the pet holds; null while there is none. */
    openers: null as string | null,
  }
  /** What was written, by its path, before it was moved into place. */
  const written: Record<string, string> = {}

  on('session.start', (_, e) => ({ cwd: e.cwd }))
  on('command.register', (_, e) => {
    it.registered.push(e.name)

    return it.registerRefusal === null ? { value: { command: e.name } } : { deny: it.registerRefusal }
  })
  on('ui.log', (_, e) => {
    it.logged.push(e.text)

    return { value: undefined }
  })
  on('process.run', (_, e) => {
    it.runs.push(e.argv.slice(1).join(' '))
    it.timeouts.push(e.init?.timeoutMs)

    return it.refusal === null ? { value: it.ran } : { deny: it.refusal }
  })
  on('env.get', (_, e) => ({ value: e.name === 'HOME' ? it.home : undefined }))
  on('session.id', () => ({ value: 'abc' }))
  on('session.usage', () =>
    it.usageRefusal === null
      ? { value: { startedAt: NOW, context: { window: 200_000 }, rateLimits: it.windows } }
      : { deny: it.usageRefusal },
  )
  on('session.measure', (_, e) => ({ context: e.context, rateLimits: e.rateLimits, changed: e.changed }))
  on('session.authorize', () => ({ value: { handle: 'handle', kind: 'bearer' } }))
  on('http.fetch', () => {
    it.fetches++

    return {
      value: {
        status: it.endpoint.status,
        ok: it.endpoint.status === 200,
        headers: {},
        text: JSON.stringify({ limits: it.endpoint.limits }),
      },
    }
  })
  on('fs.write', (_, e) => {
    if (it.writeRefusal !== null) return { deny: it.writeRefusal }
    written[e.path] = e.text

    return { value: undefined }
  })
  on('fs.rename', (_, e) => {
    it.moves.push([e.from, e.to])
    it.files[e.to] = JSON.parse(written[e.from] ?? 'null')
    it.mtimes[e.to] = it.clock.now()

    return { value: undefined }
  })
  on('fs.exists', (_, e) => ({ value: e.path === OPENERS ? it.openers !== null : e.path in it.mtimes }))
  on('fs.read', () => (it.openers === null ? { deny: 'ENOENT' } : { value: it.openers }))
  on('fs.stat', (_, e) => {
    const mtimeMs = it.mtimes[e.path]

    it.looks++
    if (it.statRefusal !== null) return { deny: it.statRefusal }
    if (mtimeMs === undefined) return { deny: 'ENOENT' }

    return { value: { kind: 'file', size: 1, mtimeMs, isLink: false } }
  })

  return it
}

test('an interactive session starts the pet, a headless one does not', async ($, on) => {
  const it = world(on)

  await $.session.start({ ...START, surface: null, isInteractive: false })
  expect(it.runs).toEqual([])

  await $.session.start(START)
  expect(it.runs).toHaveLength(1)
  expect(it.runs[0]).toMatch(/\/app\/launch\.sh start$/)
  expect(it.logged).toEqual([])
  await it.clock.settle()
})

test('a headless session starts the pet where Ajustes ask for it, by its folder', async ($, on) => {
  const it = world(on)
  const headless = { ...START, surface: null, isInteractive: false }

  it.openers = '["/work/bots"]'
  await $.session.start(headless)
  await it.clock.settle()
  expect(it.runs).toEqual([])

  await $.session.start({ ...headless, cwd: '/work/bots/nemo' })
  await it.clock.settle()
  expect(it.runs).toHaveLength(1)
  expect(it.runs[0]).toMatch(/\/app\/launch\.sh start$/)
})

test('a file of those folders that cannot be read is said in the debug log, and opens nothing', async ($, on) => {
  const it = world(on)

  it.openers = '["/work'
  await $.session.start({ ...START, surface: null, isInteractive: false, cwd: '/work' })
  await it.clock.settle()
  expect(it.runs).toEqual([])
  expect(it.logged).toHaveLength(1)
  expect(it.logged[0]).toMatch(/^reading which folders open the pet failed: /)
})

test('the session registers /pet, and the launcher has time to compile the pet', async ($, on) => {
  const it = world(on)

  await $.session.start(START)
  await $.command.run({ ...RUN, args: '' })
  expect(it.registered).toEqual(['pet'])
  expect(it.timeouts).toEqual([180_000, 180_000])
  await it.clock.settle()
})

test('a command that cannot be registered says so, and the pet still opens', async ($, on) => {
  const it = world(on)

  it.registerRefusal = 'no commands here'
  await $.session.start(START)
  expect(it.logged).toHaveLength(1)
  expect(it.logged[0]).toMatch(/^pet: no pudo registrarse \/pet: .*no commands here/)
  expect(it.runs).toHaveLength(1)
  expect(it.runs[0]).toMatch(/\/app\/launch\.sh start$/)
  await it.clock.settle()
})

test('a pet that fails to open as the session starts is said in the transcript', async ($, on) => {
  const it = world(on)

  it.ran = { ...RAN, exitCode: 1, stderr: 'swiftc: command not found\n' }
  await $.session.start(START)
  expect(it.logged).toEqual(['pet: no pudo abrirse: swiftc: command not found'])

  it.refusal = 'no shell here'
  await $.session.start(START)
  expect(it.logged[1]).toContain('pet: no pudo abrirse: ')
  expect(it.logged[1]).toContain('no shell here')
  await it.clock.settle()
})

test('/pet opens the pet and /pet salir closes it', async ($, on) => {
  const it = world(on)

  await $.session.start({ ...START, isInteractive: false })

  expect((await $.command.run({ ...RUN, args: '' })).text).toBe('Mascota en el escritorio.')
  expect((await $.command.run({ ...RUN, args: ' salir ' })).text).toBe('Mascota cerrada.')
  expect(it.runs.map(run => run.split(' ').at(-1))).toEqual(['open', 'quit'])
  await it.clock.settle()
})

test('a pet that fails to open or to close says why', async ($, on) => {
  const it = world(on)

  it.ran = { ...RAN, exitCode: 1, stderr: 'swiftc: command not found\n' }
  await $.session.start({ ...START, isInteractive: false })

  expect((await $.command.run({ ...RUN, args: '' })).text).toBe('La mascota no pudo abrirse: swiftc: command not found')
  expect((await $.command.run({ ...RUN, args: 'salir' })).text).toBe(
    'La mascota no pudo cerrarse: swiftc: command not found',
  )

  // A launcher that may not run at all.
  it.refusal = 'no shell here'
  expect((await $.command.run({ ...RUN, args: '' })).text).toMatch(/^La mascota no pudo abrirse: .*no shell here/)
  await it.clock.settle()
})

const measure = ($: Engine, rateLimits: SessionRateLimit[]) =>
  $.session.measure({ context: { window: 200_000 }, rateLimits, changed: ['rateLimits'] })

test('an interactive session leaves its windows and the models in the folder the pet app reads', async ($, on) => {
  const it = world(on)

  await $.session.start(START)
  await it.clock.settle()
  expect(it.files).toEqual({
    [`${FOLDER}/limits.json`]: [SESSION, WEEK],
    [`${FOLDER}/model-limits.json`]: [{ ...FABLE, percentUsed: 7 }],
  })
  // Each written beside first, by the session's id, so the app never reads one half written.
  expect(it.moves).toContainEqual([`${FOLDER}/limits.json.abc`, `${FOLDER}/limits.json`])
  expect(it.moves).toContainEqual([`${FOLDER}/model-limits.json.abc`, `${FOLDER}/model-limits.json`])
  expect(it.logged).toEqual([])
})

test('a headless session leaves its limits too, and does not start the pet', async ($, on) => {
  const it = world(on)

  await $.session.start({ ...START, surface: null, isInteractive: false })
  await it.clock.settle()
  expect(it.files).toEqual({
    [`${FOLDER}/limits.json`]: [SESSION, WEEK],
    [`${FOLDER}/model-limits.json`]: [{ ...FABLE, percentUsed: 7 }],
  })

  await measure($, [{ ...SESSION, percentUsed: 9 }, WEEK])
  expect(it.files[`${FOLDER}/limits.json`]).toEqual([{ ...SESSION, percentUsed: 9 }, WEEK])
  expect(it.runs).toEqual([])
  expect(it.logged).toEqual([])
})

test('a read of the endpoint by another session within the minute is this one’s wait too', async ($, on) => {
  const it = world(on)

  it.mtimes[`${FOLDER}/model-limits.json`] = NOW - 40_000
  await $.session.start(START)
  await it.clock.settle()
  expect(it.fetches).toBe(0)

  // The models are read once the minute since that other read is over.
  await it.clock.advance(20_000)
  expect(it.fetches).toBe(1)
  expect(it.files[`${FOLDER}/model-limits.json`]).toEqual([{ ...FABLE, percentUsed: 7 }])
})

test('a read made by another session while this one waits is the read it waited for', async ($, on) => {
  const it = world(on)

  it.mtimes[`${FOLDER}/model-limits.json`] = NOW - 40_000
  await $.session.start(START)
  await it.clock.advance(10_000)
  it.mtimes[`${FOLDER}/model-limits.json`] = NOW + 10_000
  await it.clock.advance(120_000)
  expect(it.fetches).toBe(0)
})

test('a models file whose age cannot be read says so in the debug log, and the endpoint is still read', async ($, on) => {
  const it = world(on)

  it.mtimes[`${FOLDER}/model-limits.json`] = NOW - 40_000
  it.statRefusal = 'no look here'
  await $.session.start(START)
  await it.clock.settle()
  expect(it.fetches).toBe(1)
  expect(it.logged).toHaveLength(1)
  expect(it.logged[0]).toMatch(/^reading when the models were last read failed: .*no look here/)
})

test('a new measure rewrites the windows, and the models a minute after their last read', async ($, on) => {
  const it = world(on)

  await $.session.start(START)
  await it.clock.settle()

  it.endpoint.limits = [fable(40)]
  await it.clock.advance(10_000)
  await measure($, [{ ...SESSION, percentUsed: 9 }, WEEK])
  await it.clock.settle()
  expect(it.files[`${FOLDER}/limits.json`]).toEqual([{ ...SESSION, percentUsed: 9 }, WEEK])
  expect(it.files[`${FOLDER}/model-limits.json`]).toEqual([{ ...FABLE, percentUsed: 7 }])

  // Another measure while the read waits is that same read: one wait, which looks at the file's age once as it ends.
  await it.clock.advance(10_000)
  await measure($, [{ ...SESSION, percentUsed: 10 }, WEEK])
  await it.clock.settle()
  const looks = it.looks

  await it.clock.advance(40_000)
  expect(it.files[`${FOLDER}/model-limits.json`]).toEqual([{ ...FABLE, percentUsed: 40 }])
  expect(it.fetches).toBe(2)
  expect(it.looks - looks).toBe(1)
  await it.clock.advance(60_000)
  expect(it.fetches).toBe(2)
})

test('a session with no windows measured yet leaves the last ones written', async ($, on) => {
  const it = world(on)

  it.windows = []
  await $.session.start(START)
  await it.clock.settle()
  expect(Object.keys(it.files)).toEqual([`${FOLDER}/model-limits.json`])
})

test('an endpoint that refuses, or a file that cannot be written, is said in the debug log', async ($, on) => {
  const it = world(on)

  it.endpoint.status = 401
  await $.session.start(START)
  await it.clock.settle()
  expect(it.logged).toEqual(['reading the usage endpoint failed: status 401'])

  it.writeRefusal = 'read-only volume'
  await measure($, [SESSION])
  expect(it.logged[1]).toMatch(/^writing the limits failed: .*read-only volume/)
  expect(it.runs).toHaveLength(1)
})

test('a session with no home folder says so in the debug log, and writes nowhere', async ($, on) => {
  const it = world(on)

  it.home = undefined
  await $.session.start(START)
  await it.clock.settle()
  expect(it.files).toEqual({})
  expect(it.logged).toEqual([
    'reading when the models were last read failed: HOME is not set',
    'writing the limits failed: HOME is not set',
    'writing the limits failed: HOME is not set',
  ])
})

test('a session whose usage cannot be read says so in the debug log, and still leaves the models', async ($, on) => {
  const it = world(on)

  it.usageRefusal = 'no usage here'
  await $.session.start(START)
  await it.clock.settle()
  expect(Object.keys(it.files)).toEqual([`${FOLDER}/model-limits.json`])
  expect(it.logged).toHaveLength(1)
  expect(it.logged[0]).toMatch(/^reading the session's usage failed: .*no usage here/)
  expect(it.runs).toHaveLength(1)
})
