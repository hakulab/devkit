fn qualified_macros(buf: &mut String) {
    _ = indoc::indoc! { "hello" };
    _ = indoc::formatdoc! { "hello" };
    _ = indoc::writedoc! { buf, "hello" };
    _ = ::indoc::indoc!("hello");
}
