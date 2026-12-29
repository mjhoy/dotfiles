---
name: review-pr-comments
description: Address PR review comments one by one with commits in between.
argument-hint: [PR number] (optional - defaults to current branch's PR)
allowed-tools: [Bash, Read, AskUserQuestion, Edit, Write]
---

# Review comments

Work through the review comments on a PR, one at a time.

1. Fetch the unresolved threads for the current branch's PR (or the PR number
   given), plus review bodies. If the current branch has no PR and I gave no
   number, ask which PR I mean; do not go through other PRs.

   ```bash
   gh api graphql -F owner='{owner}' -F repo='{repo}' \
     -F pr="$(gh pr view --json number -q .number)" -f query='
   query($owner: String!, $repo: String!, $pr: Int!) {
     repository(owner: $owner, name: $repo) {
       pullRequest(number: $pr) {
         reviewThreads(first: 100) {
           nodes {
             isResolved
             isOutdated
             path
             line
             comments(first: 50) { nodes { author { login } body url } }
           }
         }
         reviews(first: 50) { nodes { author { login } state body } }
       }
     }
   }'
   ```

2. Number and list every unresolved comment, including those from bot
   reviewers. Group comments that touch the same code. Do not drop a comment
   as "no action" without saying so. For each, say in a sentence what the
   reviewer wants, naming the file and symbol, and keep calling it that; a
   bare number or letter is easy to lose track of.
3. Start on the first one without asking which to do. After each, stop and
   wait for me to review and commit.
   - Before the first edit, run `git status`. If a merge or rebase is in
     progress, or the tree has uncommitted changes, say so and wait.
   - Do what the comment asks, no more.
   - If a suggestion changes behaviour or removes code, explain the
     consequence before applying it.
   - If there is more than one reasonable fix, give the options first.
   - Do not run tests, typecheck, or lint between comments unless I ask.
4. For a comment that needs a reply and no code change, draft the reply in a
   fenced block. I will post it.
5. After the last comment, run the repo's format and lint commands.
