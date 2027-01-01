The instructions for this repository are in [`CLAUDE.md`](CLAUDE.md). Read it
before any work and follow it.

`.claude/settings.json` runs these steps for Claude Code; any other agent runs
them itself:

- `scripts/setup` at the start of a session,
- `scripts/lint` before every commit, and `scripts/test` where Xcode is
  installed,
- no push to `main` and no force push.

Codex branches are named `codex/<topic>`.

## Review guidelines

Judge a pull request by the rules in [`REVIEW.md`](REVIEW.md). A violation of
rules 3 to 7 is at least P1.
