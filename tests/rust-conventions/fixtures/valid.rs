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

    fn valid_cases(name: &str, buf: &mut String, text: &str) {
        let _map: HashMap<&str, &str> = HashMap::new();
        let _ = io::ErrorKind::Other;

        mod inline_mod {
            use std::path::Path;
            pub fn _p(_: &Path) {}
        }

        let _ = indoc! {
            "
                hello
                world
            "};
        let _ = formatdoc! {
            r#"
                hello {name}
            "#};
        let _ = writedoc! {
            buf,
            r##"
                hello
            "##};

        let _ = indoc! {
            "hello
            world"
        };
        let _ = formatdoc! {
            r#"hello
            {name}"#
        };

        let _ = formatdoc! {
            "
                hello {}
            ",
            name,
        };
        let _ = writedoc! {
            buf,
            "
                hello {}
            ",
            name,
        };

        let _ = indoc! { "hello" };
        let _ = indoc! {"foo"};
        let _ = indoc! { "" };
        let _ = indoc! { r#""# };
        let _ = indoc! {
            r#"
                "
                hello
            "#};

        let _ = indoc! { "hello" }.trim_end_matches(' ');
        let _ = indoc! { "hello" }.trim_end();
        let _ = text.trim_end_matches('\n');
        let _ = text.trim_ascii_end();

        // ast-grep-ignore: rust-function-scoped-use
        use std::time::Duration;
        let _ = Duration::ZERO;

        // ast-grep-ignore: rust-indoc-closing-layout
        let _ = indoc! {
            "
                hello
            "
        };

        // ast-grep-ignore: rust-indoc-closing-layout
        let _ = indoc! {
            "hello
            world"};

        // ast-grep-ignore: rust-indoc-trim-newline
        let _ = indoc! { "hello" }.trim_end_matches('\n');

        // ast-grep-ignore: rust-indoc-qualified-macro
        let _ = indoc::indoc! { "hello" };
    }
}
