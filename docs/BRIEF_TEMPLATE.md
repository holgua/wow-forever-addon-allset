# Brief template

The handover from a proposal, a refinement or a thread that is full to a fresh build thread (`CLAUDE.md`, "Working within budget"). The brief holds decisions and pointers, never code. It lives at `/mnt/project-files/refine/<slug>/brief.md`; the coordinator starts the build with that path.

```
# <Goal, verb first>
Follows: #N  (the merged pull request this fixes or continues; "none" if new)

## Decision
What was decided, by whom and when, in 3 to 8 lines. The picked variant and its states, if a UI change.

## Files
- `File.lua` lines a-b: `PR.Function`, what changes
(only what the proposal already found; the build checks each pointer first)
A new file, or code split or moved: which problem it solves, how often that pays off, why no smaller fix does
(`CLAUDE.md`, "A change to the structure needs a real advantage"); no good answer, the code stays where it is.

## Tests
Unit, integration, visual (goldens, screen list, self test step), motion, in game only (a probe in the self test, never a question to Holger), as CLAUDE.md asks.

## Model and effort
<model>, <effort>: <one-line reason from the table>.

## Not in it
What stays as it is.
```

## Model and effort, the starting guess

| Change looks like | Guess |
| --- | --- |
| Todo lines, docs wording, changelog | Sonnet, low |
| One-file fix with a failing test that shows it | Sonnet, medium |
| Small UI tweak (spacing, colour, wording on screen) | Sonnet, high (weekly token report, 21 Dec 2026: 2 of 4 Sonnet medium fixes needed follow-ups, on what only the real client shows: the game's menus, font widths) |
| Design proposal (about 3 variants) | Opus, medium |
| Feature build across several files, UI with Motion | Opus, high (Holger, 28 Dec 2026: it stays; the weekly token report compares fixes per build. Week to 27 Dec: 9 builds on high, about 0.7 fixes each; week to 21 Dec: 3 on medium, about 1.3 each) |
| Protocol, cache, sync, layer guard, performance budgets | Opus, high |
| Code janitor, design review, cost analysis | Opus, medium |

Unclear: take the more expensive row. The coordinator starts the thread on the brief's model and effort, both named, never the session's default (Holger, 21 Dec 2026). A class that needed follow-ups moves up a step; the weekly token report changes the table, by pull request.
