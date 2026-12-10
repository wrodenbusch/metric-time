//! A small timing loop (no benchmarking framework): `cargo run --release --example bench`.
// The example needs a current toolchain (black_box); the library itself builds with 1.63.
#![allow(clippy::incompatible_msrv)]

use earthmetrictime::{Duration, Emt};
use std::hint::black_box;
use std::time::Instant;

fn time(name: &str, iterations: u32, mut f: impl FnMut(u32)) {
    let start = Instant::now();
    for k in 0..iterations {
        f(k);
    }
    let per = start.elapsed().as_nanos() as f64 / f64::from(iterations);
    println!("{name:<28} {per:>8.1} ns/op");
}

fn main() {
    let t = Emt::parse("2026@346.534").unwrap();
    let n = 5_000_000;
    time("fields", n, |k| {
        black_box((t + Duration::from_nanos(k.into())).fields());
    });
    time("stamp(5) (no allocation)", n, |k| {
        black_box((t + Duration::from_nanos(k.into())).stamp(5));
    });
    time("to_string", n, |k| {
        black_box((t + Duration::from_nanos(k.into())).to_string());
    });
    time("parse", n, |_| {
        black_box(Emt::parse(black_box("2026@346.53412")).unwrap());
    });
}
