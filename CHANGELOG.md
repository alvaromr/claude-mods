# Changelog

All notable changes to these mods are recorded here, in the [Keep a Changelog](https://keepachangelog.com/en/1.1.0/)
format. Each mod is versioned on its own with [Semantic Versioning](https://semver.org/spec/v2.0.0.html), so every
entry names its mod.

## [Unreleased]

## [pet 0.8.0] - 2026-12-30

### Added

- `pet`: while the bubble is closed, a small plate under the pet shows how much of the session's (S) and the week's (W)
  usage limits is spent, each over a line with a notch where the time of its window is, in the color of its pace.
  Ajustes choose when it shows (always, only in orange or red, or never), which of the two and whether with the lines.
  With macOS set to differentiate without color, an arrow in place of the % tells the pace too.

## [pet 0.7.0] - 2026-12-30

### Added

- `pet`: the tab of Orca's bots also has the projects a bot put agents to work in and where none is open now, by the
  task each was last given, as Orca's sidebar does; a click shows the project in Orca.
- `pet`: Ajustes has a switch for each way the tab follows Orca's sidebar, all on: its chats and their order, the
  projects with no agent open, when a chat waits for you, the bold of a chat with news, and the bare time of one at
  rest.

### Changed

- `pet`: the chat of an Orca bot says «te espera» only when it asks you something or has an item in Orca's Needs you,
  and then until you answer it or mark it as seen. One that only ended its turn no longer waits, plays the sound or opens the bubble: its
  name is in bold until you read it in Orca. One that ended on an API error still calls you.
- `pet`: the bots and their chats go in the order of Orca's sidebar, after the bots that wait for you, and the line of a
  chat at rest says only how long ago it was active.

### Fixed

- `pet`: a bot's chat whose tab you closed in Orca leaves the tab of the bots, as it leaves Orca's sidebar, unless it is
  stopped on you or an agent it sent is at work. A chat the sidebar has is listed though Orca no longer counts it among
  its agents.

## [ui-linkify 0.9.1] - 2026-12-30

### Fixed

- `ui-linkify`: pasted images it cannot find, or cannot draw, no longer make it read the whole transcript file over and
  over while the session rests, which kept a core busy in a long session. Each is asked of the transcript once, and all
  those on screen in the same read.

## [ui-declutter 0.4.1] - 2026-12-26

### Fixed

- `ui-declutter`: a long session no longer stalls it, and every other mod with it, until Claude Code unloads it.
  While Claude wrote several edits in one reply it read the whole transcript file for results not written yet; now it
  reads none for an edit still running, and what it does read it converts many times faster. The rows of a subagent no
  longer make it read the main conversation again.

## [ui-mods 0.5.0] - 2026-12-22

### Changed

- `ui-mods`: in the desktop app, its button shares one row of the band above the prompt with the other mods, laid as
  the terminal's footer, in the monospaced font, where each had a row of its own between rules; alone it keeps a row
  of its own.

## [ui-linkify 0.9.0] - 2026-12-22

### Changed

- `ui-linkify`: in the desktop app, its button shares one row of the band above the prompt with the other mods, laid
  as the terminal's footer, in the monospaced font, where each had a row of its own between rules; alone it keeps a
  row of its own.

## [ui-companion 0.6.0] - 2026-12-22

### Changed

- `ui-companion`: in the desktop app, its button shares one row of the band above the prompt with the other mods,
  laid as the terminal's footer, where each had a row of its own between rules; alone it keeps a row of its own. Its
  note there is in the monospaced font and closes with a plain ✕.

## [bar-limits 0.7.0] - 2026-12-22

### Changed

- `bar-limits`: in the desktop app, the limits share one row of the band above the prompt with the other mods, laid as
  the terminal's footer, where each had a row of its own between rules; alone it keeps a row of its own. The row is in
  the monospaced font, and each bar is a thin line that stretches with the band, with the terminal's diamond where the
  time elapsed is, and hides where the band is too narrow, so the line never wraps or is cut with "…" and its text
  always shows.

### Fixed

- `bar-limits`: in the desktop app, ⚙ on a screen that places no panes says so in a toast, where it did nothing and
  left the settings open but unseen, so the next press closed them.

## [bar-context 0.6.0] - 2026-12-22

### Changed

- `bar-context`: in the desktop app, the model, effort and context share one row of the band above the prompt with the
  other mods, laid as the terminal's footer, where each had a row of its own between rules; alone it keeps a row of its
  own. The row is in the monospaced font, its parts as close together as the app's buttons allow, and the context's
  bar is a thin line that stretches with the band and hides where the band is too narrow, so the line never wraps or
  is cut with "…" and its text always shows.

### Fixed

- `bar-context`: in the desktop app, ⚙ on a screen that places no panes says so in a toast, where it did nothing and
  left the settings open but unseen, so the next press closed them.

## [pet 0.6.0] - 2026-12-17

### Added

- `pet`: each of Orca's bots has its own row, with its picture, and under it its chats, its Home Chat first, each with
  the agents it set to work, as in Orca's sidebar. An agent has its project's icon and a dot: orange at work, green
  ended, red when it needs you, gray closed, or a yellow wave when only a command it left is at work; with macOS's
  «Differentiate without color» on, each is a drawing of its own. The chats and agents Orca lists with no process are
  there too, and call nobody. An arrow folds a bot to one row, and the pet remembers it. A bot and its agents count as
  one session.
- `pet`: Orca's bots and their agents have a tab of their own in the bubble, «Bots», those that wait for you first and
  each saying how it is, and are no longer in the other three. They still count on the pet and call you: a dot on the
  tab tells that one waits, red when it needs you, and the bubble opens there when nothing else does.
- `pet`: Ajustes have a «Bots de Orca» section, where Orca is installed: to show the bots' chats, their agents, those
  closed, the line of a bot's only chat, the bot's picture and the icon of each agent's project, to have them in their
  own tab or among the other sessions, to group them or leave each in a row of its own, to count a bot that supervises
  as working, to be called when an agent of a bot ends, and to open the pet when a bot's session starts.

### Changed

- `pet`: an Orca bot counts as working while an agent it supervises is at work, and an agent of a bot that ends no
  longer waits for you nor calls you, as it tells its bot; one that needs you, or ends on an API error, still does.
- `pet`: an agent Orca runs goes by the title of its task, no longer by how its first message begins.
- `pet`: Ajustes scroll on a screen shorter than them.
- `pet`: where Orca is not installed, Ajustes and Ayuda no longer tell of it, and the pet asks nothing for it.

### Fixed

- `pet`: a project that has no icon in Orca shows two letters of its name on a color, as Orca draws it, where it showed
  none.
- `pet`: a session that left a server running long ago keeps its server mark after the pet starts again, where a long
  conversation since had hidden it.

## [pet 0.5.1] - 2026-12-17

### Fixed

- `pet`: the usage limits at the bubble's foot stay current while only headless sessions spend them, such as `-p`
  runs, the SDK or Orca's bot and workers, where they waited for a session in a terminal. Every session leaves them
  now, and only one in a terminal opens the pet; the sessions running at once read the usage endpoint once a minute
  between them, not each its own.

## [bar-limits 0.6.0] - 2026-12-16

### Changed

- `bar-limits`: each window takes the color of its pace, no longer of its share used: label, bar, share and arrow
  alike. Below 95% of the fair pace it keeps the low color, gray; from 95% to 105% the mid one, orange; above 105%
  the high one, red and bold, with the cursor ◆ and «↑ agota en», which until now came from 125%. The pace is judged
  whole, as it is shown, so 105.9% is still orange; and a window with no pace judged yet, in the first 2% of its
  time or with no reset, keeps the low color. The pane's «Ritmo» section sets both thresholds, «Ritmo medio desde»
  and «Ritmo alto por encima de»; a threshold saved before for the high pace is not read, so the new default holds.

### Removed

- `bar-limits`: the thresholds by share used, «Uso medio desde» and «Uso alto desde», and the threshold of «↑ agota
  en», which the high pace now sets.

## [pet 0.5.0] - 2026-12-16

### Added

- `pet`: Ajustes set the pace thresholds of the limits' colors, under «Límites de uso»: «Ritmo medio desde», 95% of
  the fair pace unless changed, and «Ritmo alto por encima de», 105%, each a whole number with the bounds bar-limits
  gives them (0 to 1000, and 100 to 1000). They are the pet's own, apart from bar-limits' settings, and «Restablecer
  ajustes» puts them back.

### Changed

- `pet`: each gauge at the bubble's foot takes the color of its pace, as bar-limits does: no color below 95% of the
  fair pace, the bar in gray and the share in the text's color; orange from 95% to 105%; red above, with the rhombus
  filled in red, which until now filled from 125%. The folded line colors each share the same way. The accent color
  is no longer used.

## [pet 0.4.0] - 2026-12-15

### Added

- `pet`: the bubble shows at its foot, on every tab, the usage limits bar-limits shows: the session's, the week's and
  each model's (Fable), each a bar filled to the share used, with its pace and time to reset, and a rhombus where the
  time of its window is, filled in red when spent fast. A click on their title folds them to one line with each
  share, and the pet remembers it. Each is hidden on its own in Ajustes, under «Límites de uso».
- `pet`: Ajustes' new «Abrirlo» lets only a click on the pet open and close the bubble; «Por sí solo», as until now,
  unless you change it.

## [ui-linkify 0.8.0] - 2026-12-15

### Added

- `ui-linkify`: a click on a pasted picture, under its prompt or in the box above it, opens its original, as its
  `[Image #n]` does.

### Fixed

- `ui-linkify`: a path named at a line, «src/app.ts:3» or `` `src/app.ts:3` ``, opens at that line again when Claude
  Code's own click shows it beside the chat; ui-linkify's link opened the file at its top.

## [ui-companion 0.5.0] - 2026-12-15

### Added

- `ui-companion`: each mode can also tell what it writes in a notification of the system while the terminal has not
  the focus, with the pane's new «notificar» row; off until you turn it on.

## [bar-limits 0.5.0] - 2026-12-15

### Added

- `bar-limits`: a notification of the system tells you, once a window, that the session's or the week's use reached
  the percentage you set for it (90% unless you change it), while the terminal has not the focus. Each is turned on
  in the pane's new «Notificaciones» group; off until you turn it on.

## [bar-context 0.5.1] - 2026-12-15

### Fixed

- `bar-context`: the context's share is of the window the conversation compacts at, as `/context` and the status line
  measure it since Claude Code 2.1.336, and its tokens read over that window, «(200k/400k)». With the auto-compact
  window of about 400k that Claude Code sets on most models of a million tokens, the row showed a share of the
  million: the conversation compacted at about 40%, so the medium and high colors and the button that compacts,
  from 65%, never showed.

## [ui-declutter 0.4.0] - 2026-12-15

### Added

- `ui-declutter`: an option, `neverFold`, lists the tools whose calls are never folded nor counted, by their exact
  names between commas. Each is left as Claude Code or another mod draws it, and the calls around it fold apart, as
  around a message.

### Fixed

- `ui-declutter`: what your own Claude says in a [colab](https://github.com/alvaromr/claude-colab) room is on screen
  again, in its box and its color. Its call, `mcp__colab__say`, was folded with the others as one more MCP call, so
  only the other people's messages were seen; now it is the one tool `neverFold` lists unless you change it.

## [pet 0.3.3] - 2026-12-09

### Fixed

- `pet`: a subagent woken again by a message, after it had finished, counts again among those working in the
  background until it finishes once more, and keeps its session in «Trabajando» meanwhile. The pet counted a
  subagent only when it was first sent there, so one woken later was left out.

## [ui-declutter 0.3.1] - 2026-12-03

### Fixed

- `ui-declutter`: a compaction no longer unfolds the calls and edits made just before it. Those rows left the
  conversation but stay on screen, and the next call drew them again half as Claude Code does: the edit's line
  still folded and its whole diff beneath it, the commands as «Ran 1 shell command». They keep their span and their
  results now; only a row the mod never read, as one from before a restart or a `/resume`, is drawn as Claude Code
  draws it.
- `ui-declutter`: in a long session a new command is folded at once, instead of showing for a few seconds as Claude
  Code draws it («Running 1 shell command…» and the command). The mod looked for the result of a call still running
  in the session's transcript, which did not hold it yet, and so read the whole file, 110 MB in a day-long session;
  now it waits for the call to end, and reads back only to the row that made the call.

## [ui-linkify 0.7.1] - 2026-12-01

### Fixed

- `ui-linkify`: a command run with ▷ no longer leaves the screen black while it prints nothing, nor its output
  wiped the moment it ends: the screen shows first the command that runs and, once it ends, waits for Enter or
  Ctrl+C, so what it printed can be read before Claude Code draws over it.

## [ui-mods 0.4.0] - 2026-12-01

### Changed

- `ui-mods`: the built-in mods in the pane are the ones Claude Code says the session has loaded, each on or off as it
  says, so those added since the list was copied from the docs, such as easel and the spinner words, show, and one
  the session does not load is not listed; one with no
  description of its own says «Sin descripción.», and `cc-plugin-sec-default` still has no switch. Needs Claude Code
  2.1.333 or later.

## [ui-linkify 0.7.0] - 2026-12-01

### Added

- `ui-linkify`: each proposed `! command` has a ▷ between its ▶ and its ⧉ that runs it with the terminal handed to
  it, as an external editor gets it, so a command that asks for input, such as a password for `sudo` or a login, can
  ask. Its output goes to the screen and is kept nowhere: Claude is told the command ran and how it exited, and the
  box says so. Where Claude Code refuses the terminal, a toast says why. Needs Claude Code 2.1.333 or later.

### Changed

- `ui-linkify`: pictures a terminal dropped are sent again when Claude Code says the window got the focus back,
  which replaces the hidden surface module that read it; where Claude Code does not know the focus, the first key
  typed after a pause is still the sign. Needs Claude Code 2.1.333 or later.

## [ui-companion 0.4.0] - 2026-12-01

### Changed

- `ui-companion`: a resumed or forked conversation has its notes and kept texts back, with what was included in the
  conversation marked as sent, and a rewind puts them back as they were; the pane's view, switches, settings and
  edited prompts stay the session's own. Needs Claude Code 2.1.333 or later.

## [session-title 0.4.0] - 2026-12-01

### Changed

- `session-title`: a resumed or forked conversation keeps the prompts it has counted and the title it gave, so it
  titles again at the 3rd, 10th and 30th prompt as if it had never stopped, and a rewind puts them back; a `/clear`
  still starts a new conversation that carries the title. Needs Claude Code 2.1.333 or later.

## [bar-context 0.5.0] - 2026-12-01

### Changed

- `bar-context`: the prompt cache's time left, its lapse and the last miss are the ones Claude Code tells, no longer
  worked out from the plan, the settings and each response, and a miss names every likely cause Claude Code gives,
  «⚠ miss model_changed, effort_changed». A resumed conversation, whose cache Claude Code tells nothing of until its
  first response, takes it from what Claude Code says as it resumes, and shows «Cache ?» while its time left cannot
  be known. Needs Claude Code 2.1.333 or later.

### Removed

- `bar-context`: the choice of the cache's lifetime in the settings pane, as Claude Code now tells it.

## [pet 0.3.2] - 2026-11-26

### Fixed

- `pet`: an Orca worker that finished and removed its own workspace leaves the bubble, where it stayed in «Esperan»
  until Orca closed it, and opened the bubble, with a row that pressing did nothing to: Orca drops its chat with
  the workspace, so there is nothing to open, and it waits for nobody.

## [bar-limits 0.4.0] - 2026-11-25

### Added

- `bar-limits`: each window's arrow carries its pace in percent, «↓9%» or «↑150%»: the share used against the share
  of the window elapsed, where 100% spends the limit just as it resets. The arrow now shows always, pointing up from
  100%, and a switch in the settings pane hides the percent.
- `bar-limits`: the arrow takes the color of its pace rather than red: the low use's below 95%, the mid one's from
  it and the high one's, bold, from 120%; both thresholds are set in the settings pane.

### Removed

- `bar-limits`: «↓ sobra 76%», which the pace in percent says already, and its threshold in the settings pane; and
  the arrows' own color, which their pace now gives them.

## [ui-mods 0.3.1] - 2026-11-25

### Fixed

- `ui-mods`: the footer's button and `/mods` open the mods' pane again on a terminal narrower than 144 columns. Since
  Claude Code 2.1.331 a pane opened after its press or command has ended counts as one nobody asked for, and it
  waited undrawn.

## [ui-companion 0.3.1] - 2026-11-25

### Fixed

- `ui-companion`: the footer's button and the command open the companion's pane again on a terminal narrower than
  144 columns. Since Claude Code 2.1.331 a pane opened after its press has ended counts as one nobody asked for, and
  it waited undrawn.

## [ui-colorify 0.1.1] - 2026-11-25

### Fixed

- `ui-colorify`: the footer's button opens the settings pane again on a terminal narrower than 144 columns. Since
  Claude Code 2.1.331 a pane opened after its press has ended counts as one nobody asked for, and it waited undrawn.
- `ui-colorify`: a session's start no longer fills the debug log with «starting failed: … state.set: denied». Since
  Claude Code 2.1.331 a start a drawing sets off cannot write state, so the mod starts at `session.start` alone,
  which every load of a mod raises.

## [pet 0.3.1] - 2026-11-25

### Fixed

- `pet`: a session in a git worktree goes by the project the worktree was made from, not by the worktree's folder.
- `pet`: a chat Orca runs, a worker's or a bot's, goes by the title and project Orca shows for it, and pressing its
  row brings its tab forward in Orca, where it said «sin ventana que abrir», whichever workspace Orca shows: Orca
  first shows the chat's, a repo's worktree or the bot's folder.
- `pet`: the pet's log says why a program it runs failed, as Orca refusing to show a chat, with what it said.

## [bar-path 0.3.1] - 2026-11-25

### Fixed

- `bar-path`: the ⚙ button opens the settings pane again on a terminal narrower than 144 columns. Since Claude Code
  2.1.331 a pane opened after its press has ended counts as one nobody asked for, and it waited undrawn.
- `bar-path`: a session's start no longer fills the debug log with «starting failed: … state.set: denied». Since
  Claude Code 2.1.331 a start a drawing sets off cannot write state, so the mod starts at `session.start` alone,
  which every load of a mod raises.

## [bar-limits 0.3.1] - 2026-11-25

### Fixed

- `bar-limits`: the ⚙ button opens the settings pane again on a terminal narrower than 144 columns. Since Claude
  Code 2.1.331 a pane opened after its press has ended counts as one nobody asked for, and it waited undrawn.
- `bar-limits`: a session's start no longer fills the debug log with «starting failed: … state.set: denied». Since
  Claude Code 2.1.331 a start a drawing sets off cannot write state, so the mod starts at `session.start` alone,
  which every load of a mod raises.

## [bar-git 0.3.1] - 2026-11-25

### Fixed

- `bar-git`: the ⚙ button opens the settings pane again on a terminal narrower than 144 columns. Since Claude Code
  2.1.331 a pane opened after its press has ended counts as one nobody asked for, and it waited undrawn.
- `bar-git`: a session's start no longer fills the debug log with «starting failed: … state.set: denied». Since
  Claude Code 2.1.331 a start a drawing sets off cannot write state, so the mod starts at `session.start` alone,
  which every load of a mod raises.

## [ui-linkify 0.6.0] - 2026-11-25

### Changed

- `ui-linkify`: pictures a terminal dropped when it redrew its screen are sent again the moment the window gets the
  focus back, instead of at the next key typed; a terminal that reports no focus keeps the old behaviour.

### Fixed

- `ui-linkify`: the session's transcript is found wherever Claude Code keeps it, a custom config folder too, instead
  of at a guessed path.
- `ui-linkify`: the footer's button opens the settings pane again on a terminal narrower than 144 columns. Since
  Claude Code 2.1.331 a pane opened after its press has ended counts as one nobody asked for, and it waited undrawn.
- `ui-linkify`: the saved settings load at the session's start, not from a drawing before it, which since Claude
  Code 2.1.331 cannot write state, so a footer drawn first no longer fails to load them.

## [ui-declutter 0.3.0] - 2026-11-25

### Changed

- `ui-declutter`: no longer needs `jq`; it reads the results of rows not drawn yet straight from the session's
  transcript, from its end, so recent results show at once even in very large sessions, and the «needs jq» notice
  under the prompt is gone.

### Fixed

- `ui-declutter`: the session's transcript is found wherever Claude Code keeps it, a custom config folder too,
  instead of at a guessed path.
- `ui-declutter`: the footer's button opens the settings pane again on a terminal narrower than 144 columns. Since
  Claude Code 2.1.331 a pane opened after its press has ended counts as one nobody asked for, and it waited undrawn.
- `ui-declutter`: a session's start no longer fills the debug log with «starting failed: … state.set: denied». Since
  Claude Code 2.1.331 a start a drawing sets off cannot write state, so the mod starts at `session.start` alone,
  which every load of a mod raises.
- `ui-declutter`: a span whose result the transcript did not hold yet, or whose read was cut short, is drawn with it
  once it is read again, where it kept its «?»: the read again wrote state from a timer a drawing set.

## [guard-outward 0.3.0] - 2026-11-25

### Added

- `guard-outward`: also asks before the built-in tools that publish, send or delete: deleting an artifact, replying
  to its comments, publishing a plugin, running remote triggers, and sending files to other sessions.

## [bar-context 0.4.0] - 2026-11-25

### Added

- `bar-context`: a «Coste estimado de la sesión» part, off by default and turned on in the settings pane, shows the
  session's estimated cost in dollars (`$0.42`) at the row's end, in the secondary text's color.

### Fixed

- `bar-context`: the prompt cache's lifetime (5 minutes or 1 hour) is read from the usage each response reports, so
  it is right in long sessions too: the transcript it read before could not be read above 4 MiB, and the row fell
  back to guessing from the account's plan and settings.
- `bar-context`: the ⚙ button opens the settings pane again on a terminal narrower than 144 columns. Since Claude
  Code 2.1.331 a pane opened after its press has ended counts as one nobody asked for, and it waited undrawn.
- `bar-context`: a session's start no longer fills the debug log with «starting failed: … state.set: denied». Since
  Claude Code 2.1.331 a start a drawing sets off cannot write state, so the mod starts at `session.start` alone,
  which every load of a mod raises.

## [session-title 0.3.0] - 2026-11-24

### Changed

- `session-title`: a title is a short phrase in Spanish, «Comparar facturas de luz», as Claude Code's own titles
  are: in sentence case, with its accents and spaces, not words joined by dashes. It is still at most 60
  characters, now cut after a whole word.
- `session-title`: Haiku is asked to start a title with its topic and to leave out ids, codes and people's names,
  and a word of its reply that reads as an id, a hash, a uuid or a long number, is dropped from the title.
- `session-title`: a long session is titled again at its 10th and 30th prompts, from its first two and its last
  five, so its title follows where it went; only those seven prompts are kept.
- `session-title`: the debug log says why a prompt is left out, as a slash command, Claude Code's or Orca's own
  text, one too short or one said before, and why a prompt that counts makes no title.

### Fixed

- `session-title`: a session given an Orca worker's brief, typed or pasted, is titled after its task, what follows
  the brief's `=== TASK ===` line, not after Orca's own instructions; Orca's notices in the prompt box, and a prompt
  said again, no longer count among the prompts a title is made from.
- `session-title`: a session with nobody at the prompt, a `claude -p` run or the Agent SDK, is no longer titled, and
  asks Haiku for nothing.

## [ui-linkify 0.5.0] - 2026-11-20

### Added

- `ui-linkify`: an icon, for the plugin listing: a chain link.
- `ui-linkify`: each proposed `! command` has a ⧉ right of its ▶ that copies it to the clipboard (macOS), to paste
  in a terminal: a ▶ run has no keyboard, so a command that asks for input, as a passphrase, ends without asking.
- `ui-linkify`: while a Jira project's key is typed in the prompt box, the autocomplete offers the tickets of the
  branch and of the recent commits.
- `ui-linkify`: the `[Image #n]` of a prompt is a link that opens the original Claude Code keeps in its temp folder,
  which Claude Code's own row under the picture does not always link.
- `ui-linkify`: each `! command` an assistant message proposes is a row with a ▶ that runs it in the session's folder
  and hands Claude what it printed, as bash mode does.
- `ui-linkify`: while the command runs, its output shows as it comes, and a ■ in place of the ▶ stops it.

### Changed

- `ui-linkify`: a ▶ command's output is cut at 30,000 characters per stream, saying how much was left out, and a
  second press on ▶ stops the run.
- `ui-linkify`: pasting an image is no longer slow: the images are looked up after the drawing, not before it. Under
  the fullscreen layout the box's pictures take at most half the band, so they hide none of the other mods' rows.
- `ui-linkify`: a terminal that drops the pictures, as Orca on a tab switch, gets every one sent again at the first
  key typed after a 5 s pause, besides the ↻ under each.
- `ui-linkify`: in the mobile app its pane shows its settings, which the app now draws as fields, in place of a line
  sending you to the terminal.
- `ui-linkify`: the footer button's dot is hollow while every part is off, so its state does not rest on color alone.
- `ui-linkify`: a read that fails leaves its cause in the debug log.

### Fixed

- `ui-linkify`: a ▶ command that asks in the terminal, as `sudo` does for a password, no longer takes the keys and
  the mouse from the prompt box, leaving stray characters in it: it runs without the terminal and ends without
  asking. It needs `perl`, which macOS ships.
- `ui-linkify`: a path not written yet no longer links its folder; paths next to “ ” ‘ ’ — … | { } [ ] = are linked;
  `~/` paths are not linked without a `HOME`.
- `ui-linkify`: only `! command`, with its space, is a proposed command, CRLF lines included; commands are drawn and
  run without control, bidi or zero-width characters; their output can no longer forge `<bash-*>` rows; a run left
  «running» by a reload shows as stopped; a command no longer fails to start when its shell already leads its group.
- `ui-linkify`: pasted images are forgotten on `/clear` and new sessions, a miss is looked up again after 5 s, and an
  unreadable conversation no longer redraws forever.
- `ui-linkify`: a large screenshot pasted into the box shows above it too: its file, which Claude Code writes seconds
  after the paste, is looked for up to 10 s, not 2.
- `ui-linkify`: another session's metadata file, half written or empty, no longer stops the session's title.
- `ui-linkify`: a resumed conversation is not titled after the ticket the previous one named.
- `ui-linkify`: a path named before its file was written is linked once the file is there.
- `ui-linkify`: a `! command` in a code fence indented under a list item gets its ▶ too.
- `ui-linkify`: a ▶ command that ends printing nothing says «hecho, sin salida» under its box.
- `ui-linkify`: a `! command` named as a code span is boxed right under its line, not after its whole paragraph, so
  each item of a list keeps its own box.
- `ui-linkify`: a ▶ command that prints escape sequences, such as colors or links, shows its output without them
  instead of failing to draw its message; Claude still gets the output as printed.

## [pet 0.3.0] - 2026-11-20

### Added

- `pet`: an Orca bot's chat goes by the bot's name, with the chat's title beside it, and pressing its row opens that
  bot in Orca.
- `pet`: an icon, for the plugin listing: the pet's spark at the corner of a window.

### Changed

- `pet`: renamed from `mascota`, so every mod has an English name. The command is now `/pet`, and `/pet salir`
  closes it; installed as `mascota`, it is installed again as `pet`, and its settings start afresh.
- `pet`: a command left running in the background that listens on a port, as a dev server, no longer keeps its
  session in «Trabajando»: the session waits for you, its row says «servidor en marcha» with the ports, and closing
  it asks first.
- `pet`: «Salir», from the pet or with `/pet salir`, keeps it closed until the next `/pet`, in place of
  the next session opening it again.
- `pet`: a read that fails, and an icon the server refuses, leave their cause in the system log, each once.

### Fixed

- `pet`: a session whose background command listens only on ports the system picks (a test or mutation run, a
  debugger) is in «Trabajando» until it ends, no longer in «Esperan» as if it had left a server running.
- `pet`: `/pet` says why when its launcher cannot run at all.
- `pet`: a command or subagent stopped with `TaskStop` no longer keeps its session in «Trabajando».
- `pet`: a session resumed with `--resume` no longer counts its earlier process's `/loop` or reminder as still
  to run; background work launched long before the last look still counts as running.
- `pet`: the launcher recompiles when the sources change, whatever their dates, and concurrent launches no longer
  compile or restart the pet over each other.
- `pet`: a session file left by a dead process whose pid was reused, or with an invalid pid, no longer shows as
  live; one unreadable for a moment no longer ends and restarts its session; a place not found is asked again.
- `pet`: «Cerrar sesión» works when Claude Code tells no process start; a hung `ps` or `orca` no longer freezes
  the pet; `/pet` still opens the pet when its registration fails.

## [ui-mods 0.3.0] - 2026-11-20

### Added

- `ui-mods`: an icon, for the plugin listing: two switches.
- `ui-mods`: the pane lists the mods built into Claude Code too, under «builtin», each with its switch but
  `cc-plugin-sec-default`, which cannot be turned off.

### Changed

- `ui-mods`: a plugin file it cannot read leaves its cause in the debug log.

### Fixed

- `ui-mods`: a switch pressed while the list is being read is no longer undone by that read.
- `ui-mods`: switches run one at a time and the list is read back once they settle, a refused one saying why; a
  list read during a switch is read again; a plugin installed in two scopes is two rows, each switched in its own
  scope; the «sin aplicar» mark is cleared before the reload runs.

## [ui-companion 0.3.0] - 2026-11-20

### Added

- `ui-companion`: an icon, for the plugin listing: two speech bubbles.

### Changed

- `ui-companion`: in the mobile app the pane shows its settings, which the app now draws as fields, in place of a
  line sending you to the terminal.
- `ui-companion`: the pane's title is in Spanish.
- `ui-companion`: the footer button's dot is hollow while no mode comments, so its state does not rest on color alone.
- `ui-companion`: a read that fails leaves its cause in the debug log.

### Fixed

- `ui-companion`: a model the engine refuses no longer stops the other modes; errors are kept per mode; redo replaces
  the note it was made from even if another was discarded meanwhile; after a compaction the kept texts read the new
  transcript whole.

## [bar-path 0.3.0] - 2026-11-20

### Added

- `bar-path`: an icon, for the plugin listing: `~/`.

### Changed

- `bar-path`: in the mobile app the pane shows its settings, which the app now draws as fields, in place of a line
  sending you to the terminal.
- `bar-path`: a read that fails leaves its cause in the debug log.

### Fixed

- `bar-path`: the row follows a `/cd` or a shell `cd` at once, and a subagent's end no longer shows its own folder.
- `bar-path`: the row keeps the folder of a shell `cd` instead of flipping back.
- `bar-path`: changes made together in the pane keep each other's, and a start that fails, or a store that cannot be
  read, is logged instead of failing the session; a save or a forget the store refuses says why in a toast and leaves
  the changes shown as unsaved.

## [bar-limits 0.3.0] - 2026-11-20

### Added

- `bar-limits`: an icon, for the plugin listing: a ring nearly full.

### Changed

- `bar-limits`: in the mobile app the pane shows its settings, which the app now draws as fields, in place of a line
  sending you to the terminal.
- `bar-limits`: a refused or failed read of the usage endpoint leaves its cause in the debug log, as other failed
  reads do.

### Fixed

- `bar-limits`: a change of the windows within a minute of the last read of the per-model limits is read once that
  minute is over.
- `bar-limits`: an empty number in the pane no longer saves 0, and `0x10` or `1e2` are refused.
- `bar-limits`: a store that cannot keep the last reading no longer stops the usage measure.
- `bar-limits`: changes made together in the pane keep each other's, and a start that fails, or a store that cannot
  be read, is logged instead of failing the session; a save or a forget the store refuses says why in a toast and
  leaves the changes shown as unsaved.

## [bar-git 0.3.0] - 2026-11-20

### Added

- `bar-git`: an icon, for the plugin listing: a branching fork.

### Changed

- `bar-git`: in the mobile app the pane shows its settings, which the app now draws as fields, in place of a line
  sending you to the terminal.
- `bar-git`: a read that fails leaves its cause in the debug log.

### Fixed

- `bar-git`: the row follows a `/cd` or a shell `cd` at once, and a subagent's end no longer shows its own
  repository.
- `bar-git`: within a long turn, the row is read again a second after the last tool that may change the repository.
- `bar-git`: a git read that fails or times out no longer hides the row, only the lines; the file count and the line
  counts cover the same files, an untracked folder counted file by file, and staged files count their lines in a
  repository with no commit yet; a slow read no longer overwrites a newer one; a button's refused prompt says so.
- `bar-git`: the row keeps the folder of a shell `cd` instead of flipping back.
- `bar-git`: changes made together in the pane keep each other's, and a start that fails, or a store that cannot be
  read, is logged instead of failing the session; a save or a forget the store refuses says why in a toast and leaves
  the changes shown as unsaved.

## [bar-context 0.3.0] - 2026-11-20

### Added

- `bar-context`: an icon, for the plugin listing: a meter of blocks.
- `bar-context`: a click on the row's model or effort offers the other models (`default`, `opus`, `sonnet`, `haiku`,
  `fable`) or levels (`low` to `max`), and switches as `/model` and `/effort` do.

### Changed

- `bar-context`: in the mobile app the pane shows its settings, which the app now draws as fields, in place of a line
  sending you to the terminal.
- `bar-context`: a read that fails leaves its cause in the debug log.

### Fixed

- `bar-context`: the row shows the model switched to with `/model`, and the one each request runs on.
- `bar-context`: an empty number in the pane no longer saves 0, and `0x10` or `1e2` are refused.
- `bar-context`: `claude-opus-4-6[1m]` reads as Opus 4.6, not Opus 4; a compaction a hook vetoed says so and leaves
  the window as it was; the expired-cache warning can no longer come back from a stale check.
- `bar-context`: changes made together in the pane keep each other's, and a start that fails, or a store that cannot
  be read, is logged instead of failing the session; a save or a forget the store refuses says why in a toast and
  leaves the changes shown as unsaved.

## [ui-colorify 0.1.0] - 2026-11-20

### Added

- `ui-colorify`: first release: in the terminal, the GitHub alerts of an assistant reply (`> [!NOTE]`, `[!TIP]`,
  `[!IMPORTANT]`, `[!WARNING]`, `[!CAUTION]`) and a quote without a marker drawn in a box, between two lines or under
  a title of their colour, without the marker, each with a ⧉ that copies its text; the headings bold in a colour; your
  own prompts in a box or between two lines; and a section of the system prompt that teaches Claude to write the
  alerts, few and only where they matter. A button in the footer's first row opens a pane with every colour, frame
  and title, and a switch that turns the whole mod off.
- `ui-colorify`: an icon, for the plugin listing: three circles that blend.

## [ui-declutter 0.2.0] - 2026-11-20

### Added

- `ui-declutter`: an icon, for the plugin listing: rows folded into one.

### Changed

- `ui-declutter`: the pane's title is in Spanish.
- `ui-declutter`: the footer button's dot is hollow while it is off, so its state does not rest on color alone.
- `ui-declutter`: a read that fails leaves its cause in the debug log.

### Fixed

- `ui-declutter`: a `web-fetch` agent, which Claude Code draws as `Fetch` where a session has no `WebFetch`, joins
  its span as a web lookup, its result with it, in place of ending the span.
- `ui-declutter`: a stopped task (`Stop Task`) and the notice that a background task ended
  (`Background command … completed`) join their span, in place of each drawing on its own and ending it. So do the
  calls that look at tasks (`TaskOutput`, `TaskList`, `TaskGet`, `CronList`), `Monitor`, `ListAgents` and
  `ScheduleWakeup`.
- `ui-declutter`: a prompt that quotes a task notification is no longer taken for one; a prompt typed beside a call's
  result ends the span; a task that notifies more than once leaves its notices to Claude Code; a new notice redraws
  the rows before it.
- `ui-declutter`: ctrl+o and `--verbose` draw lone calls and their results as Claude Code does, and a span still
  draws when part of it was unfolded; interrupted calls say «stopped»; times never read «1m 60s».
- `ui-declutter`: rows are laid out in terminal cells (CJK, emoji) and fit narrow screens; results missing from the
  transcript file are read again; one read serves concurrent draws; long diffs no longer lag; a new conversation
  forgets the last one's state.
- `ui-declutter`: when its jq check cannot run, it leaves every row to Claude Code and says why under the prompt,
  instead of taking jq as installed.

## [session-title 0.2.0] - 2026-11-20

### Added

- `session-title`: an icon, for the plugin listing: a session's tab with its name.

### Changed

- `session-title`: a call that fails leaves its cause in the debug log.

### Fixed

- `session-title`: another session's metadata file, half written or empty, no longer stops the session's title.
- `session-title`: the title carried over `/clear` no longer goes through the store all sessions share, and prompts
  that start with a path or `<` are titled; only slash commands and Claude Code's own text are skipped.

## [guard-outward 0.2.0] - 2026-11-20

### Added

- `guard-outward`: an icon, for the plugin listing: an arrow going out, on a shield.
- `guard-outward`: first public release: `git push`, `gh` commands that write, the commands listed in its `commands` option and MCP
  tools that are not reads ask a person in every mode; the auto mode's classifier cannot approve them, and where
  nobody can be asked they are refused.

### Fixed

- `guard-outward`: asks before `url=$(gh pr create)`, `` x=`git push` ``, `gh pr -R owner/repo merge`, a command line
  given to `bash -c` or `eval`, wrappers with options (`timeout 60`, `sudo -u me`, `nice -n 5`),
  `git -C "my repo" push`, and a `gh api graphql` query it cannot see.
- `guard-outward`: asks for pushes behind quoted assignments, shell options, `eval`, more wrappers,
  `git subtree`, `lfs`, `svn`, `submodule foreach` and inline aliases; classifies MCP tools by their leading verb,
  and no longer trusts an MCP tool's own read-only claim.

## [guard-edit 0.2.0] - 2026-11-20

### Added

- `guard-edit`: an icon, for the plugin listing: a `+` and a `−` on a shield.

### Changed

- `guard-edit`: no change in what it denies; its command reading is simpler inside.

### Fixed

- `guard-edit`: the command a `Monitor` runs is checked as a Bash one.
- `guard-edit`: a command with a `\r` or a no-break space no longer hangs the hooks.
- `guard-edit`: catches `sed -i''`, `perl -pi'.bak'`, a command line given to `bash -c` or `eval`, `cp` into a folder
  named without a slash, `git -C dir apply` and paths through `/tmp/..`; `git apply --check` and
  `patch --dry-run` pass.
- `guard-edit`: finds writes past shell keywords and wrappers (`if`, `{ }`, `!`, `env`, `timeout`, `sudo -u`,
  `xargs`, `find -exec`), in `$(...)`, backticks, `>(...)`, heredocs and pipes into a shell, after a subshell or
  `cd -`, and with `cp`/`mv -t`; a here-string is no longer read as a heredoc, nor `>` inside `[[ ]]` as a
  redirection.
- `guard-edit`: a command its own check fails on is denied, as `guard-commit` and `guard-pnpm` do, in place of
  running unchecked.

## [guard-commit 0.2.0] - 2026-11-20

### Added

- `guard-commit`: an icon, for the plugin listing: a commit on a shield.
- `guard-commit`: first public release: denies commands that attribute a commit or PR to Claude, or sign one.

### Fixed

- `guard-commit`: denies `git tag -sm`, `git -C dir commit -S`, and `commit.gpgsign` set to `1`, `yes`, `on` or a
  quoted `true`; reading the signing settings, `git log --grep=revert -S` and `-S` in a message pass.
- `guard-commit`: refuses signing hidden in a nested shell, `eval`, quoted flags or settings, `-c` and
  `GIT_CONFIG_*` forms, option prefixes (`--gpg`, `--sig`) and behind `--work-tree`-style options; reads that
  follow a commit, or that merely name a trailer, pass.
- `guard-commit`: a `git tag` that lists or names tags, with no message, no longer counts as a write, so a line that
  also greps for a trailer runs.

## [guard-pnpm 0.2.0] - 2026-11-20

### Added

- `guard-pnpm`: an icon, for the plugin listing: a package on a shield.
- `guard-pnpm`: first public release: denies npm, npx and yarn.

### Fixed

- `guard-pnpm`: text in quotes or in a heredoc fed to another command is no longer read as a command
  (`git commit -m "Drop (npm) support"`, `rg "yarn|npm"`); catches npm, npx and yarn by a path, behind wrappers with
  options, and in a command line given to `bash -c` or `eval`.
- `guard-pnpm`: refuses npm, npx and yarn behind here-strings, heredocs piped to a shell, quoted or escaped command
  words, shell options before `-c`, nested shells, `eval` and more wrappers; `command -v npm`, `sudo -l npm` and
  `npm=1` pass.
