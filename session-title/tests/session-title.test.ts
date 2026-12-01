import { expect, mock, test } from 'claude-code/testing'
import type { Engine } from 'claude-code/testing'
import type { On } from 'claude-code'

const USAGE = { input_tokens: 1, output_tokens: 1, cache_creation_input_tokens: 0, cache_read_input_tokens: 0 }

// A session as the mod reads it, and the model that writes its titles; started
// with a person at the prompt unless `isInteractive` says it is a `-p` run.
const world = async (
  $: Engine,
  on: On,
  { stored = {}, isInteractive = true }: { stored?: Record<string, unknown>; isInteractive?: boolean } = {},
) => {
  const it = {
    name: 'project-87',
    nameSource: 'derived',
    reply: 'Comparar facturas de luz' as string | undefined,
    /** Why the model cannot be asked at all, as a hook that denies it says. */
    refusal: null as string | null,
    asked: [] as string[],
    // The title a settings hook gives at the same prompt, when one does.
    fromHook: undefined as string | undefined,
    /** What the metadata files of other live sessions, listed before this one's, hold. */
    others: [] as string[],
    /** Files of the sessions' folder that are not metadata, listed before this one's; each reads as this session's, named by the person. */
    strays: [] as string[],
    /** Whether the session's own metadata file exists, as one of a session not yet written would not. */
    hasMeta: true,
    /** The keys the mod wrote or deleted in the store, which is every session's. */
    touched: new Set<string>(),
  }
  const file = (name: string) => ({ name, kind: 'file' as const, size: 1, mtimeMs: 0, isLink: false })
  const mine = () => JSON.stringify({ sessionId: 'abc', name: it.name, nameSource: it.nameSource })

  mock.env(on, { HOME: '/home/me' })
  // The store is every session's: what the mod writes or deletes in it is recorded, by key.
  on('store.get', (_, e) => ({ value: stored[e.key] }))
  on('store.set', (_, e) => {
    it.touched.add(e.key)
    stored[e.key] = e.value

    return { value: undefined }
  })
  on('store.delete', (_, e) => {
    it.touched.add(e.key)
    Reflect.deleteProperty(stored, e.key)

    return { value: undefined }
  })
  on('fs.list', () => ({
    value: [
      ...it.others.map((_, i) => file(`other-${i}.json`)),
      ...it.strays.map(name => file(name)),
      ...(it.hasMeta ? [file('mine.json')] : []),
    ],
  }))
  on('fs.read', (_, e) => {
    const other = /other-(\d+)\.json$/.exec(e.path)

    if (it.strays.some(name => e.path.endsWith(`/${name}`))) {
      return { value: JSON.stringify({ sessionId: 'abc', name: 'by-the-person', nameSource: 'user' }) }
    }

    return { value: other === null ? mine() : (it.others[Number(other[1])] ?? '') }
  })
  on('model.complete', ($, e) => {
    it.asked.push(e.prompt)

    if (it.refusal !== null) {
      return { deny: it.refusal }
    }

    return {
      value:
        it.reply === undefined
          ? { isAnswered: false as const, reason: 'aborted' as const, usage: USAGE }
          : { isAnswered: true as const, text: it.reply, usage: USAGE },
    }
  })
  on('classic.SessionStart', () => ({}))
  on('classic.SessionEnd', () => ({}))
  on('classic.UserPromptSubmit', () => (it.fromHook === undefined ? {} : { sessionTitle: it.fromHook }))
  on('session.start', (_, e) => ({ cwd: e.cwd }))
  await $.session.start({ cwd: '/repo', surface: isInteractive ? 'terminal' : null, isInteractive })

  return it
}

test('titles from the person’s first prompt, and again from the first three', async ($, on) => {
  const it = await world($, on)
  const prompt = (text: string, source: 'user' | 'system' = 'user') =>
    $.classic.UserPromptSubmit({ prompt: text, source, session_id: 'abc', session_title: it.name })
  // What a title the mod gave leaves behind in the session's metadata.
  const titled = async (text: string) => {
    const title = (await prompt(text)).sessionTitle

    if (title !== undefined) {
      Object.assign(it, { name: title, nameSource: 'hook' })
    }

    return title
  }

  // Nothing to title from: a command, words too few, a prompt nobody typed.
  expect(await titled('/clear')).toBeUndefined()
  expect(await titled('sí')).toBeUndefined()
  expect((await prompt('a notification nobody typed, long enough', 'system')).sessionTitle).toBeUndefined()
  expect(it.asked).toEqual([])

  expect(await titled('[Image #1] compara   estas dos facturas de la luz')).toBe('Comparar facturas de luz')
  expect(it.asked).toEqual(['1. compara estas dos facturas de la luz'])

  // The second prompt changes nothing; the third titles it again, to stay.
  it.reply = 'Tarifas eléctricas: ¿cuál conviene?'
  expect(await titled('y ahora mira también la del gas')).toBeUndefined()
  expect(await titled('dime cuál de las tarifas me conviene')).toBe('Tarifas eléctricas: ¿cuál conviene?')
  expect(it.asked[1]).toBe(
    '1. compara estas dos facturas de la luz\n2. y ahora mira también la del gas\n3. dime cuál de las tarifas me conviene',
  )
  expect(await titled('un cuarto prompt que ya no cambia nada')).toBeUndefined()
  expect(it.asked).toHaveLength(2)

  // A new conversation is titled from its own prompts: a /clear leaves the
  // session the name it had, the one the mod gave.
  await $.classic.SessionEnd({ reason: 'clear', session_id: 'abc' })
  await $.classic.SessionStart({ source: 'clear', session_id: 'abc' })
  it.reply = 'Otro tema distinto'
  expect(await titled('empecemos con otra cosa distinta')).toBe('Otro tema distinto')
})

test('a session with nobody at the prompt, a `-p` run or the SDK, is not titled', async ($, on) => {
  const logged: string[] = []
  on('ui.log', (_, e) => (logged.push(e.text), { value: undefined }))
  const it = await world($, on, { isInteractive: false })
  const answer = await $.classic.UserPromptSubmit({
    prompt: 'Reply with: ok, and nothing else',
    session_id: 'abc',
    session_title: it.name,
  })

  expect(answer.sessionTitle).toBeUndefined()
  expect(it.asked).toEqual([])
  expect(logged).toEqual(['prompt left out: nobody is at the prompt'])
})

test('the same prompt said again, as Orca repeats a brief, counts once', async ($, on) => {
  const it = await world($, on)
  const prompt = (text: string) =>
    $.classic.UserPromptSubmit({ prompt: text, source: 'user', session_id: 'abc', session_title: it.name })

  expect((await prompt('compara estas dos facturas de la luz')).sessionTitle).toBe('Comparar facturas de luz')
  expect((await prompt('compara estas dos facturas de la luz')).sessionTitle).toBeUndefined()
  expect((await prompt('y ahora mira también la del gas')).sessionTitle).toBeUndefined()
  expect(it.asked).toHaveLength(1)

  expect((await prompt('dime cuál de las tarifas me conviene')).sessionTitle).toBe('Comparar facturas de luz')
  expect(it.asked[1]).toBe(
    '1. compara estas dos facturas de la luz\n2. y ahora mira también la del gas\n3. dime cuál de las tarifas me conviene',
  )
})

test('a prompt that starts with a path or a tag is titled; only a slash command, or what the engine wraps, is not', async ($, on) => {
  const it = await world($, on)
  const prompt = (text: string) =>
    $.classic.UserPromptSubmit({ prompt: text, source: 'user', session_id: 'abc', session_title: it.name })

  expect((await prompt('/compact keep the plan')).sessionTitle).toBeUndefined()
  expect((await prompt('/plugin:command with some arguments')).sessionTitle).toBeUndefined()
  expect((await prompt('<command-name>/clear</command-name> and more text')).sessionTitle).toBeUndefined()
  expect(it.asked).toEqual([])

  expect((await prompt('<div> no centra el texto en la página')).sessionTitle).toBe('Comparar facturas de luz')
  expect((await prompt('/Users/me/facturas/luz.csv no se importa bien')).sessionTitle).toBeUndefined()
  expect((await prompt('y el tercero, para que se vuelva a titular')).sessionTitle).toBe('Comparar facturas de luz')
  expect(it.asked).toEqual([
    '1. <div> no centra el texto en la página',
    '1. <div> no centra el texto en la página\n2. /Users/me/facturas/luz.csv no se importa bien\n3. y el tercero, para que se vuelva a titular',
  ])
})

test('what another session left in the store for its own /clear is neither taken nor deleted', async ($, on) => {
  // As a /clear in another session would leave it, under the key the mod once used.
  const it = await world($, on, { stored: { carried: 'someone-elses-title' } })
  const prompt = (text: string) =>
    $.classic.UserPromptSubmit({ prompt: text, source: 'user', session_id: 'abc', session_title: it.name })

  Object.assign(it, { name: 'someone-elses-title', nameSource: 'hook' })
  await $.classic.SessionEnd({ reason: 'clear', session_id: 'abc' })
  await $.classic.SessionStart({ source: 'clear', session_id: 'abc' })
  await $.classic.SessionStart({ source: 'startup', session_id: 'abc' })

  expect((await prompt('compara estas dos facturas de la luz')).sessionTitle).toBeUndefined()
  expect(it.asked).toEqual([])
  expect([...it.touched]).toEqual([])
})

test('another session’s metadata, half written or empty, does not stop the title', async ($, on) => {
  const it = await world($, on)

  it.others = ['', '{"sessionId": "x', 'null']

  const answer = await $.classic.UserPromptSubmit({
    prompt: 'compara estas dos facturas de la luz',
    source: 'user',
    session_id: 'abc',
    session_title: it.name,
  })

  expect(answer.sessionTitle).toBe('Comparar facturas de luz')
})

test('tries again at the next prompt when the model gave no title', async ($, on) => {
  const it = await world($, on)
  const prompt = (text: string) =>
    $.classic.UserPromptSubmit({ prompt: text, source: 'user', session_id: 'abc', session_title: it.name })

  it.reply = undefined
  expect((await prompt('compara estas dos facturas de la luz')).sessionTitle).toBeUndefined()

  it.reply = 'ABC-123'
  expect((await prompt('y ahora mira también la del gas')).sessionTitle).toBeUndefined()

  it.reply = 'Facturas de luz y gas'
  expect((await prompt('dime cuál de las tarifas me conviene')).sessionTitle).toBe('Facturas de luz y gas')
})

test('a model it cannot ask gives no title, says why in the debug log, and is asked again', async ($, on) => {
  const logged: { text: string; to: string }[] = []
  on('ui.log', (_, e) => (logged.push(e), { value: undefined }))
  const it = await world($, on)
  const prompt = (text: string) =>
    $.classic.UserPromptSubmit({ prompt: text, source: 'user', session_id: 'abc', session_title: it.name })

  it.refusal = 'blocked model'
  expect((await prompt('compara estas dos facturas de la luz')).sessionTitle).toBeUndefined()
  expect(logged).toEqual([
    { text: 'asking for a title failed: session-title: $.model.complete: blocked model', to: 'debug' },
  ])

  it.refusal = null
  expect((await prompt('y ahora mira también la del gas')).sessionTitle).toBe('Comparar facturas de luz')
})

test('a prompt left out, or a title not given, says why in the debug log', async ($, on) => {
  const logged: string[] = []
  on('ui.log', (_, e) => (logged.push(`${e.to}: ${e.text}`), { value: undefined }))
  const it = await world($, on)
  const prompt = (text: string) =>
    $.classic.UserPromptSubmit({ prompt: text, source: 'user', session_id: 'abc', session_title: it.name })

  await prompt('/clear')
  it.reply = undefined
  await prompt('compara estas dos facturas de la luz')
  await prompt('compara estas dos facturas de la luz')
  it.reply = 'ABC-1'
  await prompt('y ahora mira también la del gas')
  expect(logged).toEqual([
    'debug: prompt left out: a slash command',
    'debug: no title: the model gave none (aborted)',
    'debug: prompt left out: said before',
    'debug: no title: the reply "ABC-1" has no words or reads as a ticket',
  ])

  logged.length = 0
  it.fromHook = 'ABC-7'
  await prompt('dime cuál de las tarifas me conviene')
  expect(logged).toEqual(['debug: no title: another hook titled the session'])
})

test('a long session is titled again at its tenth and thirtieth prompts, from its first two and last five', async ($, on) => {
  const logged: string[] = []
  on('ui.log', (_, e) => (logged.push(e.text), { value: undefined }))
  const it = await world($, on)
  const said = (n: number) => `el prompt número ${n} de la sesión`
  const asked = (...at: number[]) => at.map(n => `${n}. ${said(n)}`).join('\n')
  const titles: (string | undefined)[] = []

  for (let n = 1; n <= 31; n++) {
    it.reply = `Título ${n}`

    const answer = await $.classic.UserPromptSubmit({
      prompt: said(n),
      source: 'user',
      session_id: 'abc',
      session_title: it.name,
    })

    titles.push(answer.sessionTitle)

    if (answer.sessionTitle !== undefined) {
      Object.assign(it, { name: answer.sessionTitle, nameSource: 'hook' })
    }
  }

  expect(titles.flatMap((title, at) => (title === undefined ? [] : [`${at + 1}: ${title}`]))).toEqual([
    '1: Título 1',
    '3: Título 3',
    '10: Título 10',
    '30: Título 30',
  ])
  expect(it.asked).toEqual([asked(1), asked(1, 2, 3), asked(1, 2, 6, 7, 8, 9, 10), asked(1, 2, 26, 27, 28, 29, 30)])
  expect(logged).toEqual(['prompt left out: the title is made to stay'])
})

test('a name not the mod’s to replace says so in the debug log', async ($, on) => {
  const logged: string[] = []
  on('ui.log', (_, e) => (logged.push(e.text), { value: undefined }))
  const it = await world($, on)

  Object.assign(it, { name: 'my-own-name', nameSource: 'user' })
  await $.classic.UserPromptSubmit({
    prompt: 'compara estas dos facturas de la luz',
    source: 'user',
    session_id: 'abc',
    session_title: it.name,
  })

  expect(logged).toEqual(["no title: the session's name is not the mod's to replace"])
})

test('never replaces a ticket, a name the person gave or another hook’s title', async ($, on) => {
  const it = await world($, on)
  // Each prompt its own, so none is left out as said before.
  const prompt = (title: string) =>
    $.classic.UserPromptSubmit({
      prompt: `compara estas dos facturas de la luz, en ${title}`,
      source: 'user',
      session_id: 'abc',
      session_title: title,
    })

  Object.assign(it, { name: 'ABC-22133', nameSource: 'hook' })
  expect((await prompt('ABC-22133')).sessionTitle).toBeUndefined()

  Object.assign(it, { name: 'my-own-name', nameSource: 'user' })
  expect((await prompt('my-own-name')).sessionTitle).toBeUndefined()

  Object.assign(it, { name: 'someone-elses-title', nameSource: 'hook' })
  expect((await prompt('someone-elses-title')).sessionTitle).toBeUndefined()
  expect(it.asked).toEqual([])
})

test('leaves the title another hook gives at the same prompt', async ($, on) => {
  const it = await world($, on)

  it.fromHook = 'ABC-7'

  const answer = await $.classic.UserPromptSubmit({
    prompt: 'empezamos con el ticket ABC-7 de hoy',
    source: 'user',
    session_id: 'abc',
    session_title: it.name,
  })

  expect(answer.sessionTitle).toBe('ABC-7')
  expect(it.asked).toEqual([])
})

test('asks the model for an excerpt of a long prompt, not all of it', async ($, on) => {
  const it = await world($, on)

  await $.classic.UserPromptSubmit({
    prompt: 'a'.repeat(500),
    source: 'user',
    session_id: 'abc',
    session_title: it.name,
  })

  expect(it.asked).toEqual([`1. ${'a'.repeat(400)}`])
})

test('does not title from what the engine echoes or injects', async ($, on) => {
  const it = await world($, on)
  const prompt = (text: string) =>
    $.classic.UserPromptSubmit({ prompt: text, source: 'user', session_id: 'abc', session_title: it.name })

  expect((await prompt('<system-reminder> some long reminder text')).sessionTitle).toBeUndefined()
  expect((await prompt('<task-notification> some long task text')).sessionTitle).toBeUndefined()
  expect((await prompt('<local-command-stdout> some long output')).sessionTitle).toBeUndefined()
  expect((await prompt('<bash-input> some long shell line here')).sessionTitle).toBeUndefined()
  expect(it.asked).toEqual([])
})

test('a title is a phrase from the reply’s first line, at most sixty characters, cut after a whole word', async ($, on) => {
  const it = await world($, on)
  const prompt = (text: string) =>
    $.classic.UserPromptSubmit({ prompt: text, source: 'user', session_id: 'abc', session_title: it.name })

  it.reply = '\n\n«comparar facturas.»\nuna segunda línea que no cuenta'
  expect((await prompt('compara estas dos facturas de la luz')).sessionTitle).toBe('Comparar facturas')

  // Six words of nine letters are fifty-nine characters; a seventh would pass sixty.
  it.reply = Array.from({ length: 10 }, () => 'abcdefghi').join(' ')
  expect((await prompt('y ahora mira también la del gas')).sessionTitle).toBeUndefined()
  expect((await prompt('dime cuál de las tarifas me conviene')).sessionTitle).toBe(
    ['Abcdefghi', ...Array.from({ length: 5 }, () => 'abcdefghi')].join(' '),
  )
})

test('a title that starts like a ticket but says more is given', async ($, on) => {
  const it = await world($, on)

  it.reply = 'ABC-12 arreglar facturas'

  const answer = await $.classic.UserPromptSubmit({
    prompt: 'compara estas dos facturas de la luz',
    source: 'user',
    session_id: 'abc',
    session_title: it.name,
  })

  expect(answer.sessionTitle).toBe('ABC-12 arreglar facturas')
})

test('a ticket name is never replaced, even one the session was born with', async ($, on) => {
  const it = await world($, on)

  Object.assign(it, { name: 'ABC-22133', nameSource: 'derived' })

  const answer = await $.classic.UserPromptSubmit({
    prompt: 'compara estas dos facturas de la luz',
    source: 'user',
    session_id: 'abc',
    session_title: 'ABC-22133',
  })

  expect(answer.sessionTitle).toBeUndefined()
  expect(it.asked).toEqual([])
})

test('only the session’s own metadata, in a file of metadata, says where its name came from', async ($, on) => {
  const it = await world($, on)
  const prompt = () =>
    $.classic.UserPromptSubmit({
      prompt: 'compara estas dos facturas de la luz',
      source: 'user',
      session_id: 'abc',
      session_title: it.name,
    })

  // Another live session, named by its person, listed before this one.
  it.others = [JSON.stringify({ sessionId: 'zzz', name: 'theirs', nameSource: 'user' })]
  expect((await prompt()).sessionTitle).toBe('Comparar facturas de luz')
})

test('a file of the sessions’ folder that is not metadata says nothing of the session', async ($, on) => {
  const it = await world($, on)

  it.strays = ['notes.txt']

  const answer = await $.classic.UserPromptSubmit({
    prompt: 'compara estas dos facturas de la luz',
    source: 'user',
    session_id: 'abc',
    session_title: it.name,
  })

  expect(answer.sessionTitle).toBe('Comparar facturas de luz')
})

test('with no metadata for the session, only a name it was born without is replaced', async ($, on) => {
  const it = await world($, on)
  const prompt = (text: string, title: string) =>
    $.classic.UserPromptSubmit({ prompt: text, source: 'user', session_id: 'abc', session_title: title })

  it.hasMeta = false
  expect((await prompt('compara estas dos facturas de la luz', 'a-name-someone-gave')).sessionTitle).toBeUndefined()
  expect(it.asked).toEqual([])
  expect((await prompt('y ahora mira también la del gas', '')).sessionTitle).toBe('Comparar facturas de luz')
})

test('a session that ends for another reason than a /clear does not carry its title over', async ($, on) => {
  const it = await world($, on)
  const prompt = (text: string) =>
    $.classic.UserPromptSubmit({ prompt: text, source: 'user', session_id: 'abc', session_title: it.name })

  expect((await prompt('compara estas dos facturas de la luz')).sessionTitle).toBe('Comparar facturas de luz')
  Object.assign(it, { name: 'Comparar facturas de luz', nameSource: 'hook' })

  await $.classic.SessionEnd({ reason: 'other', session_id: 'abc' })
  await $.classic.SessionStart({ source: 'clear', session_id: 'abc' })
  expect((await prompt('empecemos con otra cosa distinta')).sessionTitle).toBeUndefined()
  expect(it.asked).toHaveLength(1)
})

test('a title given before a /clear does not cross a later fresh start', async ($, on) => {
  const it = await world($, on)
  const prompt = (text: string) =>
    $.classic.UserPromptSubmit({ prompt: text, source: 'user', session_id: 'abc', session_title: it.name })

  expect((await prompt('compara estas dos facturas de la luz')).sessionTitle).toBe('Comparar facturas de luz')
  Object.assign(it, { name: 'Comparar facturas de luz', nameSource: 'hook' })

  await $.classic.SessionEnd({ reason: 'clear', session_id: 'abc' })
  await $.classic.SessionStart({ source: 'startup', session_id: 'abc' })
  expect((await prompt('empecemos con otra cosa distinta')).sessionTitle).toBeUndefined()
  expect(it.asked).toHaveLength(1)
})

test('a resumed session keeps the prompts it has said', async ($, on) => {
  const it = await world($, on)
  const prompt = (text: string) =>
    $.classic.UserPromptSubmit({ prompt: text, source: 'user', session_id: 'abc', session_title: it.name })

  expect((await prompt('compara estas dos facturas de la luz')).sessionTitle).toBe('Comparar facturas de luz')
  await $.classic.SessionStart({ source: 'resume', session_id: 'abc' })

  // The session is titled, so the second prompt asks for nothing.
  expect((await prompt('y ahora mira también la del gas')).sessionTitle).toBeUndefined()
  expect(it.asked).toHaveLength(1)
})

test('a session never titled by its third prompt is not titled by a fourth', async ($, on) => {
  const it = await world($, on)
  const prompt = (text: string) =>
    $.classic.UserPromptSubmit({ prompt: text, source: 'user', session_id: 'abc', session_title: it.name })

  it.reply = undefined
  await prompt('compara estas dos facturas de la luz')
  await prompt('y ahora mira también la del gas')
  await prompt('dime cuál de las tarifas me conviene')
  expect(it.asked).toHaveLength(3)

  it.reply = 'Facturas de luz y gas'
  expect((await prompt('un cuarto prompt que ya no cambia nada')).sessionTitle).toBeUndefined()
  expect(it.asked).toHaveLength(3)
})

// The values a conversation's title is made of, by key, as the mod names them.
const CONVERSATION = ['counted', 'given', 'isTitled', 'prompts']

test('every write of what the conversation holds keeps it with the conversation', async ($, on) => {
  const writes: { key: string; lasts: string | undefined }[] = []
  on('state.set', (_, e, next) => {
    writes.push({ key: e.key, lasts: e.lasts })

    return next(e)
  })
  const it = await world($, on)
  const prompt = (text: string) =>
    $.classic.UserPromptSubmit({ prompt: text, source: 'user', session_id: 'abc', session_title: it.name })

  await $.classic.SessionStart({ source: 'startup', session_id: 'abc' })
  await prompt('compara estas dos facturas de la luz')
  await $.classic.SessionEnd({ reason: 'clear', session_id: 'abc' })
  await $.classic.SessionStart({ source: 'clear', session_id: 'abc' })

  expect([...new Set(writes.map(write => write.key))].sort()).toEqual(CONVERSATION)
  expect(writes.filter(write => write.lasts !== 'transcript')).toEqual([])
})

/**
 * The mod's state held in memory, as a conversation's transcript would keep it. The test engine has no
 * transcript to resume, fork or rewind from, so a test does what the engine does for one: `bringBack`
 * starts a new process, or a rewound conversation, with the values a conversation kept.
 */
const keepState = (on: On) => {
  let held = new Map<string, { value: unknown; version: number; isKept: boolean }>()

  on('state.get', (_, e) => ({ value: { value: held.get(e.key)?.value, version: held.get(e.key)?.version ?? 0 } }))
  on('state.set', (_, e) => {
    const version = held.get(e.key)?.version ?? 0

    if (e.ifVersion !== undefined && e.ifVersion !== version) {
      return { value: { isSet: false as const, version } }
    }

    held.set(e.key, { value: e.value, version: version + 1, isKept: e.lasts === 'transcript' })

    return { value: { isSet: true as const, version: version + 1 } }
  })

  return {
    /** What the conversation keeps now: each value whose last write kept it. */
    kept: () => Object.fromEntries([...held].filter(([, one]) => one.isKept).map(([key, one]) => [key, one.value])),
    /** What a resume, a fork or a rewind brings back: only the values given, as a new write. */
    bringBack: (values: Record<string, unknown>) => {
      held = new Map(Object.entries(values).map(([key, value]) => [key, { value, version: 1, isKept: true }]))
    },
  }
}

// A titled conversation of two prompts, and what a resume, a fork or a rewind brings back of it.
const conversation = async ($: Engine, on: On) => {
  const state = keepState(on)
  const it = await world($, on)
  const prompt = async (text: string) => {
    const title = (
      await $.classic.UserPromptSubmit({ prompt: text, source: 'user', session_id: 'abc', session_title: it.name })
    ).sessionTitle

    if (title !== undefined) {
      Object.assign(it, { name: title, nameSource: 'hook' })
    }

    return title
  }

  expect(await prompt('compara estas dos facturas de la luz')).toBe('Comparar facturas de luz')

  const afterFirst = state.kept()

  expect(await prompt('y ahora mira también la del gas')).toBeUndefined()

  return { it, state, prompt, afterFirst }
}

const THIRD =
  '1. compara estas dos facturas de la luz\n2. y ahora mira también la del gas\n3. dime cuál de las tarifas me conviene'

for (const source of ['resume', 'fork'] as const) {
  test(`a conversation in a new process after a ${source} goes on counting, and knows its title is its own`, async ($, on) => {
    const { it, state, prompt } = await conversation($, on)

    state.bringBack(state.kept())
    await $.classic.SessionStart({ source, session_id: 'abc' })

    // Its third prompt, which titles it again: the model is shown all three, and it
    // replaces the name because the mod, which had given it, still knows so.
    it.reply = 'Tarifas eléctricas: ¿cuál conviene?'
    expect(await prompt('dime cuál de las tarifas me conviene')).toBe('Tarifas eléctricas: ¿cuál conviene?')
    expect(it.asked.at(-1)).toBe(THIRD)
  })
}

test('a conversation rewound goes on from the prompts it had then', async ($, on) => {
  const { it, state, prompt, afterFirst } = await conversation($, on)

  state.bringBack(afterFirst)
  it.reply = 'Tarifas eléctricas: ¿cuál conviene?'

  // The second prompt of the conversation now, which asks for nothing, and then its third.
  expect(await prompt('otro segundo prompt, el de ahora')).toBeUndefined()
  expect(await prompt('dime cuál de las tarifas me conviene')).toBe('Tarifas eléctricas: ¿cuál conviene?')
  expect(it.asked.at(-1)).toBe(
    '1. compara estas dos facturas de la luz\n2. otro segundo prompt, el de ahora\n3. dime cuál de las tarifas me conviene',
  )
})

test('what a conversation keeps is its prompts, its count, its title and whether it is titled', async ($, on) => {
  const { state } = await conversation($, on)

  expect(state.kept()).toEqual({
    prompts: ['compara estas dos facturas de la luz', 'y ahora mira también la del gas'],
    counted: 2,
    given: 'Comparar facturas de luz',
    isTitled: true,
  })
})

test('a /clear starts a conversation that has the title the last one gave, and keeps it', async ($, on) => {
  const { it, state, prompt } = await conversation($, on)

  await $.classic.SessionEnd({ reason: 'clear', session_id: 'abc' })
  await $.classic.SessionStart({ source: 'clear', session_id: 'abc' })

  expect(state.kept()).toEqual({ prompts: [], counted: 0, given: 'Comparar facturas de luz', isTitled: false })

  // Resumed later, it still knows the name is its own, and titles the new conversation.
  state.bringBack(state.kept())
  await $.classic.SessionStart({ source: 'resume', session_id: 'abc' })
  it.reply = 'Otro tema distinto'
  expect(await prompt('empecemos con otra cosa distinta')).toBe('Otro tema distinto')
})
