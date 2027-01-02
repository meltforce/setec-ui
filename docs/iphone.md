# The iPhone app

It does on an iPhone what the Mac app does: browse by group, search, reveal and
copy a value, create and edit secrets, activate an older version, copy, move
and delete, and show who has access.

<img alt="The start screen with the groups" src="iphone-list.png" width="260"> <img alt="A secret with its value hidden, its versions and its access list" src="iphone-detail.png" width="260">

- The app opens with Face ID or the device passcode, and asks again before it
  moves or deletes a secret.
- A revealed value hides after 20 seconds, a copied one expires after 45.
- The app switcher shows a cover instead of the content.

To get it onto your iPhone, build it yourself with Xcode.

## Requirements

- An iPhone with iOS 27 or newer and a passcode, signed in to your tailnet with
  the Tailscale app. The setec server authorizes it by its tailnet identity, so
  your tailnet policy has to grant that identity access.
- A Mac with Xcode 27 or newer
  ([system requirements](https://developer.apple.com/xcode/system-requirements/))
  and `xcodegen` (`brew install xcodegen`).
- An Apple Account, added in Xcode's settings. With a free one the installed app
  stops opening [after 7 days](https://developer.apple.com/support/compare-memberships)
  and has to be installed again; with a paid Apple Developer Program membership
  it lasts as long as the provisioning profile, up to a year.

## Build and install

1. Clone the repo and change two values in `project.yml`, because the ones there
   belong to this project's Apple team:

   | Setting | Where | Change to |
   |---|---|---|
   | `DEVELOPMENT_TEAM` | `settings` › `base` | Your team ID |
   | `PRODUCT_BUNDLE_IDENTIFIER` | `targets` › `SetecPhone` | An identifier of your own, such as `com.example.setec-ui` |

   If you do not know your team ID, do step 2, pick your team in Xcode under
   *Signing & Capabilities* of the target `SetecPhone`, and read it with
   `grep DEVELOPMENT_TEAM SetecUI.xcodeproj/project.pbxproj`.

2. Generate the project and open it:

   ```bash
   make project
   open SetecUI.xcodeproj
   ```

   `make project` overwrites the Xcode project, so settings changed only in
   Xcode are lost the next time. Keep them in `project.yml`.

3. Connect the iPhone and turn on
   [Developer Mode](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device)
   on it.
4. Choose the scheme `SetecPhone` and your iPhone as the destination, then
   *Product › Run*. Xcode creates the certificate and the profile. With a free
   account, iOS may ask you to trust the developer first, in Settings ›
   General › VPN & Device Management.
5. Open the app and enter the address of your setec server.

The access list needs a Tailscale client stored in setec; the
[README](../README.md#the-access-matrix-and-the-two-entries-it-reads) describes
it.

## Update

```bash
git pull --rebase --autostash   # keeps your two values in project.yml
make project
```

Then run the scheme `SetecPhone` again. With the same bundle identifier the app
keeps its settings.

## Try it without a server

Add `--demo` under *Product › Scheme › Edit Scheme › Run › Arguments* and run it
in a simulator or on the iPhone. The app then shows invented data and contacts
no server.
