# shellcheck shell=bash
# Sourced by scripts/setup, scripts/lint and scripts/test. Not executable.
#
# SwiftFormat and SwiftLint are pinned, because lint is a required check: an
# unpinned formatter turned `main` red without a commit when Homebrew moved on.
# The checksums are the digests GitHub reports for the release assets.

cd "$(dirname "${BASH_SOURCE[0]}")/../.." || exit 1

SWIFTFORMAT_VERSION=0.64.8
SWIFTLINT_VERSION=0.65.1
TOOLS_DIR="$PWD/.tools"

# The Linux archive holds two builds. `swiftlint` needs the sourcekitd of an
# installed Swift toolchain and aborts without one; the static build runs alone
# and skips the rules that need it (`statement_position`), which the check on
# macOS still applies.
SWIFTLINT_BINARY=swiftlint-static

case "$(uname -s)-$(uname -m)" in
  Darwin-*)
    SWIFTLINT_BINARY='swiftlint*'
    SWIFTFORMAT_ASSET=swiftformat.zip
    SWIFTFORMAT_SHA256=0e72c4bbd35c795723fcb1d9baf672eecac1a9569fed1bd8afc2f79f0c0ce67b
    SWIFTLINT_ASSET=portable_swiftlint.zip
    SWIFTLINT_SHA256=c1e429b0599cf1b516f369a2d9ec04eaf0e436f3c12b637df8851fa52ff694d0
    ;;
  Linux-x86_64)
    SWIFTFORMAT_ASSET=swiftformat_linux.zip
    SWIFTFORMAT_SHA256=948ceac1e546861725c884027d67af936ceeea0e28ef52d269893e625559ce32
    SWIFTLINT_ASSET=swiftlint_linux_amd64.zip
    SWIFTLINT_SHA256=caeed6f4a679c35539ffaf124f6c4ab4a8416917f7d8796279dc52b74026059d
    ;;
  Linux-aarch64)
    SWIFTFORMAT_ASSET=swiftformat_linux_aarch64.zip
    SWIFTFORMAT_SHA256=ea69b64331f3ea01a508198fee2eb62c1888ac2af1e20e07a3b85458428db996
    SWIFTLINT_ASSET=swiftlint_linux_arm64.zip
    SWIFTLINT_SHA256=9ffa52f478e6d8eb485d37d14715ffac90abc81c58f3370d598bf75be05605f8
    ;;
  *) echo "no pinned tools for $(uname -s) $(uname -m)" >&2; exit 1 ;;
esac

SWIFTFORMAT="$TOOLS_DIR/swiftformat-$SWIFTFORMAT_VERSION"
SWIFTLINT="$TOOLS_DIR/swiftlint-$SWIFTLINT_VERSION"

step() { printf '\n==> %s\n' "$*"; }
