fn in_fn() {
    use std::io;
    _ = io::ErrorKind::Other;

    _ = || {
        use std::fmt;
        _ = fmt::Error;
    };

    if true {
        use std::path::Path;
        _ = Path::new(".");
    }

    match 0 {
        _ => {
            use std::time::Duration;
            _ = Duration::ZERO;
        }
    }

    for _ in 0..1 {
        use std::sync::Arc;
        _ = Arc::new(());
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn in_test_fn() {
        use std::collections::HashSet;
        _ = HashSet::<()>::new();
    }
}
