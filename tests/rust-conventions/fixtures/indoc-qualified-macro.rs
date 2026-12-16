fn qualified_macros(buf: &mut String) {
    let _ = indoc::indoc! { "hello" };
    let _ = indoc::formatdoc! { "hello" };
    let _ = indoc::writedoc! { buf, "hello" };
    let _ = ::indoc::indoc!("hello");
}
