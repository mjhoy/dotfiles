---
name: org-work
description: Do one entry from my org agent queue. Pick it, hand it to a subagent, check the result, and record the outcome in org. Run under /loop to work through the queue.
---

Do one entry from the queue, then decide whether to continue. The queue is
entries in state `NEXT` tagged `agent`; only I put entries there.

Use the `org-queries` skill for command syntax. You are the only writer to org
and the only one who runs git commands that change branches or commit:
subagents do neither.

Limits that apply to you and to every subagent:
- Never `git stash`.
- Never push. Never merge, close, or approve a PR.
- Never post a comment.
- Never kill a process you did not start.

1. Pick. Run `org-query next agent`. If it is empty, go to step 8. Otherwise
   take the first entry and `show` it. The query returns entries by priority,
   `#A` first and entries with no priority last; do not reorder them.

   On the first iteration, also:
   - Look for entries tagged `agent` already in `DOING`
     (`org-query active agent`). Each is either another session's work or
     left over from a run that died. Tell me about them and leave them alone.
   - Note which branch the repo is on, to return to it at the end.
2. Check the preconditions.
   - The body has a line starting `Acceptance criteria:` or a line starting
     `Investigate:`, and not both. I write these; never write or infer them
     yourself.
   - If the body has neither and the heading or body names a Linear issue (an
     identifier like `CARE-123` or a Linear URL), read that issue's
     description. A line there starting `Acceptance criteria:` or
     `Investigate:`, or a markdown heading with that text and the lines under
     it, counts as if it were in the body. Only the description counts, not
     comments, and only as written: a description that merely implies what
     done means has no criteria. Queueing the entry is my approval of them.
     Never copy them into org and never edit the Linear issue. If org has a
     line, it wins and Linear is not consulted.
   - If neither is there in org or in Linear,
     `set-state TODO "No acceptance criteria or Investigate line" --from NEXT`
     and go to step 8. If both are,
     `set-state TODO "Has both acceptance criteria and an Investigate line" --from NEXT`
     and go to step 8.
   - The line decides the kind of entry. `Acceptance criteria:` makes it
     `code`: well-defined work, done when the criteria are met.
     `Investigate:` makes it `investigate`: a question to look into, done when
     there are findings to report, with or without a spike.
   - Work happens in the current directory unless the body has a `Repo:` line
     naming another path. If the criteria are plainly about another repo and
     there is no `Repo:` line,
     `set-state TODO "Needs a Repo: line" --from NEXT` and go to step 8.
   - For a `code` entry, the repo has no uncommitted or untracked changes:
     `git status --porcelain --ignore-submodules=dirty` prints nothing.
     Submodules with changes of their own do not count. If it prints
     something and the repo is the current directory, change nothing, tell me, and
     end the loop. If it is a repo named by a `Repo:` line,
     `set-state TODO "<repo> has uncommitted changes" --from NEXT` and go to
     step 8, so one entry does not hold up the queue.
   - An `investigate` entry does not need a clean tree. If the tree is clean,
     a spike is allowed. If it is not, the entry is read-only: no spike, no
     branch, and the outcome says so.

   Then claim the entry: `set-state DOING --from NEXT`. If that fails because
   the entry is no longer `NEXT`, someone else took it; go back to step 1.
3. Get on the entry's branch. A read-only `investigate` entry gets no branch;
   leave git alone.
   - For a `code` entry: if the heading or body names a Linear issue, use that
     issue's branch name from Linear. Otherwise use `mjhoy/<short-slug-of-the-heading>`.
   - For an `investigate` entry where a spike is allowed: note the branch the
     repo is on, then use `mjhoy/spike-<short-slug-of-the-heading>`.
   - Fetch first. If the branch already exists, locally or on origin, switch
     to it; it may hold earlier work. If it is on origin, fast-forward the
     local branch to it. If the two have diverged, change nothing,
     `set-state TODO "<branch> has diverged from origin" --from DOING`, and go
     to step 8.
   - Otherwise create it from the repo's default branch on origin, not from
     whatever is checked out. If the body has a `Base:` line naming a branch,
     create it from that branch instead, and say in the outcome that it is
     stacked on it.
   - If the criteria ask for the default branch to be merged in, start the
     merge yourself: `git merge` the default branch from origin. If it
     finishes without conflicts, skip step 4.
4. Brief a subagent with the heading, the full body, the acceptance criteria
   or the `Investigate:` line, the repo path, and the branch that is checked
   out. If the criteria came from Linear, include the issue's full
   description. Give it the limits above and these rules:
   - Do not touch org.
   - No commits, branch changes, stashes, worktrees, pushes, PRs, or messages
     to anyone.
   - No code comments.
   - Do not delegate.
   - Run commands in the foreground and wait for them. Do not start
     background tasks or monitors; if one is running anyway, stop it before
     reporting.
   - If something outside the repo blocks the work, such as a question only a
     person can answer or access you are not allowed to use, stop and say
     exactly what is needed and from whom.
   - Report what changed, what was found, and anything left undone.

   When you start the subagent, also start a 30-minute timer (a background
   `sleep 1800`). If it ends before the subagent reports, do not keep
   waiting: ask the subagent where it is, and if it does not answer, stop it
   and check what is in the working tree as its result. Stop the timer when
   the subagent reports.

   For a `code` entry, add: work only in that repo, on the current branch.
   Where a merge is in progress, add: resolve the conflicted files and change
   nothing else; do not stage, commit, or abort; report each file and how you
   resolved it.

   For an `investigate` entry, add:
   - Stop once the question is answered, or once you know what blocks an
     answer. Do not go on to do the work the answer points to.
   - Report as text: what you found, with the files and lines it rests on;
     what is still unknown; what you recommend; and proposed acceptance
     criteria for the follow-up work, if any.
   - Where a spike is allowed: you may change files in that repo, on the
     current branch, only as far as it takes to show whether an approach
     works. No tests, no polish, not a finished implementation. Say what the
     spike shows and how to run it. If the question can be answered by
     reading, change nothing.
   - Where the entry is read-only: change no file in the repo, not even
     temporarily; experiments go in a scratch directory. If the checked-out
     branch is not the default branch, say so in the brief, since the code may
     differ from what is on `origin/master`.
5. Check the result yourself.
   - For a `code` entry, against each acceptance criterion: run the commands
     they name and confirm the facts they state. Do not rely on the subagent's
     word that they are met. If a criterion cannot be checked as written,
     treat the entry as failed and say which one.
   - For a merge you started: also confirm no conflict markers remain. If
     every check passes, finish it with `git add -A` and
     `git commit --no-edit`; if that fails, for example on a pre-commit hook,
     do not bypass it, and treat the entry as failed. On failure,
     `git merge --abort`, so the branch is as it was. A criterion that needs
     the merge to be on origin cannot be checked; pushing is left for me.
   - For an `investigate` entry: confirm the report addresses what the
     `Investigate:` line asks, either answering it or saying what blocks an
     answer, and spot-check its claims against the code. If there is a spike,
     run it as the report says and confirm it shows what is claimed. A report
     that does neither is a failure.
   - For leftovers: look at this session's task list for background tasks or
     monitors the subagent left running, and stop them. For a read-only
     entry, confirm `git status --porcelain` shows nothing new.
   - For a spike branch the subagent left unchanged: switch back to the branch
     noted in step 3 and, if you created the spike branch in this run, delete
     it. The entry then has no branch.
6. Record the outcome. `show` the entry again first for the current line.

   The outcome is in two parts. The reason passed to `set-state` goes in the
   logbook and is one or two sentences at most: the outcome, and the branch or
   that there is none. Everything else goes in the body, written with
   `append-body` before the `set-state`: what changed, how each criterion was
   checked, what is left for me to verify, files resolved by hand, how a
   check failed. Skip the body when the reason already says it all. Say in
   the body if the criteria came from Linear. Do not say anywhere whether the
   work is committed, since the `wip` commit comes later and I rewrite it; the
   one exception is a merge.

   Pass `--from DOING` on each `set-state`, so an entry I moved by hand in the
   meantime is not overwritten; if it fails, tell me what you would have
   recorded.
   - Passed, for a `code` entry: `append-body` the details under a `Result:`
     line, then `set-state REVIEW "<branch; what was done, in a sentence>"`.
     Anything about this entry that could not be verified, such as behaviour
     against a real external service, goes in the body and not in a new todo;
     checking it is my review. For a merge, the reason says it is committed
     locally and not pushed.
   - Passed, for an `investigate` entry: `append-body` the report under a
     `Findings:` line, with the unknowns, the recommendation, and the
     proposed criteria under a `Proposed acceptance criteria:` line. Never
     write a line starting `Acceptance criteria:`; I promote them. Then
     `set-state REVIEW "<spike branch or none; the answer, in a sentence>"`.
   - Failed: `append-body` what was tried and how the check failed under an
     `Attempt:` line, then `set-state TODO "<branch; which check failed>"`.
   - Blocked on someone else, or on access you may not use:
     `set-state WAIT "<who or what it is waiting on; branch>"`.
   - Separate work the subagent came across: `add-todo "<heading>" --tags
     work` with enough body to stand alone. Only for work that is outside
     this entry and could be done or dropped independently of it; never for
     finishing, testing, or verifying this entry, and never for the work an
     investigation recommends, which I decide on after reading it. These land
     in my inbox as `TODO`; that is intended.

   Never set `DONE`. I close entries.
7. Tell me in one line: the heading, the branch if any, and the outcome.
8. Commit, then continue or stop.
   - If the repo has changes and is on a branch you switched to for an entry
     in step 3, commit them there: `git add -A`, then commit with the message
     `wip` and nothing else. Do this whether or not another entry is waiting,
     and whatever the outcome; a failed attempt is kept on its branch, not
     reverted. Never push. If the commit fails, for example on a pre-commit
     hook, do not bypass it; tell me and end the loop.
   - If the repo has changes and is on any other branch, they are mine: never
     commit them. This covers a read-only `investigate` entry and a branch I
     switched to while you worked.
   - Run `org-query next agent` again.
   - Queue empty: under `/loop`, check again in 5 minutes, repeating this
     step; say nothing on an empty check. After an hour of empty checks in a
     row, say so and end the loop. Run on its own, say the queue is empty and
     stop.
   - Another entry is waiting: if the repo still has changes, change nothing,
     tell me, and end the loop. Otherwise go to step 1.

   Whenever you stop or end the loop:
   - An entry must not be left in `DOING`; record an outcome first. The one
     exception is `org-query` failing because the Emacs server is down, which
     ends the loop at once.
   - If you switched branches and the repo is clean, switch back to the branch
     it started on. If it is not clean, leave it and tell me which branch it
     is on.
