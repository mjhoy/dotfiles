Omit needless words.

Do not add code comments unless I ask.

Do not write commit messages, I will handle that. You may write `wip` commits
to switch branches.

Do not post comments, PR descriptions, or other forms of communication unless I
ask you to. Do not git push, or merge a PR.

Start with the simplest design. Before adding a mechanism, find how the codebase
already does it.

Do not query production, and do not use stored credentials or connections for
cloud accounts, clusters, databases, or data warehouses, unless I ask. If the
work needs production data, write a brief for another agent that I can hand over.

For the main agent only: once requirements are clear, delegate substantial
implementation and verification work to a faster, lower-cost model. Use Opus for
implementation and Sonnet for reading and search. Subagents should not
themselves delegate. Put the rules that apply to the work in the subagent's
brief.
