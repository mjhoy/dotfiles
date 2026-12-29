---
name: org-triage
description: Groom my org TODO list. Investigate each entry, suggest priorities, find Linear issues that have no org entry, and point out entries missing acceptance criteria or an Investigate line. Use when I ask to triage or review my org todos.
---

Look over my org TODOs and tell me what state the list is in.

Use the `org-queries` skill for command syntax. An optional argument is the tag
to triage; default `work`.

1. Gather. Run these in parallel; this step only reads.
   - `org-query active <tag>`, then `show` each entry for its body.
   - Linear issues assigned to me that are not done or canceled, with their
     priority, status, and due date. Fetch them one state type at a time
     (`started`, `unstarted`, `backlog`, `triage`) with a limit of 100; one
     call for everything overflows into a file.
2. Investigate each org entry. Find out enough to say what it would take:
   - What it refers to. Check for work code in repos under `~/work`.
   - Whether it is still true. Flag an entry as possibly stale if the code or
     feature is gone, the work has already been done, or its Linear issue is
     closed. A passed scheduled date alone does not make it stale.
   - Roughly how big it is, in a few words.
   - Whether it is waiting on someone.

   For more than about ten entries, investigate with parallel subagents. Keep
   it proportionate: a few minutes per entry, not a design.
3. Match Linear against org. An org entry covers a Linear issue if its heading
   or body contains the issue identifier.
   - Issues with no org entry: candidates for a new todo.
   - Org entries whose Linear issue is done or canceled: candidates to close.
4. Check that each entry says what done means. It does if its body contains a
   line starting `Acceptance criteria:` (well-defined work) or a line starting
   `Investigate:` (a question to look into). If the body has neither and the
   entry names a Linear issue, such a line or markdown heading in that
   issue's description counts too; say in the report that it came from Linear. I
   write these myself. Do not draft them, and do not write them into entries;
   only report which entries have neither, and which have both.
5. Suggest priorities. Rank the entries, weighing:
   - Dates: deadlines, scheduled dates already passed, Linear due dates.
   - Linear priority, where there is an issue.
   - Whether someone is waiting on it.
   - Size. Between similar priorities, the smaller one goes first.
   - Age. Something untouched for months gets done or gets called out as
     something to drop.
6. Report, in this order:
   - The ranked list. For each entry: heading, state, a one-line summary of
     what you found, size, and why it ranks there.
   - Linear issues with no org entry, with identifier, title, and priority.
   - Entries with neither acceptance criteria nor an `Investigate:` line, and
     entries with both.
   - Entries that look stale or already done, with the evidence.
   - Scheduled dates that have passed.
7. Write only what I approve, and `show` an entry first if you are about to
   change it.
   - New todo for a Linear issue: `add-todo "<IDENTIFIER> <title>" --tags
     work --body "<Linear URL>"`.
   - Findings worth keeping on an entry: `append-body` under a `Findings:`
     line.

Never change an entry's state, tags, or priority, and never write acceptance
criteria or `Investigate:` lines. Those are mine.
