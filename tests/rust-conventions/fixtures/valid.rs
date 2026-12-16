use indoc::{formatdoc, indoc, writedoc};
use std::io;

mod helpers {
    use std::fmt;

    pub fn keep(_: fmt::Error) {}
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::collections::HashMap;

    fn sink<T>(_: T) {}

    fn valid_cases(name: &str, buf: &mut String, text: &str) {
        sink(HashMap::<&str, &str>::new());
        sink(io::ErrorKind::Other);

        mod inline_mod {
            use std::path::Path;
            pub fn _p(_: &Path) {}
        }

        sink(indoc! {"
            hello
            world
        "});
        sink(formatdoc! {r#"
            hello {name}
        "#});
        sink(writedoc! {
            buf,
            r##"
                hello
            "##});

        sink(indoc! {"
            hello
            world"
        });
        sink(formatdoc! {r#"
            hello
            {name}"#
        });

        sink(formatdoc! {
            "
                hello {}
            ",
            name,
        });
        sink(writedoc! {
            buf,
            "
                hello {}
            ",
            name,
        });

        sink(indoc! { "hello" });
        sink(indoc! {"foo"});
        sink(indoc! { "" });
        sink(indoc! { r#""# });
        sink(indoc! {r#"
            "
            hello
        "#});

        sink(indoc! { "hello" }.trim_end_matches(' '));
        sink(indoc! { "hello" }.trim_end());
        sink(text.trim_end_matches('\n'));
        sink(text.trim_ascii_end());

        // ast-grep-ignore: rust-function-scoped-use
        use std::time::Duration;
        sink(Duration::ZERO);

        // ast-grep-ignore: rust-indoc-closing-layout
        sink(indoc! {"
            hello
        "
        });

        // ast-grep-ignore: rust-indoc-closing-layout
        sink(indoc! {"
            hello
            world"});

        // ast-grep-ignore: rust-indoc-trim-newline
        sink(indoc! { "hello" }.trim_end_matches('\n'));

        // ast-grep-ignore: rust-indoc-qualified-macro
        sink(indoc::indoc! { "hello" });
    }
}
