use indoc::{formatdoc, indoc, writedoc};

fn sink<T>(_: T) {}

fn invalid_closing_layouts(buf: &mut String) {
    sink(indoc! {"
        hello
    "
    });

    sink(formatdoc! {r#"
        hello
    "#
    });

    sink(writedoc! {
        buf,
        r##"
            hello
        "##
    });

    sink(indoc! {r"
        hello
    "
    });

    sink(indoc! {"
        hello
        world"});

    sink(formatdoc! {r#"
        hello
        world"#});

    sink(writedoc! {
        buf,
        r##"hello
        world"##});
}
