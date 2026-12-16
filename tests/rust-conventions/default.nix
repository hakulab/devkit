# ==================================================================================================
# Rust Conventions Hook Check
# ==================================================================================================

{
  pkgs,
  dk,
}:

let
  preCommit = dk.preCommit {
    src = ./.;
    hooks.rust-conventions.enable = true;
  };
in
pkgs.runCommand "rust-conventions"
  {
    nativeBuildInputs = [ pkgs.git ] ++ preCommit.nativeBuildInputs;
  }
  ''
    export HOME="$TMPDIR/home"
    mkdir -p "$HOME"

    run_case() {
      local name="$1"
      local fixture="$2"
      local work="$TMPDIR/$name"
      mkdir -p "$work/src"
      git -C "$work" init -q
      cp "$fixture" "$work/src/$name.rs"
      git -C "$work" add "src/$name.rs"
      (cd "$work" && run-hooks rust-conventions)
    }

    work="$TMPDIR/valid"
    mkdir -p "$work/src"
    git -C "$work" init -q
    cp ${./fixtures/valid.rs} "$work/src/valid.rs"
    printf 'fn ignored() { use std::io; }\n' > "$work/src/notes.txt"
    git -C "$work" add src/valid.rs src/notes.txt
    (cd "$work" && run-hooks rust-conventions)

    expect_rule() {
      local name="$1"
      local fixture="$2"
      local rule="$3"
      local expected="$4"
      local output
      if output=$(run_case "$name" "$fixture" 2>&1); then
        echo "expected $name to fail with $rule, but hook passed" >&2
        exit 1
      fi
      local count
      count=$(grep -cF "error[$rule]:" <<<"$output" || true)
      if [[ "$count" -ne "$expected" ]]; then
        echo "expected $expected matches of $rule in $name, got $count" >&2
        echo "$output" >&2
        exit 1
      fi
    }

    expect_rule function-scoped-use ${./fixtures/function-scoped-use.rs} rust-function-scoped-use 6
    expect_rule indoc-split-closing ${./fixtures/indoc-split-closing.rs} rust-indoc-split-closing 4
    expect_rule indoc-trim-newline ${./fixtures/indoc-trim-newline.rs} rust-indoc-trim-newline 6
    expect_rule indoc-qualified-macro ${./fixtures/indoc-qualified-macro.rs} rust-indoc-qualified-macro 4

    touch "$out"
  ''
