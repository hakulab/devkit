fn sink<T>(_: T) {}

fn in_fn() {
    use std::io;
    sink(io::ErrorKind::Other);

    sink(|| {
        use std::fmt;
        sink(fmt::Error);
    });

    if true {
        use std::path::Path;
        sink(Path::new("."));
    }

    match 0 {
        _ => {
            use std::time::Duration;
            sink(Duration::ZERO);
        }
    }

    for _ in 0..1 {
        use std::sync::Arc;
        sink(Arc::new(()));
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn in_test_fn() {
        use std::collections::HashSet;
        sink(HashSet::<()>::new());
    }
}
