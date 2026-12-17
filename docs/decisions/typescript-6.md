# TypeScript stays on 6

**Decided by:** the toolchain: the range below leaves no choice until it changes.

**What:** `typescript` is pinned to the last 6.0 release while 7 is out.

**Why:** the typed lint runs on typescript-eslint, whose peer range is `typescript >=4.8.4 <6.1.0` in its latest
release (8.75.0). TypeScript 7 would leave the lint unsupported, and the lint is part of the gate.

**Rejected:** TypeScript 7 with the lint outside its supported range, as a lint that misreads the types proves nothing.

**When to revisit:** once a typescript-eslint release, past the release-age wait, supports TypeScript 7; `pnpm outdated`
shows both.
