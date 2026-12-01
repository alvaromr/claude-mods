# Hooks on the engine's state.set have no test

**Status:** approved by the owner, on the condition that the subscription is all that goes untested.

**Practice set aside:** every feature ships with its test (TDD), for the one line of a hook that hears the engine's
own `state.set` (`plugin: "engine"`): `ui-linkify`'s window focus and `ui-mods`' loaded plugins.

**Why:** the test kit of `claude plugin test` raises an event through a noun of its engine, and it has no `state`
noun, so no test can raise `state.set` for an engine value (Claude Code 2.1.333). What such a hook does is still
covered: it only hands the event to a function the tests reach another way (the focus regained goes through the
step the pause after typing takes, the plugins through the read of the engine's value), the event's fields are
type-checked against the engine's types, and `claude plugin validate` lists the hook and its matcher.

**When to revisit:** once the test kit can raise `state.set`, these hooks get their tests.

**Decided by:** the owner, who also rejected keeping any logic in such a hook: whatever it decides lives in a
function a test reaches.
