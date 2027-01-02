# setec-ui

A native macOS and iPhone app for [setec](https://github.com/tailscale/setec),
Tailscale's secrets service, which today is driven only by the `setec` CLI. It
covers the read-and-rotate workflow: find a secret by group, filter or search,
reveal and copy its value, publish a new version, roll back by activating an
older one, delete a version or a whole secret, copy or move a secret to another
name, and see which tailnet principals hold which grant.

The app talks to a setec server over the tailnet. Identity comes from the local
`tailscaled`, so there is no login screen and no token to enter.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshot-dark.png">
  <source media="(prefers-color-scheme: light)" srcset="docs/screenshot-light.png">
  <img alt="Setec UI: the namespace sidebar, the secret list, and a secret's value panel, version list and access matrix" src="docs/screenshot-light.png">
</picture>

## Install

```bash
brew tap meltforce/tap
brew trust meltforce/tap
brew install --cask setec-ui
```

The middle line is not optional: Homebrew refuses to load a cask from a
third-party tap until the tap is trusted, and says so on `brew info` already.

That is the path to prefer: `brew upgrade` then keeps the app current, and it
needs no flags — the app carries no self-updater, so Homebrew does not skip it
the way it skips a cask that declares `auto_updates true`. The cask is bumped by
the release workflow, so it names a version as soon as that version exists.

The alternative is the [latest release](https://github.com/meltforce/setec-ui/releases/latest):
a signed and notarized DMG to open and drag to Applications. Either way the app
needs macOS 26.2 or newer — it is universal, Apple silicon and Intel — and a
setec server named in Settings on first launch.

Building it yourself needs neither: `make run` for a Debug build, `make dmg` for
the same disk image the release carries.

## iPhone

The iPhone app covers the same workflow, behind Face ID, on iOS 27 or newer. You
build and install it yourself with Xcode and your own Apple Account:
[`docs/iphone.md`](docs/iphone.md) has the steps.

<img alt="The iPhone app's start screen with the groups" src="docs/iphone-list.png" width="260"> <img alt="A secret on the iPhone with its value hidden, its versions and its access list" src="docs/iphone-detail.png" width="260">

The pictures show the demo with invented data.

## The access matrix and the two entries it reads

The grant matrix in the detail column does not come from setec — setec has no
endpoint that returns policy — but from the Tailscale control API, which needs
a credential of its own: a **read-only OAuth client** carrying the
`policy_file:read` scope and nothing else.

That credential lives in the same setec store the app is pointed at, under two
entries the app reads by name:

| Entry | Holds |
|---|---|
| `setec-ui/ts-client-id` | The OAuth client ID |
| `setec-ui/ts-client-secret` | The OAuth client secret |

Both names are settings (Settings › Access matrix), so a store that keeps them
elsewhere is a change of two fields rather than a fork. **Leaving either field
empty switches the matrix off** and changes nothing else: the list, the
versions and every action keep working, and the section says "switched off"
rather than reporting an error.

To create the client: Tailscale admin console › Settings › OAuth clients, one
scope, `policy_file:read`, read access. Put the two halves into setec under the
names above. A Tailscale **auth key** is not a substitute — it registers a node
and answers 401 against this API.

## Layout

| Path | Holds |
|---|---|
| `design/` | The design handoff this app is built from: `handoff.md` is the specification, `api.md` the upstream API reference, `Setec Mac App.dc.html` plus `support.js` the interactive HTML prototype. A reference for look and behaviour, not code to port. |
| `App/Design/` | The handoff's token list as Swift: palette (light and dark), type scale, button styles, section header, API preview panel. |
| `App/Features/` | `SecretStore` with the list, the selection and everything derived from them; the name rules and the value generator; the access models. |
| `App/Shell/` | The window: toolbar, sidebar, list, detail with its three sections, status bar. Each column opens with a shared 38-point header, so the three start on one line. |
| `App/Sheets/` | New secret, New version, Delete secret, Delete version — all four in the same chrome. |
| `Services/` | The setec client, the tailnet policy client, the tailnet identity, the pasteboard, the logger, `DebugServer` and `DemoServer`, an invented store inside the process (both DEBUG builds only). |
| `PhoneTests/` | The iPhone app's unit tests. They run in the simulator, from `scripts/screenshots`. |
| `Phone/` | The iPhone app, target `SetecPhone`, for iOS 27. It lists, searches, reveals and copies, behind Face ID, and writes as the Mac app does. It reaches setec through the Tailscale app on the iPhone. `--demo` (DEBUG builds only) starts it on invented data. |
| `Resources/` | `Info.plist` and `App.entitlements` are generated from `project.yml` by `make project` and are gitignored. |
| `project.yml` | The project definition. `*.xcodeproj` is generated from it and never committed. |
| `tools/` | `check-workflow.sh`, which parses every workflow `run:` block with `/bin/bash -n`. |
| `docs/` | `iphone.md`, how to build and install the iPhone app, and its two screenshots, which the README shows too; and the two Mac screenshots, one per appearance. `<picture>` in the README picks by `prefers-color-scheme`. |
| `scripts/` | `setup`, `lint` and `test`, which the checks call; `screenshots`, which photographs the iPhone app's demo in a simulator; `testflight/`, which archives the iPhone app and uploads it; `codex-gate.sh`, the rule behind the check `codex`; `package.sh`, which builds the signed, notarized DMG for `make dmg`, `make notarize` and the release workflow. |
| `.github/workflows/` | `ci.yml`, `claude-review.yml` and `codex-gate.yml`, the checks a pull request needs; `release.yml`, which builds and publishes the DMG; `testflight.yml`, which uploads the iPhone app to TestFlight. |

## What runs outside this checkout

- **A setec server**, reached over the tailnet and named by `SETEC_SERVER` or
  the Settings field. Nothing here configures one, and the app carries no
  default.
- **The Tailscale control API** at `api.tailscale.com`, for
  [the access matrix](#the-access-matrix-and-the-two-entries-it-reads) alone.
  Every other part of the app works without it.
- **The `tailscale` CLI**, run once per launch for the identity shown in the
  toolbar. Without it the toolbar says "Identity unknown" and nothing else
  changes.
- **Xcode**, and `xcodegen`, `create-dmg` and the optional `xcbeautify`, which
  `make` calls by name. SwiftFormat and SwiftLint come pinned through
  `scripts/setup`:

  ```bash
  brew install xcodegen create-dmg xcbeautify
  ```

`make install` copies a Release build to `/Applications/Setec UI.app` — the
path for someone who builds the app rather than downloading it.

## Getting started

```bash
make run        # build Debug, launch, wait for the window
make check      # lint, build, unit tests — run this after a change
make verify     # check plus the UI tests — run this before make install
```

## Releases

**Versions are dates**, `YYYY.MM.DD`, tagged with a leading `v`. A second
release on the same day adds a fourth component, `2026.09.21.2`: the app keeps
`2026.09.21` as its version — `CFBundleShortVersionString` takes three
integers and no more — and carries the counter as its build number.

A release is a run of `.github/workflows/release.yml` on `main`:

```bash
gh workflow run release.yml -f version=2026.09.21 -f publish=true
```

It builds both architectures on a macOS runner, signs with the Developer ID of
the team `project.yml` names, notarizes, staples, packages a DMG, creates the
tag and the release page with the SHA-256, and updates the Homebrew cask. The
input sets the version for that build, so `project.yml` does not have to be
bumped first — the value there is what a local build carries. Pushing a tag
starts nothing: the signing credentials are available to runs on `main` only.

Every release page carries the DMG as its asset, the checksum and the
Gatekeeper assessment to compare it against; `releases/latest` always points at
the newest one, which is what the Download section above links.

The same DMG is built locally by `make dmg` (signed) and `make notarize`
(signed, notarized and stapled — needs a notarytool keychain profile named
`notary`). Both run `scripts/package.sh`, which is what the workflow runs.

Without `publish=true` the workflow builds and signs, leaves the DMG as a run
artifact and creates no release.

## Contributing

Work happens on GitHub through pull requests. One merges into `main` once
`test`, `lint`, `review` (Claude) and `codex` (a clean Codex review of the head
commit) are green; [`REVIEW.md`](REVIEW.md) holds the rules both reviews use.

## Documents

| File | Holds |
|---|---|
| [`CLAUDE.md`](CLAUDE.md) | Conventions and gotchas for working in this repo. |
| [`ROADMAP.md`](ROADMAP.md) | Open work. |
| `archive/` | Former decision log and postmortems, frozen. |
