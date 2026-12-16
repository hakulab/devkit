use indoc::{formatdoc, indoc, writedoc};

fn invalid_closing_layouts(buf: &mut String) {
    let _ = indoc! {
        "
            hello
        "
    };

    let _ = formatdoc! {
        r#"
            hello
        "#
    };

    let _ = writedoc! {
        buf,
        r##"
            hello
        "##
    };

    let _ = indoc! {
        r"
            hello
        "
    };

    let _ = indoc! {
        "hello
        world"};

    let _ = formatdoc! {
        r#"hello
        world"#};

    let _ = writedoc! {
        buf,
        r##"hello
        world"##};
}
