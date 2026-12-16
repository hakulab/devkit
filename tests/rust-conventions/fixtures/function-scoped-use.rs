fn in_fn() {
    use std::io;
    let _ = io::ErrorKind::Other;

    let _ = || {
        use std::fmt;
        let _ = fmt::Error;
    };

    if true {
        use std::path::Path;
        let _ = Path::new(".");
    }

    match 0 {
        _ => {
            use std::time::Duration;
            let _ = Duration::ZERO;
        }
    }

    for _ in 0..1 {
        use std::sync::Arc;
        let _ = Arc::new(());
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn in_test_fn() {
        use std::collections::HashSet;
        let _: HashSet<()> = HashSet::new();
    }
}
