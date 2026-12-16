use indoc::{formatdoc, indoc};

fn trim_newline() {
    let _ = indoc! { "hello" }.trim_end_matches('\n');
    let _ = indoc! { "hello" }.trim_end_matches("\n");
    let _ = indoc!("hello").trim_ascii_end();
    let _ = formatdoc! { "hello" }.trim_end_matches('\n');
    let _ = formatdoc! { "hello" }.trim_end_matches("\n");
    let _ = formatdoc! { "hello" }.trim_ascii_end();
}
