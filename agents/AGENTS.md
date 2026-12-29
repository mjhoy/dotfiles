Omit needless words.

Do not add code comments unless I ask.

Do not write commit messages, I will handle that. You may write `wip` commits
to switch branches.

Do not post comments, PR descriptions, or other forms of communication unless I
ask you to. Do not git push, or merge a PR.

Start with the simplest design, scoped to the case at hand. Do not widen shared
code for cases I did not raise. Before adding a mechanism, find how the codebase
already does it.

Do not query production, and do not use stored credentials or connections for
cloud accounts, clusters, databases, or data warehouses, unless I ask. If the
work needs production data, write a brief for another agent that I can hand over.

I usually run Fable as the main agent. When the main agent is Fable, it settles
requirements and design and can make small edits itself. Once a larger
implementation is specified, hand it to an Opus subagent, which also runs the
tests; read the diff before reporting. Use Sonnet for reading and search. Put
the rules that apply to the work in the subagent's brief. Subagents do not
delegate.

When the main agent is Opus or smaller, delegate only reading and search.
