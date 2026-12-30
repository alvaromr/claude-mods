// Prints what Orca's sidebar draws its bots from, which Orca's CLI does not tell whole: each bot's chats, with
// whether each has a tab, asks something or has news; the chat each workspace goes under and its task; and the
// chats with an item in Needs you, which waits for the person until they answer it. It only reads. The pet runs
// it in Orca's Node (ELECTRON_RUN_AS_NODE) as `orca-sidebar.mjs <Orca's CLI folder>`, through the client Orca's
// own CLI uses; it ends in failure, saying why on a line, when Orca does not answer. What each part means to the
// pet is in OrcaSidebar.swift.
import { createRequire } from 'node:module'
import process from 'node:process'

const [cli] = process.argv.slice(2)
const require = createRequire(import.meta.url)
const { RuntimeClient } = require(`${cli}/runtime/client.js`)
const { getDefaultUserDataPath } = require(`${cli}/runtime/profile/metadata.js`)

// with no pairing code nor environment, the client asks this machine's Orca
const client = new RuntimeClient(getDefaultUserDataPath(), undefined, null, null)
const ask = async (method, params) => (await client.call(method, params)).result

const told = async ({ id, folderWorkspaceId, sidebarOrder, createdAt }) => {
  const [tree, needs] = await Promise.all([
    ask('bots.chatTree', { botId: id }),
    ask('bots.items.list', { botId: id, statuses: ['needs_you'], limit: 100 }),
  ])
  // of each chat, only what the pet reads: the rest is long
  const chats = tree.chats.map(chat => ({
    id: chat.chatId,
    liveId: chat.liveSessionId,
    title: chat.title,
    origin: chat.origin,
    closed: chat.closed,
    tab: chat.tab,
    live: chat.live,
    unread: chat.unread,
    lastActiveAt: chat.lastActiveAt,
    running: chat.running.map(({ dispatchId, idle, state }) => ({ dispatchId, idle, state })),
  }))
  const awake = needs.items.filter(({ snoozedUntil }) => !(snoozedUntil > Date.now()))
  return {
    id,
    order: sidebarOrder,
    created: createdAt,
    home: `folder:${folderWorkspaceId}`,
    chats,
    workspaceChats: tree.workspaceChats,
    workspaceTasks: tree.workspaceTasks,
    needs: awake.map(item => item.chat?.id ?? ''),
  }
}

try {
  const { bots } = await ask('bots.list', {})
  const answer = JSON.stringify(await Promise.all(bots.map(told)))
  // the client may keep its connection open, which would keep the process alive
  process.stdout.write(answer, () => process.exit(0))
} catch (error) {
  process.stderr.write(`${error instanceof Error ? error.message : String(error)}\n`)
  process.exit(1)
}
