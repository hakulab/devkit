#!/usr/bin/env bash
set -euo pipefail

# --------------------------------------------------------------------------------------------------
# Helpers
# --------------------------------------------------------------------------------------------------

assert_output() {
  local expected="$1"
  shift
  local actual
  actual="$("$@")"
  diff -u <(printf '%s\n' "$expected") <(printf '%s\n' "$actual")
}

setup_pkg() {
  local pkg="$1"
  mkdir -p "$pkg/node_modules/.bin"
  printf '{}\n' >"$pkg/package.json"
  install -m 755 "$STUB" "$pkg/node_modules/.bin/eslint"
}

# --------------------------------------------------------------------------------------------------
# Prepare scripts
# --------------------------------------------------------------------------------------------------

test "$WEB_PREPARE" = "$WEB_TSC_PREPARE"
test "$ROOT_PREPARE" != "$WEB_PREPARE"

grep -Fq -- "exec pnpm install --frozen-lockfile" "$ROOT_PREPARE"
if grep -Fq -- "--dir" "$ROOT_PREPARE"; then
  printf 'unexpected --dir in %s\n' "$ROOT_PREPARE" >&2
  exit 1
fi
grep -Fq -- "exec pnpm --dir web install --frozen-lockfile" "$WEB_PREPARE"
grep -Fq -- "exec pnpm --dir 'my web' install --frozen-lockfile" "$SPACED_PREPARE"

# --------------------------------------------------------------------------------------------------
# Wrapper execution
# --------------------------------------------------------------------------------------------------

export HOME="$TMPDIR/home"
mkdir -p "$HOME"

work="$(mktemp -d)"
for pkg in "$work" "$work/web" "$work/my web"; do
  setup_pkg "$pkg"
done

mkdir -p "$work/web/src" "$work/my web/src"
touch "$work/app.ts" "$work/web/src/app.ts" "$work/web/src/my file.ts" "$work/my web/src/app.ts"

cd "$work"

expected="$(printf '%s\n' "$work" --max-warnings=0 app.ts)"
assert_output "$expected" "$ROOT_ESLINT" --max-warnings=0 app.ts

expected="$(
  printf '%s\n' \
    "$work/web" \
    --max-warnings=0 \
    -v \
    "$work/web/src/app.ts" \
    "$work/web/src/my file.ts" \
    /tmp/abs.ts \
    missing.ts
)"
assert_output "$expected" \
  "$WEB_ESLINT" \
  --max-warnings=0 \
  -v \
  web/src/app.ts \
  "web/src/my file.ts" \
  /tmp/abs.ts \
  missing.ts

assert_output "$work/web" "$WEB_ESLINT"

"$GIT" -C "$work" init -q
(
  cd "$work/web"
  expected="$(printf '%s\n' "$work/web" "$work/web/src/app.ts")"
  assert_output "$expected" "$WEB_ESLINT" src/app.ts
)

expected="$(printf '%s\n' "$work/my web" "$work/my web/src/app.ts")"
assert_output "$expected" "$SPACED_ESLINT" "my web/src/app.ts"
