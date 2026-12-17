import assert from 'node:assert/strict'
import { execFileSync } from 'node:child_process'
import { globSync, mkdtempSync, readFileSync, rmSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import process from 'node:process'
import { test } from 'node:test'

// git hands its hooks the repository being committed (GIT_DIR, GIT_INDEX_FILE
// and the rest), so a mod's shell test the pre-commit hook runs would point
// its git commands at that repository unless it clears them first.
test("a mod's shell tests leave the repository git hands its hooks as it was", () => {
  const decoy = mkdtempSync(join(tmpdir(), 'decoy-'))
  // This test runs under that hook too, and from a worktree git hands it GIT_DIR: its own commands
  // would build the decoy in the repository being committed.
  const clean = Object.fromEntries(Object.entries(process.env).filter(([name]) => !name.startsWith('GIT_')))
  const git = (...args) =>
    execFileSync('git', ['-C', decoy, '-c', 'user.name=decoy', '-c', 'user.email=decoy@example.com', ...args], {
      encoding: 'utf8',
      env: clean,
    })
  const state = () => [
    git('log', '--all', '--oneline'),
    git('branch', '-a'),
    readFileSync(join(decoy, '.git/config'), 'utf8'),
  ]

  try {
    git('init', '-q')
    git('commit', '-q', '--allow-empty', '-m', 'decoy')
    const before = state()
    const env = { ...clean, GIT_DIR: join(decoy, '.git'), GIT_INDEX_FILE: join(decoy, '.git/index') }

    for (const script of globSync('*/tests/*.test.sh')) {
      // piped, so a failure's error carries what the script said
      execFileSync('sh', [script], { env, stdio: 'pipe' })
      assert.deepEqual(state(), before, script)
    }
  } finally {
    rmSync(decoy, { recursive: true, force: true })
  }
})
