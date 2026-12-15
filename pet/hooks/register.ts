import type { EngineInterface, Register, Timer } from 'claude-code'

import { reasonOf } from './failure'
import { fetchWait, filesIn, modelsOf, windowsOf } from './limits'
import type { Limit } from './limits'
import { actionOf, answerTo, startFailure } from './launch'
import type { Action } from './launch'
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

// Written beside and moved into place, so the app never reads a file half written;
// the session's id keeps two sessions from writing the same one beside it.
const leave = async ($: EngineInterface, which: 'windows' | 'models', found: Limit[]) => {
  try {
    const home = await $.env.get('HOME')

    if (home === undefined) {
      throw new Error('HOME is not set')
    }

    const path = filesIn(home)[which]
    const beside = `${path}.${await $.session.id()}`

    await $.fs.write(beside, JSON.stringify(found))
    await $.fs.rename(beside, path)
  } catch (failure) {
    logFailure($, 'writing the limits')(failure)
  }
}

// Only a session that shows the pet leaves the limits it draws.
let isShown = false
let fetchedAt = -Infinity
// A read asked for too soon after the last one is made once that wait is over,
// so the last change of the windows is read too.
let trailing: Timer | undefined

// The engine holds the session's credential: off a subscription it has none, and
// the endpoint is not read.
const fetchModels = async ($: EngineInterface) => {
  const now = await $.clock.now()
  const wait = fetchWait(now, fetchedAt)

  if (wait > 0) {
    trailing ??= $.clock.after(wait, () => {
      trailing = undefined
      void fetchModels($)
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
    if (e.isInteractive) {
      isShown = true
      void $.session
        .usage()
        .then(usage => leaveWindows($, usage.rateLimits), logFailure($, "reading the session's usage"))
      void fetchModels($)
      void pet($, 'start').then(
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
    }

    return next(e)
  })

  on('session.measure', async ($, e, next) => {
    if (isShown && e.changed.includes('rateLimits')) {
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
