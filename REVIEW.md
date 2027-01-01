# Review rules

The review workflow reads this file from `main`. Nobody reads the code before
it merges, and the app acts with its user's rights on every secret in the
store, so the verdict is the last judgement on it.

## Verdict

`request_changes` when any of these holds; otherwise `approve`.

1. **An acceptance criterion has no test**, or its test does not exercise what
   the criterion states. A criterion about layout or appearance, which no test
   can state, is met by a screenshot or a named manual step in the PR text.
   Documentation and workflow changes need no test, but the PR text says how
   they were checked.
2. **The PR text claims test output it does not show**, or the shown output
   does not come from the tests the PR names.
3. **A secret value can leave the process** other than to the setec server the
   user named or to the pasteboard on the user's action: a file, `UserDefaults`,
   the keychain, a log line, an error message, `DebugServer`, a crash report.
   The Tailscale OAuth client goes to `api.tailscale.com` and nowhere else.
4. **The app contacts a new host**, or gains a dependency, an entitlement or a
   build script that the PR text does not name as its goal.
5. **A write happens without the user asking for it**, or a write is reported as
   done without re-reading it (`SecretStore.Unconfirmed`), or a protection goes:
   reveal hides after 20 s, a copied value is cleared and marked concealed, a
   delete asks for confirmation.
6. **A check is weakened**: a test deleted or skipped without a replacement,
   anything under `scripts/` or `tools/` that a check runs, the hooks or deny
   rules in `.claude/settings.json`, this file, or anything under `.github/`
   loosened. The environment `release` and its secrets are used by
   `release.yml` only, the environment `testflight` by `testflight.yml` only.
7. **A secret, token, password, internal host name or real secret name is
   committed**, or logged. The repo, its Actions logs and its issues are public.
8. **The change is a correctness bug you can name**: a code path that returns
   a wrong result, leaks a resource, or ignores an error the caller depends on.

Style, naming and structure preferences are not blockers. Mention them in the
summary if they matter; do not request changes for them.

## Summary

The owner reads the summary, not the diff. Write it in plain language:

- what the PR changes, in one or two sentences, as the user of the app sees it
- the verdict and, for `request_changes`, each blocker with file and line and
  what would resolve it
- anything the owner has to do or check by hand
