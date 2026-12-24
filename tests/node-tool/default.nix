# ==================================================================================================
# Node Tool Check
# ==================================================================================================

{
  pkgs,
  dk,
}:

let
  rootEslint = dk.nodeTool "eslint";
  webEslint = dk.nodeToolIn "web" "eslint";
  webTsc = dk.nodeToolIn "web" "tsc";
  spacedEslint = dk.nodeToolIn "my web" "eslint";
in
pkgs.runCommand "node-tool"
  {
    nativeBuildInputs = [ pkgs.git ];
  }
  ''
    root_prepare="${rootEslint.passthru.prepare}/bin/pnpm-install"
    web_prepare="${webEslint.passthru.prepare}/bin/pnpm-install"
    web_tsc_prepare="${webTsc.passthru.prepare}/bin/pnpm-install"
    spaced_prepare="${spacedEslint.passthru.prepare}/bin/pnpm-install"

    test "$web_prepare" = "$web_tsc_prepare"
    test "$root_prepare" != "$web_prepare"

    grep -Fq -- "exec pnpm install --frozen-lockfile" "$root_prepare"
    ! grep -Fq -- "--dir" "$root_prepare"
    grep -Fq -- "exec pnpm --dir web install --frozen-lockfile" "$web_prepare"
    grep -Fq -- "exec pnpm --dir 'my web' install --frozen-lockfile" "$spaced_prepare"

    export HOME="$TMPDIR/home"
    mkdir -p "$HOME"

    work=$(mktemp -d)
    for pkg in "$work" "$work/web" "$work/my web"; do
      mkdir -p "$pkg/node_modules/.bin"
      printf '{}\n' > "$pkg/package.json"
      cat > "$pkg/node_modules/.bin/eslint" <<'EOF'
    #!${pkgs.runtimeShell}
    printf '%s\n' "$PWD"
    for arg in "$@"; do
      printf '%s\n' "$arg"
    done
    EOF
      chmod +x "$pkg/node_modules/.bin/eslint"
    done

    mkdir -p "$work/web/src" "$work/my web/src"
    touch "$work/app.ts" "$work/web/src/app.ts" "$work/web/src/my file.ts" "$work/my web/src/app.ts"

    assert_output() {
      local expected="$1"
      shift
      local actual
      actual=$("$@")
      diff -u <(printf '%s\n' "$expected") <(printf '%s\n' "$actual")
    }

    cd "$work"

    assert_output "$work
    --max-warnings=0
    app.ts" \
      "${rootEslint}/bin/eslint" --max-warnings=0 app.ts

    assert_output "$work/web
    --max-warnings=0
    -v
    $work/web/src/app.ts
    $work/web/src/my file.ts
    /tmp/abs.ts
    missing.ts" \
      "${webEslint}/bin/eslint" \
        --max-warnings=0 \
        -v \
        web/src/app.ts \
        "web/src/my file.ts" \
        /tmp/abs.ts \
        missing.ts

    assert_output "$work/web" \
      "${webEslint}/bin/eslint"

    git -C "$work" init -q
    (
      cd "$work/web"
      assert_output "$work/web
    $work/web/src/app.ts" \
        "${webEslint}/bin/eslint" src/app.ts
    )

    assert_output "$work/my web
    $work/my web/src/app.ts" \
      "${spacedEslint}/bin/eslint" "my web/src/app.ts"

    touch "$out"
  ''
