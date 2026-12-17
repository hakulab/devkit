use indoc::indoc;

fn discard_values() {
    let _ = 1 + 1;
    let _ = String::new();
    let _ = indoc! {"
        hello
    "};
}
