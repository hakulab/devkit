use indoc::{formatdoc, indoc, writedoc};

fn split_closing(buf: &mut String) {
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
}
