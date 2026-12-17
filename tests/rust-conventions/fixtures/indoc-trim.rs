use indoc::{formatdoc, indoc};

fn trim_indoc() {
    _ = indoc! { "hello" }.trim();
    _ = indoc! { "hello" }.trim_end();
    _ = indoc! { "hello" }.trim_ascii();
    _ = indoc!("hello").trim_ascii_end();
    _ = indoc! { "hello" }.trim_end_matches('\n');
    _ = formatdoc! { "hello" }.trim_end_matches("\n");
    _ = formatdoc! { "hello" }.trim_ascii_end();
    _ = indoc! { "hello" }.strip_suffix('\n');
}
