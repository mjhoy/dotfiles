# org-query

The idea of this project to is expose my org-todos as an "external api" a little
better. My main emacs can be running as a server, and through `emacsclient`
calls we can query for runtime org info.

Due to some annoyances of calling `emacsclient` directly, the main interface is
through a separate bash script `org-query` that lives at ./bin/org-query in this
repo.

All commands run against files defined in `org-agenda-files`.

## Usage

```bash
org-query <command> [args]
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

## Write commands

```bash
org-query set-state <file> <line> <heading> <state> [reason] [--from <state>]
org-query add-note  <file> <line> <heading> <text>
org-query add-todo  <heading> [--tags a,b] [--body text] [--file path]
```

`<file>` must be one of `org-agenda-files`. Each command saves the file and
prints the affected entry as a JSON object (same fields as above).

- `set-state` only accepts TODO, NEXT, DOING, REVIEW, DEPLOY and WAIT. DONE,
  HOLD and CANCELED are rejected. The state change is logged to the LOGBOOK,
  with `[reason]` as its note if given. WAIT requires a reason. With
  `--from <state>` it fails unless the entry is currently in that state, which
  makes `set-state ... DOING --from NEXT` a safe way to claim an entry. If the
  entry is already in that state, a reason is logged as a note; without one
  nothing changes.
- `add-note` adds a "Note taken on" item to the LOGBOOK. Multi-line text is
  fine; blank text is rejected, as is any line that is only `:END:` (also in a
  `set-state` reason). The state is unchanged.
- `add-todo` appends a top-level `* TODO <heading>` to the end of `--file`
  (default `org-default-notes-file`, the inbox), with a new `ID` property, a
  created timestamp line and the optional body.

`set-state` and `add-note` fail if the heading at `<line>` does not match
`<heading>` exactly (the entry moved or was edited). Re-query for the current
line and try again.

## Entry bodies

```bash
org-query show         <file> <line> <heading>
org-query append-body  <file> <line> <heading> <text>
org-query replace-body <file> <line> <heading> <old> <new>
```

These locate the entry like the write commands do and print it as a JSON
object with an extra `body` field. The body is the entry's own text after the
planning line, PROPERTIES drawer and LOGBOOK drawer, up to the next heading of
any level, so children are not included. `body` is raw file text with trailing
blank lines trimmed, `""` when empty.

- `show` is read-only. Run it before editing an entry.
- `append-body` adds `<text>` after the last line of the body, before any child
  heading. Empty text is rejected.
- `replace-body` replaces `<old>` with `<new>` (which may be empty). `<old>` is
  matched literally and case-sensitively, and must occur exactly once in the
  body; otherwise it fails and you should `show` again. Drawers, planning and
  children are never matched or changed.

Lines in `<text>` and `<new>` that start with `*` are comma-escaped so they
cannot become headings.

Text written by any command (bodies, notes, reasons) is filled by Emacs: lines
longer than the buffer's `fill-column` are wrapped. Lines are never joined,
text already in the file is never changed, and tables, `#+` lines and
`#+begin`/`#+end` blocks are left as given.

Arguments may contain quotes, backslashes, newlines and unicode.

## Testing

Tests live under emacs.d/test/org-query.
