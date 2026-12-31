#!/bin/bash
# Builds, packages, tags and publishes a Coffinate release (GitHub Release + diegobit/homebrew-tap).
#
# Usage:
#   ./release.sh 0.1.0 [--notes "Release notes"] [--tap-dir ~/code/dg/homebrew-tap] [--no-publish]
set -euo pipefail
cd "$(dirname "$0")"

export BLOOD_TOOLCHAIN="${BLOOD_TOOLCHAIN:-0.0.28}"

usage() {
  echo "Usage: ./release.sh <version> [--notes TEXT] [--tap-dir DIR] [--tap-repo OWNER/REPO] [--no-publish]" >&2
  exit 2
}

[ $# -ge 1 ] || usage
raw_ver="$1"; shift
ver="${raw_ver#v}"
if ! printf '%s' "$ver" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+([+-][0-9A-Za-z.-]+)?$'; then
  echo "release.sh: invalid version '$raw_ver' (expected X.Y.Z)" >&2
  exit 2
fi

notes=""
tap_dir="${COFFINATE_TAP_DIR:-$HOME/code/dg/homebrew-tap}"
tap_repo="${COFFINATE_TAP_REPO:-diegobit/homebrew-tap}"
publish=1

while [ $# -gt 0 ]; do
  case "$1" in
    --notes) [ $# -ge 2 ] || usage; notes="$2"; shift 2 ;;
    --tap-dir) [ $# -ge 2 ] || usage; tap_dir="$2"; shift 2 ;;
    --tap-repo) [ $# -ge 2 ] || usage; tap_repo="$2"; shift 2 ;;
    --no-publish) publish=0; shift ;;
    -h|--help) usage ;;
    *) echo "release.sh: unknown option '$1'" >&2; usage ;;
  esac
done

tag="v$ver"
archive_name="Coffinate-${tag}-arm64.zip"
archive_path="build/$archive_name"
sha_path="${archive_path}.sha256"

if [ "$publish" -eq 1 ]; then
  if [ -n "$(git status --porcelain)" ]; then
    echo "release.sh: working tree is not clean; commit or stash changes first" >&2
    exit 1
  fi
  branch=$(git rev-parse --abbrev-ref HEAD)
  if [ "$branch" != "main" ]; then
    echo "release.sh: expected branch 'main', got '$branch'" >&2
    exit 1
  fi
  if git rev-parse "$tag" >/dev/null 2>&1; then
    echo "release.sh: git tag '$tag' already exists" >&2
    exit 1
  fi
fi

# 1. Sync version across package.blood, src/core/version.blood, and app/Info.plist
prev_ver=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" app/Info.plist)
prev_build=$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" app/Info.plist)
if [ "$prev_ver" != "$ver" ]; then
  next_build=$((prev_build + 1))
else
  next_build="$prev_build"
fi

python3 - "$ver" <<'PY'
import re, sys
ver = sys.argv[1]

with open("package.blood", "r", encoding="utf-8") as f:
    pkg = f.read()
pkg_new, n = re.subn(r'(version:\s*")[^"]+(")', rf'\g<1>{ver}\g<2>', pkg, count=1)
assert n == 1, "version not found in package.blood"
with open("package.blood", "w", encoding="utf-8") as f:
    f.write(pkg_new)

with open("src/core/version.blood", "w", encoding="utf-8") as f:
    f.write('/// Single source of truth for the app and CLI version. Updated by `release.sh`.\n'
            'namespace core\n\n'
            f'pub const VERSION: str = "{ver}"\n')
PY

/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $ver" app/Info.plist
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $next_build" app/Info.plist

# 2. Verify unit tests and build release app bundle
echo "==> Running blood test (v$ver, build $next_build)"
blood test

echo "==> Building build/Coffinate.app"
./build.sh build/Coffinate.app

built_ver=$(build/Coffinate.app/Contents/MacOS/coffinate --version)
if [ "$built_ver" != "coffinate $ver" ]; then
  echo "release.sh: built binary reported '$built_ver', expected 'coffinate $ver'" >&2
  exit 1
fi
plist_ver=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" build/Coffinate.app/Contents/Info.plist)
if [ "$plist_ver" != "$ver" ]; then
  echo "release.sh: bundle Info.plist reported '$plist_ver', expected '$ver'" >&2
  exit 1
fi
codesign --verify --deep --strict build/Coffinate.app

# 3. Package with ditto (preserves macOS bundle metadata, symlinks and ad-hoc signature)
echo "==> Packaging $archive_path"
rm -f "$archive_path" "$sha_path"
ditto -c -k --sequesterRsrc --keepParent build/Coffinate.app "$archive_path"
sha=$(shasum -a 256 "$archive_path" | awk '{print $1}')
printf '%s  %s\n' "$sha" "$archive_name" > "$sha_path"
echo "    sha256: $sha"

# Check the actual download, including both helper executables.
check_dir=$(mktemp -d build/package-check.XXXXXX)
trap 'rm -rf "$check_dir"' EXIT
ditto -x -k "$archive_path" "$check_dir"
bundle="$check_dir/Coffinate.app"
codesign --verify --deep --strict "$bundle"
minimum=$(plutil -extract LSMinimumSystemVersion raw "$bundle/Contents/Info.plist")
for exe in "$bundle"/Contents/MacOS/*; do
  target=$(otool -l "$exe" | awk '/minos/ {print $2}')
  if [ "$target" != "$minimum" ] || [ "$(lipo -archs "$exe")" != arm64 ]; then
    echo "release.sh: $exe must target arm64 macOS $minimum (found $target)" >&2
    exit 1
  fi
done

write_cask() {
  cat > "$1" <<EOF
cask "coffinate" do
  version "$ver"
  sha256 "$sha"

  url "https://github.com/diegobit/coffinate/releases/download/v#{version}/Coffinate-v#{version}-arm64.zip"
  name "Coffinate"
  desc "Keep your Mac awake from the menu bar"
  homepage "https://github.com/diegobit/coffinate"

  depends_on arch: :arm64
  depends_on macos: :sonoma

  app "Coffinate.app"
  binary "#{appdir}/Coffinate.app/Contents/MacOS/coffinate"

  uninstall quit: "com.diegobit.coffinate"

  zap trash: "~/Library/Application Support/Coffinate/settings.json"

  caveats <<~EOS
    Coffinate requires macOS $minimum or later on Apple silicon.
    Before uninstalling, Disconnect Claude Code and Codex in Settings,
    turn off Night Shift and closed-lid mode, then quit Coffinate.
    If you installed helpers, run this before removing the app and retry on error:
      "#{appdir}/Coffinate.app/Contents/Resources/setup.sh" --remove
    Uninstall leaves hooks and helpers in place. Zap only removes settings.json.
    The app is ad-hoc signed. If Gatekeeper blocks the first launch, run
      xattr -cr "#{appdir}/Coffinate.app"
  EOS
end
EOF
}
write_cask build/coffinate.rb

if [ "$publish" -eq 0 ]; then
  echo "==> Done (--no-publish): $archive_path and build/coffinate.rb"
  exit 0
fi

# 4. Commit version bump (if any), tag and push
if [ -n "$(git status --porcelain package.blood src/core/version.blood app/Info.plist)" ]; then
  git add package.blood src/core/version.blood app/Info.plist
  git commit -m "Release $tag"
fi
git tag -a "$tag" -m "Coffinate $tag"
git push origin main "$tag"

# 5. Create GitHub Release with the archive and checksum
echo "==> Creating GitHub Release $tag"
if [ -n "$notes" ]; then
  gh release create "$tag" "$archive_path" "$sha_path" \
    --title "Coffinate $tag" \
    --notes "$notes"
else
  gh release create "$tag" "$archive_path" "$sha_path" \
    --title "Coffinate $tag" \
    --generate-notes
fi

# 6. Update Homebrew Tap cask
echo "==> Updating $tap_repo ($tap_dir)"
if [ ! -d "$tap_dir/.git" ]; then
  git clone "git@github.com:${tap_repo}.git" "$tap_dir"
fi

mkdir -p "$tap_dir/Casks"
cp build/coffinate.rb "$tap_dir/Casks/coffinate.rb"

(
  cd "$tap_dir"
  git add Casks/coffinate.rb
  if [ -n "$(git status --porcelain Casks/coffinate.rb)" ]; then
    git commit -m "coffinate $ver"
    git push origin main
  fi
)

echo "==> Released Coffinate $tag and updated $tap_repo"
