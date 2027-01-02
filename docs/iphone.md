# The iPhone app

The iPhone app does what the Mac app does, behind Face ID or the device
passcode. There is no download: you build it yourself with Xcode.

<img alt="The start screen with the groups" src="iphone-list.png" width="260"> <img alt="A secret with its value hidden, its versions and its access list" src="iphone-detail.png" width="260">

## Requirements

- An iPhone with iOS 27 or newer and a passcode, connected to your tailnet with
  the Tailscale app
- A Mac with [Xcode 27 or newer](https://developer.apple.com/xcode/system-requirements/)
  and `xcodegen` (`brew install xcodegen`)
- An Apple Account, added in Xcode's settings. With a free one you have to
  install the app again [every 7 days](https://developer.apple.com/support/compare-memberships).

## Build and install

1. Clone the repo and change two values in `project.yml`:

   | Setting | Where | Change to |
   |---|---|---|
   | `DEVELOPMENT_TEAM` | `settings` › `base` | Your team ID |
   | `PRODUCT_BUNDLE_IDENTIFIER` | `targets` › `SetecPhone` | An identifier of your own, such as `com.example.setec-ui` |

   If you do not know your team ID, do step 2, pick your team in Xcode under
   *Signing & Capabilities* of the target `SetecPhone`, and read it with
   `grep DEVELOPMENT_TEAM SetecUI.xcodeproj/project.pbxproj`. It is the one that
   differs from the ID in `project.yml`.

2. Run `make project`, then `open SetecUI.xcodeproj`. `make project` overwrites
   changes made only in Xcode, so keep both values in `project.yml`.
3. Connect the iPhone and turn on
   [Developer Mode](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device).
4. Choose the scheme `SetecPhone` and your iPhone, then *Product › Run*. If iOS
   does not trust the developer yet, allow it in Settings › General › VPN &
   Device Management.
5. Open the app and enter the address of your setec server.

To update, run `git pull --rebase --autostash`, which keeps your two values,
then `make project` and *Product › Run* again.
