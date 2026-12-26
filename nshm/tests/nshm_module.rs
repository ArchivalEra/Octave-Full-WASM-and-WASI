use std::path::PathBuf;

use octave_nshm::{OCTAVE_EMBED_ABI_VERSION, Octave, __nsh_native_module};

fn repo_root() -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .parent()
        .expect("nshm lives under repo root")
        .to_path_buf()
}

#[test]
fn nshm_registry_has_specifier_and_full_ts_docs() {
    let reg = __nsh_native_module();
    assert_eq!(reg.specifier(), Some("octave"));
    assert!(
        reg.undocumented().is_empty(),
        "missing TS docs on nshm exports: {:?}",
        reg.undocumented()
    );
    let classes = reg.class_specs();
    assert_eq!(classes.len(), 1);
    assert_eq!(classes[0].name, "Octave");
}

#[test]
fn nshm_octave_passes_core_cases() {
    let root = repo_root();
    let oct_home = std::env::var("OCTAVE_HOME")
        .unwrap_or_else(|_| root.join("build/native/out/install").display().to_string());
    let mut engine = Octave::new(oct_home).expect("Octave::new");
    assert_eq!(engine.abi_version(), OCTAVE_EMBED_ABI_VERSION);

    let json = engine.eval_json("[1, 2, 3]".to_string()).expect("eval_json");
    assert_eq!(json.trim(), "[1,2,3]");

    let cases_dir = root.join("test/core/cases");
    let mut entries: Vec<_> = std::fs::read_dir(&cases_dir)
        .expect("read test/core/cases")
        .map(|e| e.expect("dir entry").path())
        .filter(|p| p.extension().is_some_and(|ext| ext == "m"))
        .collect();
    entries.sort();
    assert!(!entries.is_empty(), "test/core/cases must not be empty");

    for case_path in entries {
        let cmd = format!("run('{}');", case_path.display());
        let out = engine
            .eval(cmd)
            .unwrap_or_else(|e| panic!("case {} failed: {e}", case_path.display()));
        assert!(
            out.contains("CORE_PASS:"),
            "case {} did not emit CORE_PASS (stdout={out:?})",
            case_path.display()
        );
    }

    let err = engine.eval("error('nshm_expected_err');".to_string());
    assert!(err.is_err(), "expected explicit error from eval()");

    engine.shutdown();
    let after_shutdown = engine.eval("1 + 1".to_string());
    assert!(
        after_shutdown.is_err(),
        "eval after shutdown must fail loudly"
    );
}
