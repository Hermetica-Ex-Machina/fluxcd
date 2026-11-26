# Git hooks

A git hook is a script that git runs before an action. This repository keeps its hooks in the `.githooks` folder. Git never copies the default hook folder `.git/hooks` into a clone (a full copy of the repository). The scripts in `.githooks` travel with the repository.

## Install the hooks

Git looks for hooks in the hidden `.git/hooks` folder by default. Run one command to point it at the shared folder.

1. Run `git config core.hooksPath .githooks` in the top folder of your clone.
2. Run `git config --get core.hooksPath`. Make sure that the command prints `.githooks`.

You must run the first command on every clone. The setting stays on one machine and does not travel with the repository. A teammate who clones the repository runs the same two commands.

## How the hooks check files

Git calls a hook at two times:

- `pre-commit`: before each commit (a saved set of file changes). The hook tests the staged files, which are the files that you added to that commit.
- `pre-push`: before each push (the transfer of commits to the remote server). The hook tests every tracked YAML file.

Both hooks call the same checker script, `.githooks/lib/check-sops.sh`. The script tests every YAML document in its list of files. It stops the commit or push when a test fails.
