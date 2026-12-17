import type { EngineInterface, Register, Timer } from 'claude-code'

import { reasonOf } from './failure'
import { fetchWait, filesIn, modelsOf, windowsOf } from './limits'
import type { Limit } from './limits'
import { actionOf, answerTo, startFailure } from './launch'
import type { Action } from './launch'
import { openersIn, opens } from './openers'
import { TEXT } from './text'

// The pet is a native app of its own (the Swift in app/): it outlives the session
// that opened it and reads every session's state itself, so the mod opens and
// closes it, and leaves it the usage limits, which only the engine can read
// (see `leave`). The first run compiles it, hence the long timeout. A session
// starting only `start`s it, which leaves it closed when its person closed it
// (`quit`) and has not asked for it since (`open`).
const pet = ($: EngineInterface, action: Action) =>
  $.process.run(['/bin/sh', `${$.plugin.root}/app/launch.sh`, action], { timeoutMs: 180_000 })

const USAGE_URL = 'https://api.anthropic.com/api/oauth/usage'

// What fails while reading or leaving the limits goes to the debug log: the pet
// keeps the last ones it read, and the session goes on.
const logFailure = ($: EngineInterface, doing: string) => (failure: unknown) => {
  $.ui.log(`${doing} failed: ${reasonOf(failure)}`, { to: 'debug' })
}

const pathOf = async ($: EngineInterface, which: 'windows' | 'models') => {
  const home = await $.env.get('HOME')

  if (home === undefined) {
    throw new Error('HOME is not set')
  }

  return filesIn(home)[which]
}

// Written beside and moved into place, so the app never reads a file half written;
// the session's id keeps two sessions from writing the same one beside it.
const leave = async ($: EngineInterface, which: 'windows' | 'models', found: Limit[]) => {
  try {
    const path = await pathOf($, which)
    const beside = `${path}.${await $.session.id()}`

    await $.fs.write(beside, JSON.stringify(found))
    await $.fs.rename(beside, path)
  } catch (failure) {
    logFailure($, 'writing the limits')(failure)
  }
}

// Every session leaves the limits, whether it shows the pet or not: a headless one
// (`-p`, the SDK, a bot) spends them too.
let fetchedAt = -Infinity
// When the latest read was asked for. A read asked for too soon after the last one
// is made once that wait is over, so the last change of the windows is read too.
let askedAt = -Infinity
let trailing: Timer | undefined

// When any session last read the endpoint: each writes the models file after its
// read, so its age shares the minute's wait among every session running. One
// whose age cannot be read leaves this session to its own wait.
const lastReadAt = async ($: EngineInterface) => {
  try {
    const path = await pathOf($, 'models')

    return Math.max(fetchedAt, (await $.fs.exists(path)) ? (await $.fs.stat(path)).mtimeMs : -Infinity)
  } catch (failure) {
    logFailure($, 'reading when the models were last read')(failure)

    return fetchedAt
  }
}

const fetchModels = async ($: EngineInterface) => {
  askedAt = await $.clock.now()
  await readModels($)
}

// The engine holds the session's credential: off a subscription it has none, and
// the endpoint is not read.
const readModels = async ($: EngineInterface) => {
  const lastRead = await lastReadAt($)

  if (lastRead >= askedAt) {
    return
  }

  const now = await $.clock.now()
  const wait = fetchWait(now, lastRead)

  if (wait > 0) {
    trailing ??= $.clock.after(wait, () => {
      trailing = undefined
      void readModels($)
    })

    return
  }

  fetchedAt = now

  try {
    const auth = (await $.session.authorize())?.handle

    if (auth === undefined) {
      return
    }

    const { ok, status, text } = await $.http.fetch(USAGE_URL, {
      auth,
      headers: { 'anthropic-beta': 'oauth-2025-04-20' },
    })

    if (!ok) {
      throw new Error(`status ${status}`)
    }

    await leave($, 'models', modelsOf(text))
  } catch (failure) {
    logFailure($, 'reading the usage endpoint')(failure)
  }
}

// A session with no windows measured yet leaves those another one wrote.
const leaveWindows = async ($: EngineInterface, rateLimits: Parameters<typeof windowsOf>[0]) => {
  const found = windowsOf(rateLimits)

  if (found.length > 0) {
    await leave($, 'windows', found)
  }
}

// Starts the pet, unless its person closed it, and says why when it cannot.
const start = ($: EngineInterface) =>
  pet($, 'start').then(
    ran => {
      const failure = startFailure(ran)

      if (failure !== undefined) {
        $.ui.log(failure)
      }
    },
    (error: unknown) => {
      $.ui.log(TEXT.openFailedLog(String(error)))
    },
  )

// Whether the pet's Ajustes ask for a session in no terminal to open it, by its folder.
const isOpener = async ($: EngineInterface, cwd: string) => {
  try {
    const home = await $.env.get('HOME')
    const path = home === undefined ? undefined : openersIn(home)

    return path !== undefined && (await $.fs.exists(path)) && opens(await $.fs.read(path), cwd)
  } catch (failure) {
    logFailure($, 'reading which folders open the pet')(failure)

    return false
  }
}

export const register: Register = on => {
  on('session.start', async ($, e, next) => {
    // A command that cannot be registered says so, and does not keep the pet from opening.
    try {
      await $.command.register({
        name: 'pet',
        description: TEXT.description,
        argumentHint: TEXT.argumentHint,
      })
    } catch (error) {
      $.ui.log(TEXT.registerFailedLog(reasonOf(error)))
    }

    // Not awaited: the session waits neither for the limits nor for the pet to compile.
    void $.session
      .usage()
      .then(usage => leaveWindows($, usage.rateLimits), logFailure($, "reading the session's usage"))
    void fetchModels($)

    if (e.isInteractive) {
      void start($)
    } else {
      void isOpener($, e.cwd).then(opening => (opening ? start($) : undefined))
    }

    return next(e)
  })

  on('session.measure', async ($, e, next) => {
    if (e.changed.includes('rateLimits')) {
      await leaveWindows($, e.rateLimits)
      void fetchModels($)
    }

    return next(e)
  })

  on('command.run', { command: 'pet' }, async ($, e) => {
    const action = actionOf(e.args)
    // A launch that cannot run at all says why, as one that fails does.
    const ran = await pet($, action).catch((error: unknown) => ({ exitCode: 1, stderr: reasonOf(error) }))

    return { text: answerTo(action, ran) }
  })
}
