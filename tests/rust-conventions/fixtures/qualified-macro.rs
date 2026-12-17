fn qualified_macros(buf: &mut String) {
    _ = std::format!("hello");
    _ = core::write!(buf, "hello");
    _ = indoc::indoc! { "hello" };
    _ = indoc::formatdoc! { "hello" };
    _ = ::indoc::indoc!("hello");
    _ = anyhow::anyhow!("boom");
    anyhow::bail!("boom");
}
