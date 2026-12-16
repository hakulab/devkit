use indoc::{formatdoc, indoc};

fn trim_newline() {
    _ = indoc! { "hello" }.trim_end_matches('\n');
    _ = indoc! { "hello" }.trim_end_matches("\n");
    _ = indoc!("hello").trim_ascii_end();
    _ = formatdoc! { "hello" }.trim_end_matches('\n');
    _ = formatdoc! { "hello" }.trim_end_matches("\n");
    _ = formatdoc! { "hello" }.trim_ascii_end();
}
