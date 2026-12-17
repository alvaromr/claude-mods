/**
 * The file the pet app leaves the folders in whose sessions open it as they start,
 * though they are in no terminal (app/Hosts.swift); there is none unless Ajustes ask for it.
 */
export const openersIn = (home: string) => `${home}/Library/Application Support/claude-pet/openers.json`

/** Whether a session in the folder `cwd` is in one of those the file's text lists. */
export const opens = (listed: string, cwd: string) => {
  const folders: unknown = JSON.parse(listed)

  return (
    Array.isArray(folders) &&
    folders.some(folder => typeof folder === 'string' && (cwd === folder || cwd.startsWith(`${folder}/`)))
  )
}
