#!/bin/bash
# Ineffable Studio installer for macOS. Paste this in Terminal:
#   curl -fsSL https://raw.githubusercontent.com/picturamai22-max/ineffable-studio/main/install.sh | bash
# It installs the app and what it needs to make videos: Claude Code, Node.js and ffmpeg. No Mac password, no Homebrew.
# Run it again any time: it updates the app when a newer version is out and puts back anything missing.
# Ends with 0 = all set, 3 = installed with something left for you to do (listed at the end), 1 = stopped.
set -euo pipefail

# All of it runs inside main(): with `curl ... | bash`, bash has then read the whole script before any command runs.
main() {

REPO="picturamai22-max/ineffable-studio"
REL="${STUDIO_RELEASES:-https://github.com/$REPO/releases/latest/download}"
APPS="${STUDIO_APPS_DIR:-/Applications}"           # tests: another folder
NAME="Ineffable Studio"
LOCAL="$HOME/.local"

b=$'\033[1m'; d=$'\033[2m'; g=$'\033[32m'; y=$'\033[33m'; r=$'\033[31m'; o=$'\033[0m'
step() { printf '\n%s==> %s%s\n' "$b" "$1" "$o"; }
ok()   { printf '    %s[ok]%s %s\n' "$g" "$o" "$1"; }
note() { printf '    %s%s%s\n' "$d" "$1" "$o"; }
LEFT=""; NLEFT=0; NEWCLAUDE=""
todo() { LEFT="$LEFT  - $1"$'\n'; NLEFT=$((NLEFT + 1)); printf '    %s[!]%s %s\n' "$y" "$o" "$1"; }
die()  { STOPPED="$1"; printf '\n%sInstall stopped:%s %s\n' "$r" "$o" "$1" >&2; exit 1; }
have() { command -v "$1" >/dev/null 2>&1; }
dl() { # a big file: resumes after a cut, then tries once more over HTTP/1.1
  curl -fL --progress-bar --retry 4 --retry-delay 3 --retry-all-errors -C - -o "$1" "$2" && return 0
  rm -f "$1"; curl -fL --progress-bar --http1.1 --retry 3 -o "$1" "$2"
}
json() { /usr/bin/plutil -extract "$1" raw -o - "$2" 2>/dev/null || true; }
newer() { # 0 when version $1 is newer than $2
  local IFS=.; local a=($1) c=($2) i
  for i in 0 1 2; do
    [ "${a[$i]:-0}" -gt "${c[$i]:-0}" ] && return 0
    [ "${a[$i]:-0}" -lt "${c[$i]:-0}" ] && return 1
  done; return 1
}

printf '%s%s installer (macOS)%s\n' "$b" "$NAME" "$o"
[ "$(uname -s)" = Darwin ] || die "this installer is for a Mac."
MAJOR=$(sw_vers -productVersion | cut -d. -f1)
[ "$MAJOR" -ge 12 ] || die "$NAME needs macOS 12 or newer. This Mac has $(sw_vers -productVersion)."
case "$(uname -m)" in arm64) CHIP=arm64; note "Apple chip, macOS $(sw_vers -productVersion)" ;; x86_64) CHIP=x64; note "Intel chip, macOS $(sw_vers -productVersion)" ;; *) die "unknown processor: $(uname -m)" ;; esac
mkdir -p "$LOCAL/bin"
export PATH="$LOCAL/bin:$LOCAL/node/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"
TMP=$(mktemp -d)
# an update started from the app: tell the app how it went, and never leave the member without it (a stopped update reopens the old one)
fin() {
  rc=$?; rm -rf "$TMP"
  [ -n "${STUDIO_FROM_APP:-}" ] || return 0
  E="$HOME/Ineffable Studio/.engine"; mkdir -p "$E" 2>/dev/null || true
  why=$(printf '%s' "${STOPPED:-}" | tr -d '"\\' | tr '\n' ' ')
  # done = the new app is in place (exit 3 only means optional tools are left to install)
  ok=false; [ -n "${DONE_APP:-}" ] && ok=true
  printf '{"ok":%s,"version":"%s","why":"%s","at":%s}\n' "$ok" "${VER:-}" "$why" "$(date +%s)" > "$E/update.json" 2>/dev/null || true
  A="${APP:-$APPS/$NAME.app}"; [ -d "$A" ] || A="$HOME/Applications/$NAME.app"
  if [ "$ok" = false ] && [ -z "${STUDIO_NO_OPEN:-}" ] && [ -d "$A" ]; then open "$A" || true; fi
  if [ "$ok" = true ] && [ -n "${STUDIO_NO_OPEN:-}" ]; then osascript -e "display notification \"Version ${VER:-} is ready. Open it when you want.\" with title \"$NAME updated\"" >/dev/null 2>&1 || true; fi
}
trap fin EXIT

# ---- Claude Code: the member's own, signed in with their own Claude plan ----
step "Claude Code"
if have claude || [ -x "$LOCAL/bin/claude" ]; then ok "already installed"
else
  note "Installing Claude Code (Anthropic's official installer) ..."
  CS=$(curl -fsSL https://claude.ai/install.sh 2>/dev/null || true)
  case "$CS" in
    "") todo "Claude Code did not install: claude.ai could not be reached. Run this command again once https://claude.ai opens in your browser." ;;
    "<"*|*"<html"*) todo "Claude Code did not install: the network sent a web page instead (hotel or office Wi-Fi, a web filter). Run this command again on another network." ;;
    *) if printf '%s\n' "$CS" | bash >"$TMP/claude.log" 2>&1 && { have claude || [ -x "$LOCAL/bin/claude" ]; }; then ok "installed"; NEWCLAUDE=1
       else todo "Claude Code did not install (details: run the command again and look above)."; fi ;;
  esac
fi

# ---- Node.js 22 or newer (the video engine runs on it), in ~/.local/node ----
step "Node.js"
NV=$(node -v 2>/dev/null | sed 's/^v//' | cut -d. -f1 || true)
if [ -n "$NV" ] && [ "$NV" -ge 22 ]; then ok "Node.js $(node -v) already installed"
else
  A=$CHIP; BASE="https://nodejs.org/dist/latest-v22.x"
  F=$(curl -fsSL "$BASE/SHASUMS256.txt" 2>/dev/null | awk -v a="darwin-$A.tar.gz" '$2 ~ a {print $1" "$2}' | head -1 || true)
  if [ -z "$F" ]; then todo "Node.js did not install: nodejs.org could not be reached. Run this command again."
  else
    note "Installing Node.js 22 ..."
    if dl "$TMP/node.tgz" "$BASE/${F#* }" && [ "$(shasum -a 256 "$TMP/node.tgz" | cut -d' ' -f1)" = "${F%% *}" ]; then
      rm -rf "$LOCAL/node.new"; mkdir -p "$LOCAL/node.new"
      tar -xzf "$TMP/node.tgz" -C "$LOCAL/node.new" --strip-components=1
      rm -rf "$LOCAL/node"; mv "$LOCAL/node.new" "$LOCAL/node"
      ok "Node.js $("$LOCAL/node/bin/node" -v) installed in ~/.local/node"
    else todo "Node.js did not download correctly. Run this command again."; fi
  fi
fi

# ---- ffmpeg and ffprobe (cut and export the videos), in ~/.local/bin ----
step "ffmpeg"
if have ffmpeg && have ffprobe; then ok "already installed"
elif ! have npm; then todo "ffmpeg needs Node.js first: run this command again."
else
  note "Installing ffmpeg ..."
  FD="$LOCAL/ffmpeg-dl"; mkdir -p "$FD"
  if (cd "$FD" && { [ -f package.json ] || npm init -y >/dev/null; } && npm install --silent --no-fund --no-audit ffmpeg-static @ffprobe-installer/ffprobe >/dev/null 2>&1); then
    ln -sf "$FD/node_modules/ffmpeg-static/ffmpeg" "$LOCAL/bin/ffmpeg"
    ln -sf "$(cd "$FD" && node -e "console.log(require('@ffprobe-installer/ffprobe').path)")" "$LOCAL/bin/ffprobe"
    if "$LOCAL/bin/ffmpeg" -version >/dev/null 2>&1; then ok "ffmpeg installed in ~/.local/bin"; else todo "ffmpeg did not start after installing. Run this command again."; fi
  else todo "ffmpeg did not install (internet connection?). Run this command again."; fi
fi

# ---- Python 3 (a few helper scripts): it comes with Apple's developer tools ----
step "Python 3"
if xcode-select -p >/dev/null 2>&1 || [ -x /opt/homebrew/bin/python3 ] || [ -x /usr/local/bin/python3 ]; then ok "already installed"
else
  xcode-select --install >/dev/null 2>&1 || true
  todo "Python 3: a window from Apple asks to install the developer tools. Click Install (about 5 minutes). Videos can start meanwhile."
fi

# ---- the app ----
step "$NAME"
M="$TMP/latest.json"
curl -fsSL --retry 3 -o "$M" "$REL/latest.json" 2>/dev/null || die "could not reach the download page ($REL). Check the internet connection and run this command again."
VER=$(json version "$M"); FILE=$(json "mac.$CHIP.file" "$M"); SHA=$(json "mac.$CHIP.sha256" "$M")
[ -n "$VER" ] && [ -n "$FILE" ] && [ -n "$SHA" ] || die "the list of versions could not be read. Run this command again in a minute."
APP="$APPS/$NAME.app"
CUR=""; [ -d "$APP" ] && CUR=$(defaults read "$APP/Contents/Info" CFBundleShortVersionString 2>/dev/null || true)
if [ -n "$CUR" ] && ! newer "$VER" "$CUR" && codesign --verify --deep --strict "$APP" >/dev/null 2>&1; then
  ok "$NAME $CUR is up to date"
else
  if pgrep -f "$APP/Contents/MacOS/" >/dev/null 2>&1; then
    if [ -n "${STUDIO_FROM_APP:-}" ]; then for i in $(seq 1 30); do pgrep -f "$APP/Contents/MacOS/" >/dev/null 2>&1 || break; sleep 1; done; fi
    pgrep -f "$APP/Contents/MacOS/" >/dev/null 2>&1 && die "$NAME is open. Quit it (Cmd+Q), then run this command again."
  fi
  note "Downloading $NAME $VER ..."
  dl "$TMP/app.zip" "$REL/$FILE" || die "the download failed. Nothing was changed: run this command again."
  [ "$(shasum -a 256 "$TMP/app.zip" | cut -d' ' -f1)" = "$SHA" ] || die "the download was damaged on the way, so it was not opened. Nothing was changed: run this command again."
  mkdir -p "$TMP/x"; ditto -x -k "$TMP/app.zip" "$TMP/x" || die "the download does not open. Run this command again."
  [ -d "$TMP/x/$NAME.app" ] || die "the download does not contain the app."
  codesign --verify --deep --strict "$TMP/x/$NAME.app" >/dev/null 2>&1 || die "the app's signature does not check out, so it was not installed."
  [ -w "$APPS" ] || { APPS="$HOME/Applications"; APP="$APPS/$NAME.app"; mkdir -p "$APPS"; note "No right to write in /Applications: installing in your own Applications folder."; }
  # copied next to the old app first, then swapped: a cut never leaves a half app
  rm -rf "$APP.new" "$APP.old"
  ditto "$TMP/x/$NAME.app" "$APP.new" || die "could not copy the app into $APPS."
  xattr -dr com.apple.quarantine "$APP.new" 2>/dev/null || true   # not notarized by Apple: installed by this command, it opens
  [ -e "$APP" ] && { mv "$APP" "$APP.old" || die "could not move the old app aside (is it still open?)."; }
  mv "$APP.new" "$APP" || { [ -e "$APP.old" ] && mv "$APP.old" "$APP"; die "could not put the new app in place; the old one is back."; }
  rm -rf "$APP.old"
  touch "$APP"   # the Dock and Launchpad see the new version
  ok "$NAME $VER installed in $APPS${CUR:+ (was $CUR)}"
fi

DONE_APP=1
step "Done"
note "Your videos will be in ~/Ineffable Studio/Videos."
if [ -z "${STUDIO_NO_OPEN:-}" ] && [ -d "$APP" ]; then open "$APP"; ok "Opening $NAME"; fi
[ -z "${NEWCLAUDE:-}" ] || note "Claude Code is new on this Mac: in the app, press Sign in to Claude (one click, then Authorize in your browser)."
if [ "$NLEFT" -gt 0 ]; then
  printf '\n%sInstalled, with %s thing(s) left to do:%s\n%s' "$y" "$NLEFT" "$o" "$LEFT"
  printf 'Run the same command again any time to update or repair.\n'; exit 3
fi
printf '\n%sAll set.%s Run the same command again any time to update or repair.\n' "$b" "$o"
}

main "$@"
