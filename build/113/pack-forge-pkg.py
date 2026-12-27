#!/usr/bin/env python3
# Octave-Full-Wasm — Pack prebuilt GNU Octave binary Forge tarballs (<pkg>-<ver>-{wasm32,wasm64}-api-v61.tar.gz).
# Zero src/, zero tar symlinks (uses PKG_ADD autoload()), strict dylink.0 arch check via oct-arch.py.
# Copyright (C) 2026 ArchivalEra
# SPDX-License-Identifier: AGPL-3.0-or-later
import importlib.util
import io
import os
import sys
import tarfile
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

_spec = importlib.util.spec_from_file_location("oct_arch", os.path.join(HERE, "oct-arch.py"))
oct_arch = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(oct_arch)

TRIPLE = {
    "wasm32": "wasm32-unknown-emscripten",
    "wasm64": "wasm64-unknown-emscripten",
}
DEFAULT_API = "api-v61"


def _add_bytes(tf, arcname, data, mode=0o644):
    info = tarfile.TarInfo(name=arcname)
    info.size = len(data)
    info.mode = mode
    tf.addfile(info, io.BytesIO(data))


def _strip_top(member_name):
    parts = member_name.lstrip("./").split("/", 1)
    return parts[1] if len(parts) == 2 else ""


def pack_package(src_tar, oct_dir, arch, out_tar, api_version=DEFAULT_API, aliases=None):
    """Build a standard GNU Octave binary package tarball with zero src/ and strict dylink.0 verification.

    aliases: optional dict {oct_basename_no_ext: [exported_fn_name, ...]} written as PKG_ADD autoload().
    """
    if arch not in TRIPLE:
        raise ValueError(f"unsupported arch {arch!r} (expected wasm32 or wasm64)")
    arch_dir = f"{TRIPLE[arch]}-{api_version}"
    aliases = aliases or {}

    oct_files = []
    if oct_dir:
        if not os.path.isdir(oct_dir):
            raise FileNotFoundError(f"missing oct_dir: {oct_dir}")
        for fn in sorted(os.listdir(oct_dir)):
            if not fn.endswith(".oct"):
                continue
            full = os.path.join(oct_dir, fn)
            got = oct_arch.arch_of_file(full)
            if got != arch:
                raise ValueError(f"ARCH_MISMATCH: {full} is {got}, expected {arch}")
            oct_files.append((fn, open(full, "rb").read()))
        if not oct_files:
            raise ValueError(f"empty oct_dir (no .oct files): {oct_dir}")

    has_desc = False
    has_copying = False
    top_name = None
    kept = []
    with tarfile.open(src_tar, "r:*") as src:
        for m in src.getmembers():
            if not m.isfile():
                continue
            if top_name is None:
                top_name = m.name.lstrip("./").split("/", 1)[0]
            rel = _strip_top(m.name)
            if not rel:
                continue
            if rel == "src" or rel.startswith("src/"):
                continue
            if rel == "DESCRIPTION":
                has_desc = True
            elif rel == "COPYING":
                has_copying = True
            data = src.extractfile(m).read()
            kept.append((rel, data, m.mode & 0o777 or 0o644))

    if not top_name:
        raise ValueError(f"source tarball has no files: {src_tar}")
    if not has_desc or not has_copying:
        raise ValueError(f"source tarball missing DESCRIPTION or COPYING: desc={has_desc} copying={has_copying}")

    os.makedirs(os.path.dirname(os.path.abspath(out_tar)) or ".", exist_ok=True)
    with tarfile.open(out_tar, "w:gz") as dst:
        for rel, data, mode in kept:
            _add_bytes(dst, f"{top_name}/{rel}", data, mode)
        for fn, data in oct_files:
            _add_bytes(dst, f"{top_name}/inst/{arch_dir}/{fn}", data, 0o755)
        if aliases and oct_files:
            lines = []
            for base, names in sorted(aliases.items()):
                oct_fn = base if base.endswith(".oct") else f"{base}.oct"
                for fn_name in names:
                    lines.append(
                        f'autoload ("{fn_name}", fullfile (fileparts (mfilename ("fullpath")), "{oct_fn}"));'
                    )
            if lines:
                _add_bytes(dst, f"{top_name}/inst/{arch_dir}/PKG_ADD", ("\n".join(lines) + "\n").encode("utf-8"))
    return {"top": top_name, "arch_dir": arch_dir, "oct_count": len(oct_files), "files": len(kept)}


def _fake_side_module(wasm64=False):
    def uleb(n):
        out = bytearray()
        while True:
            b = n & 0x7f
            n >>= 7
            if n:
                out.append(b | 0x80)
            else:
                out.append(b)
                return bytes(out)

    sub_payload = bytearray()
    if wasm64:
        feat = b"wasm64"
        sub_payload += uleb(len(feat)) + feat
    dylink_body = bytearray()
    cname = b"dylink.0"
    dylink_body += uleb(len(cname)) + cname
    if sub_payload:
        dylink_body += bytes([6]) + uleb(len(sub_payload)) + sub_payload
    return b"\0asm\x01\0\0\0" + bytes([0]) + uleb(len(dylink_body)) + bytes(dylink_body)


def _selftest():
    bad = 0
    total = 0

    def check(name, cond):
        nonlocal bad, total
        total += 1
        print(f"{'PASS' if cond else 'fail'} | {name}")
        if not cond:
            bad += 1

    with tempfile.TemporaryDirectory() as td:
        src_tar = os.path.join(td, "demo-1.0.0.tar.gz")
        with tarfile.open(src_tar, "w:gz") as tf:
            _add_bytes(tf, "demo-1.0.0/DESCRIPTION", b"Name: demo\nVersion: 1.0.0\n")
            _add_bytes(tf, "demo-1.0.0/COPYING", b"GPL-3\n")
            _add_bytes(tf, "demo-1.0.0/inst/hello.m", b"function y = hello(); y = 1; end\n")
            _add_bytes(tf, "demo-1.0.0/src/foo.cc", b"int x;\n")

        oct32 = os.path.join(td, "oct32")
        oct64 = os.path.join(td, "oct64")
        os.makedirs(oct32)
        os.makedirs(oct64)
        open(os.path.join(oct32, "foo.oct"), "wb").write(_fake_side_module(wasm64=False))
        open(os.path.join(oct64, "foo.oct"), "wb").write(_fake_side_module(wasm64=True))

        out32 = os.path.join(td, "demo-1.0.0-wasm32-api-v61.tar.gz")
        res = pack_package(src_tar, oct32, "wasm32", out32, aliases={"foo": ["foo_alias"]})
        with tarfile.open(out32, "r:gz") as tf:
            names = tf.getnames()
            pkg_add = tf.extractfile("demo-1.0.0/inst/wasm32-unknown-emscripten-api-v61/PKG_ADD").read().decode()
        check("packs wasm32 oct under native arch dir",
              "demo-1.0.0/inst/wasm32-unknown-emscripten-api-v61/foo.oct" in names and res["oct_count"] == 1)
        check("strips src/ directory", not any("/src/" in n for n in names))
        check("generates PKG_ADD autoload without symlinks", 'autoload ("foo_alias"' in pkg_add)

        mismatch_raised = False
        try:
            pack_package(src_tar, oct64, "wasm32", os.path.join(td, "bad.tar.gz"))
        except ValueError as e:
            mismatch_raised = "ARCH_MISMATCH" in str(e)
        check("rejects wasm64 .oct when packing wasm32", mismatch_raised)

        empty_dir = os.path.join(td, "empty")
        os.makedirs(empty_dir)
        empty_raised = False
        try:
            pack_package(src_tar, empty_dir, "wasm32", os.path.join(td, "empty.tar.gz"))
        except ValueError:
            empty_raised = True
        check("rejects empty oct_dir", empty_raised)

        bad_arch_raised = False
        try:
            pack_package(src_tar, oct32, "w64", os.path.join(td, "w64.tar.gz"))
        except ValueError:
            bad_arch_raised = True
        check("rejects retired arch alias w64", bad_arch_raised)

        no_desc_tar = os.path.join(td, "nodesc.tar.gz")
        with tarfile.open(no_desc_tar, "w:gz") as tf:
            _add_bytes(tf, "nodesc-1.0.0/inst/a.m", b"1;\n")
        nodesc_raised = False
        try:
            pack_package(no_desc_tar, None, "wasm32", os.path.join(td, "nd.tar.gz"))
        except ValueError:
            nodesc_raised = True
        check("rejects tarball missing DESCRIPTION/COPYING", nodesc_raised)

    print(f"=== pack-forge-pkg 自证：{total - bad} PASS / {bad} fail ===")
    return 1 if bad else 0


def main(argv):
    if "--selftest" in argv:
        return _selftest()
    import argparse
    ap = argparse.ArgumentParser()
    ap.add_argument("--src-tar", required=True)
    ap.add_argument("--oct-dir", default=None)
    ap.add_argument("--arch", required=True, choices=("wasm32", "wasm64"))
    ap.add_argument("--api", default=DEFAULT_API)
    ap.add_argument("--out", required=True)
    ap.add_argument("--alias", action="append", default=[], help="oct_base:fn1,fn2")
    ns = ap.parse_args(argv)
    aliases = {}
    for item in ns.alias:
        if ":" not in item:
            print(f"FATAL: invalid --alias {item!r} (expected base:fn1,fn2)", file=sys.stderr)
            return 2
        base, fns = item.split(":", 1)
        aliases[base.strip()] = [x.strip() for x in fns.split(",") if x.strip()]
    info = pack_package(ns.src_tar, ns.oct_dir, ns.arch, ns.out, api_version=ns.api, aliases=aliases)
    print(f"packed {ns.out}: {info}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
