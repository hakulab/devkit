use indoc::{formatdoc, indoc, writedoc};

fn invalid_closing_layouts(buf: &mut String) {
    _ = indoc! {"
        hello
    "
    };

    _ = formatdoc! {r#"
        hello
    "#
    };

    _ = writedoc! {buf, r##"
        hello
    "##
    };

    _ = indoc! {r"
        hello
    "
    };

    _ = indoc! {"
        hello
        world"};

    _ = formatdoc! {r#"
        hello
        world"#};

    _ = writedoc! {buf, r##"
        hello
        world"##};

    _ = indoc! {
        "
            hello
        "};

    _ = writedoc! {
        buf,
        r##"
            hello
        "##};
}
