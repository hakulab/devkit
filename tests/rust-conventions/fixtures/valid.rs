use indoc::{formatdoc, indoc, writedoc};
use std::io;

const _: () = ();

mod helpers {
    use std::fmt;

    pub fn keep(_: fmt::Error) {}
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::collections::HashMap;

    fn valid_cases(name: &str, buf: &mut String, text: &str, pair: (u8, u8)) {
        _ = HashMap::<&str, &str>::new();
        _ = io::ErrorKind::Other;

        let _guard = 0usize;
        let (a, _) = pair;
        _ = a;
        let _: usize = 0;

        mod inline_mod {
            use std::path::Path;
            pub fn _p(_: &Path) {}
        }

        _ = indoc! {"
            hello
            world
        "};
        _ = formatdoc! {r#"
            hello {name}
        "#};
        _ = writedoc! {buf, r##"
            hello
        "##};

        _ = indoc! {"
            hello
            world"
        };
        _ = formatdoc! {r#"
            hello
            {name}"#
        };

        _ = formatdoc! {
            "
                hello {}
            ",
            name,
        };
        _ = writedoc! {
            buf,
            "
                hello {}
            ",
            name,
        };

        _ = indoc! { "hello" };
        _ = indoc! {"foo"};
        _ = indoc! { "" };
        _ = indoc! { r#""# };
        _ = indoc! {r#"
            "
            hello
        "#};

        _ = indoc! { "hello" }.len();
        _ = text.trim_end_matches('\n');
        _ = text.trim_ascii_end();

        _ = serde_json::json!({ "ok": true });
        tracing::warn!("ok");
        tokio::select! {
            _ = async {} => {}
        }
        _ = std::arch::is_x86_feature_detected!("avx2");

        // ast-grep-ignore: rust-function-scoped-use
        use std::time::Duration;
        _ = Duration::ZERO;

        // ast-grep-ignore: rust-indoc-closing-layout
        _ = indoc! {"
            hello
        "
        };

        // ast-grep-ignore: rust-indoc-closing-layout
        _ = indoc! {"
            hello
            world"};

        // ast-grep-ignore: rust-indoc-trim
        _ = indoc! { "hello" }.trim_end_matches('\n');

        // ast-grep-ignore: rust-qualified-macro
        _ = indoc::indoc! { "hello" };

        // ast-grep-ignore: rust-let-underscore
        let _ = 0;
    }
}
