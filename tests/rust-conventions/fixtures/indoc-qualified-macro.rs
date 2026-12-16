fn sink<T>(_: T) {}

fn qualified_macros(buf: &mut String) {
    sink(indoc::indoc! { "hello" });
    sink(indoc::formatdoc! { "hello" });
    sink(indoc::writedoc! { buf, "hello" });
    sink(::indoc::indoc!("hello"));
}
