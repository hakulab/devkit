use indoc::{formatdoc, indoc};

fn sink<T>(_: T) {}

fn trim_newline() {
    sink(indoc! { "hello" }.trim_end_matches('\n'));
    sink(indoc! { "hello" }.trim_end_matches("\n"));
    sink(indoc!("hello").trim_ascii_end());
    sink(formatdoc! { "hello" }.trim_end_matches('\n'));
    sink(formatdoc! { "hello" }.trim_end_matches("\n"));
    sink(formatdoc! { "hello" }.trim_ascii_end());
}
