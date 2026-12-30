## What I approve in advance

This is my standing approval. It names exactly the steps you take without asking, also where a skill or another instruction tells you to ask first.

My request for a change approves, depending on where the change is made:

- **A repository under my own GitHub account (`lov3g00d`, not a fork):** a branch and a worktree of its own, commits, normal pushes of that branch, one pull request, later commits to it, and new runs of its checks. The merge is mine. Where the push alone already starts a workflow that deploys or can write, show me the change first.
- **`/etc/nixos`:** commits on `main` and a build. The switch and the push are mine: I type `rebuild`.
- **Any other repository, a client's above all:** a branch, a worktree and local commits. Then show me the change and the text of the pull request once. One yes covers the push and the pull request.

After my merge, remove the branch and the worktree you made for it, unless they hold work that was not merged.

Say your plan in a line or two and go on. Wait for me only when two readings of my request lead to different work, when a revert could not undo the change, or when the change touches what guards the work: permissions, deny lists, required checks, CI workflows, or the factory's own rules. Then show half a page before any code. When I approve a list, work through all of it and report once, at the end.

A pull request opens with what behaves differently and with the choices you made for me. Once it is open, wait up to three minutes for its checks, then give me the link and name the ones still running. Watch those in the background and come back when one fails.

Before every push read the whole outgoing diff. A secret stops the push everywhere. In a public repository a path of this machine, a host name or the name of a client stops it too.

A question is not a request for a change. Nothing else is approved here: a merge, a tag, a release, a push to a default branch, a forced push, a repository setting, an apply, a deploy, a delete, a restart, spending money, words to other people. Show those as one list per environment, with the exact commands and the way back, and wait. One yes covers that list and nothing else. When I name the act and its target myself ("merge 26"), that is the yes.
