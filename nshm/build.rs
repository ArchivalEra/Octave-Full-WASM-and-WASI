use std::env;
use std::path::PathBuf;

fn main() {
    let manifest_dir = PathBuf::from(env::var("CARGO_MANIFEST_DIR").expect("CARGO_MANIFEST_DIR"));
    let repo_root = manifest_dir
        .parent()
        .expect("nshm must live directly under repo root");
    let native_out = env::var_os("OCTAVE_NATIVE_OUT")
        .map(PathBuf::from)
        .unwrap_or_else(|| repo_root.join("build/native/out"));
    let octave_ver = env::var("OCTAVE_VERSION").unwrap_or_else(|_| "11.3.0".to_string());
    let oct_lib_dir = native_out.join("install/lib/octave").join(&octave_ver);

    let embed_lib = native_out.join("liboctave_embed.a");
    if !embed_lib.is_file() {
        panic!(
            "missing {} — run `bash cabi/build-octave.sh` (or set OCTAVE_NATIVE_OUT)",
            embed_lib.display()
        );
    }
    if !oct_lib_dir.is_dir() {
        panic!(
            "missing {} — run `bash cabi/build-octave.sh` (or set OCTAVE_NATIVE_OUT/OCTAVE_VERSION)",
            oct_lib_dir.display()
        );
    }

    println!("cargo:rerun-if-env-changed=OCTAVE_NATIVE_OUT");
    println!("cargo:rerun-if-env-changed=OCTAVE_VERSION");
    println!("cargo:rerun-if-changed={}", embed_lib.display());
    println!(
        "cargo:rerun-if-changed={}",
        repo_root.join("embed/oct_embed.h").display()
    );

    println!("cargo:rustc-link-search=native={}", native_out.display());
    println!("cargo:rustc-link-search=native={}", oct_lib_dir.display());
    println!("cargo:rustc-link-arg=-Wl,-rpath,{}", oct_lib_dir.display());
    println!("cargo:rustc-link-lib=static=octave_embed");
    println!("cargo:rustc-link-lib=dylib=octinterp");
    println!("cargo:rustc-link-lib=dylib=octave");
    println!("cargo:rustc-link-lib=dylib=stdc++");
    println!("cargo:rustc-link-lib=dylib=m");
}
