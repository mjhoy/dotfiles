---
name: org-queries
description: How to query my org files (work and personal).
---

For my TODO tracking, I use emacs org-mode. Work files live in ~/work-org, which
exists only on my work laptop; personal files live in ~/org. For ease of use, I
have a script named `org-query` that hits my running emacs instance and produces
structured json output for common queries.

All queries run against files defined in `org-agenda-files`.

## Usage

```bash
org-query <command> [tags]
```

### Commands

| Command     | Description                                        |
|-------------|----------------------------------------------------|
| `todos`     | All entries with any TODO state                    |
| `active`    | Active entries (TODO, NEXT, DOING, REVIEW, DEPLOY) |
| `next`      | Only NEXT entries                                  |
| `scheduled` | Only entries with a SCHEDULED date                 |
| `deadlines` | Only entries with a DEADLINE date                  |

### Tag filtering

Optional second argument filters by tags:

```bash
org-query active work          # active items tagged :work:
org-query scheduled work,home  # scheduled items tagged :work: or :home:
```

## Output

JSON array of entries:

```json
[
  {
    "heading": "Write documentation",
    "state": "NEXT",
    "file": "/Users/me/org/projects.org",
    "line": 42,
    "tags": ["work", "docs"],
    "priority": "A",
    "scheduled": "2026-02-01",
    "deadline": "2026-02-05"
  }
]
```

`priority`, `scheduled`, `deadline` and `id` (the entry's `ID` property) appear
only when set. `priority` is the letter from the heading's `[#A]` cookie; an
entry without a cookie has no `priority`, not org's default of B.

Every query returns entries sorted by priority: A first, then B, then C, then
entries with none. Entries of equal priority keep their order in the files.

You can pipe the output to a program like `jq` to slice out specific bits of
data.

If you are looking at work TODOs, _always_ use the 'work' tag.

## Write commands

```bash
org-query set-state <file> <line> <heading> <state> [reason] [--from <state>]
org-query add-note  <file> <line> <heading> <text>
org-query add-todo  <heading> [--tags a,b] [--body text] [--file path]
```

Take `<file>`, `<line>` and `<heading>` from a query result. `<file>` must be
in `org-agenda-files`. Each command saves the file and prints the affected
entry as a JSON object.

- `set-state` only accepts TODO, NEXT, DOING, REVIEW, DEPLOY and WAIT. DONE,
  HOLD and CANCELED are rejected; I close entries myself. `[reason]` is logged
  with the change. WAIT means blocked on someone else and requires a reason
  saying who or what. DOING means being worked on right now. `--from <state>`
  makes the call fail unless the entry is currently in that state; claim an
  entry with `set-state ... DOING --from NEXT`. If the entry is already in
  that state, a reason is logged as a note; without one nothing changes.
- `add-note` records a note in the entry's LOGBOOK without changing its state.
  Multi-line text is fine, but not blank text or a line that is only `:END:`
  (also rejected in a `set-state` reason).
- `add-todo` appends a new TODO to the end of `--file` (default: my inbox)
  and gives it an `ID` property.

`set-state` and `add-note` fail if the heading at `<line>` does not match
`<heading>` exactly. Lines shift when files change, so on that error re-query
and retry with the fresh line.

## Entry bodies

```bash
org-query show         <file> <line> <heading>
org-query append-body  <file> <line> <heading> <text>
org-query replace-body <file> <line> <heading> <old> <new>
```

These take the same `<file>`, `<line>` and `<heading>` and print the entry with
a `body` field: the raw text under the heading, after its drawers and before
any child heading. Always `show` an entry before editing it, since I may have
changed it.

- `append-body` adds text to the end of the body.
- `replace-body` swaps `<old>` for `<new>`. `<old>` must match exactly once in
  the body (literal, case-sensitive); if it fails, `show` again and use a
  longer, unique passage.

The same heading-mismatch rule applies; re-query and retry.

## Links

`org-query` does not follow links. `[[id:<UUID>][text]]` points at the entry
whose `ID` property is that UUID. If the entry is a todo, select it from a
query: `org-query todos | jq '.[] | select(.id == "<UUID>")'`. Otherwise find
it with `grep -rn ':ID: *<UUID>' ~/work-org ~/org`; the entry is the nearest heading above
that line.

Emacs wraps long lines in any text you write (bodies, notes, reasons), so do
not add line breaks for width yourself; put each paragraph or list item on one
line. Because of the wrapping, text you wrote will not read back with the same
line breaks: `show` the entry before a `replace-body`.
