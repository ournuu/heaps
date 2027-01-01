#!/usr/bin/env python3
"""Build the experimental Go probes with a pinned, isolated Lix scope."""
import argparse
import json
import os
import re
from pathlib import Path
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[2]
SCOPE = ROOT / ".platform-test" / "go"
HX2GO = SCOPE / "hx2go"
HAXE = "9873b03"
HX2GO_REV = "c1c55834d1ca46c94823c098ce49abad40262b6b"
WGPU = "github.com/go-webgpu/webgpu/wgpu@v0.6.3"
LOCAL_HX2GO = None
HAXE_OPTIONAL_SKIP = False
ENV = dict(os.environ, CGO_ENABLED="0")


def run(*args, cwd=None, check=True, capture=False):
    executable = shutil.which(str(args[0]))
    if not executable:
        raise SystemExit(f"Required tool not found: {args[0]}")
    return subprocess.run([executable, *map(str, args[1:])], cwd=cwd or SCOPE, env=ENV,
                          check=check, text=True, capture_output=capture)


def prepare():
    SCOPE.mkdir(parents=True, exist_ok=True)
    if not (SCOPE / ".haxerc").exists():
        run("lix", "scope", "create")
    if json.loads((SCOPE / ".haxerc").read_text()).get("version") != HAXE:
        run("lix", "download", "haxe", HAXE)
        run("lix", "use", "haxe", HAXE)
    if LOCAL_HX2GO is not None:
        if not (LOCAL_HX2GO / "haxelib.json").is_file() or not (LOCAL_HX2GO / "source/hx2go/Main.hx").is_file():
            raise SystemExit(f"Not an hx2go checkout: {LOCAL_HX2GO}")
        run("lix", "dev", "hx2go", LOCAL_HX2GO)
        run("haxe", "--version")
        run("go", "version")
        return
    if not HX2GO.exists():
        HX2GO.mkdir()
        run("git", "init", cwd=HX2GO)
        run("git", "fetch", "--depth", "1", "https://github.com/go2hx/hx2go.git", HX2GO_REV, cwd=HX2GO)
        run("git", "checkout", "--detach", "FETCH_HEAD", cwd=HX2GO)
    actual = run("git", "rev-parse", "HEAD", cwd=HX2GO, capture=True).stdout.strip()
    if actual != HX2GO_REV:
        raise SystemExit(f"Unexpected hx2go revision: {actual}; use a fresh isolated checkout.")
    run("git", "submodule", "update", "--init", "--recursive", cwd=HX2GO)
    if run("git", "status", "--porcelain", "--untracked-files=no", cwd=HX2GO, capture=True).stdout.strip():
        raise SystemExit("Clean upstream repros require an unmodified hx2go checkout.")
    run("lix", "dev", "hx2go", HX2GO)
    run("haxe", "--version")
    run("go", "version")


def prepare_format():
    """Install the pinned format dependency without modifying its sources."""
    config = SCOPE / "haxe_libraries" / "format.hxml"
    if not config.exists():
        run("lix", "install", "haxelib:format#3.8.0")

def build(main, output, *args):
    defines = ()
    if HAXE_OPTIONAL_SKIP:
        defines += ("-D", "heaps_haxe_optional_skip")
    if LOCAL_HX2GO is not None:
        defines += ("-D", "go-no-bootstrap", "-D", "go-no-cache")
    run("haxe", "-cp", ROOT, "-cp", ROOT / "tests", "-cp", ROOT / "tests" / "go",
        "-main", main, "-L", "hx2go", "--custom-target", f"go={output}", "-D", "go-run", *defines, *args)


def repros():
    """Run unmodified upstream repros, each in isolation, with an Eval baseline."""
    results = []
    for case in sorted((ROOT / "tests/go/repros").iterdir()):
        if not (case / "Main.hx").is_file():
            continue
        baseline = run("haxe", "-cp", case, "-main", "Main", "--interp", check=False, capture=True)
        go = run("haxe", "-cp", case, "-main", "Main", "-L", "hx2go",
                 "--custom-target", f"go=repro-out/{case.name}", "-D", "go-run",
                 *(("-D", "go-no-bootstrap", "-D", "go-no-cache") if LOCAL_HX2GO else ()), check=False, capture=True)
        results.append({"name":case.name, "eval":baseline.returncode, "go":go.returncode,
                        "eval_log":baseline.stdout + baseline.stderr, "go_log":go.stdout + go.stderr})
        print(f"{case.name}: Eval={baseline.returncode} Go={go.returncode}", flush=True)
    (SCOPE / "repro-results.json").write_text(json.dumps(results, indent=2))
    if any(r["eval"] or r["go"] for r in results):
        raise SystemExit("Some upstream repros still fail; see repro-results.json in " + str(SCOPE))


def native_library(explicit):
    if explicit:
        candidate = Path(explicit).expanduser().resolve()
        if candidate.is_file():
            return candidate
        raise SystemExit(f"wgpu-native not found: {candidate}")
    name = "wgpu_native.dll" if sys.platform == "win32" else "libwgpu_native.dylib" if sys.platform == "darwin" else "libwgpu_native.so"
    for directory in (ROOT / ".platform-test" / "webgpu-native", ROOT / "build" / "webgpu", ROOT / "build" / "webgpu" / "Release"):
        if (directory / name).is_file():
            return directory / name
    raise SystemExit("Pass --wgpu-native /path/to/the/platform/library (see WEBGPU.md).")


def main():
    global SCOPE, HX2GO, HX2GO_REV, LOCAL_HX2GO, HAXE_OPTIONAL_SKIP
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mode", choices=("memory", "gpu", "core", "workarounds", "repros", "all"), nargs="?", default="all")
    parser.add_argument("--wgpu-native", default=os.environ.get("WGPU_NATIVE_PATH"))
    parser.add_argument("--without-workarounds", action="store_true",
                        help="Explicitly select the unmodified pinned upstream compiler (default).")
    parser.add_argument("--hx2go-rev", help="Test a different full upstream commit SHA in a clean scope.")
    parser.add_argument("--local-hx2go", type=Path, help="Use a local compiler checkout without engine or compiler overlays.")
    parser.add_argument("--haxe-optional-skip", action="store_true", help="Keep only the Haxe frontend optional-argument workaround (local compiler only).")
    args = parser.parse_args()
    HAXE_OPTIONAL_SKIP = args.haxe_optional_skip
    if HAXE_OPTIONAL_SKIP and not args.local_hx2go:
        parser.error("--haxe-optional-skip requires --local-hx2go")
    if args.local_hx2go and (args.hx2go_rev or args.without_workarounds):
        parser.error("--local-hx2go selects a separate unpatched local scope")
    if args.local_hx2go:
        LOCAL_HX2GO = args.local_hx2go.expanduser().resolve()
        SCOPE = SCOPE / ("local-compiler-optional" if HAXE_OPTIONAL_SKIP else "local-compiler")
        HX2GO = LOCAL_HX2GO
    elif args.hx2go_rev:
        if not re.fullmatch(r"[0-9a-f]{40}", args.hx2go_rev):
            parser.error("--hx2go-rev requires a full 40-character commit SHA")
        HX2GO_REV = args.hx2go_rev
        SCOPE = SCOPE / ("clean-" + HX2GO_REV)
        HX2GO = SCOPE / "hx2go"
    else:
        SCOPE = SCOPE / "issues"
        HX2GO = SCOPE / "hx2go-clean"
    prepare()
    if args.mode == "repros":
        repros()
        return
    if args.mode in ("memory", "all"):
        build("GoMemoryTest", "memory")
    if args.mode in ("gpu", "all"):
        ENV["WGPU_NATIVE_PATH"] = str(native_library(args.wgpu_native))
        build("GoWebGPUProbe", "wgpu-externs", "-D", f"go-lib={WGPU}")
    if args.mode in ("core", "workarounds"):
        prepare_format()
        main = "PlatformCoreTest" if args.mode == "core" else "GoWorkaroundTest"
        build(main, args.mode, "-lib", "format", "-dce", "full")


if __name__ == "__main__":
    try:
        main()
    except subprocess.CalledProcessError as error:
        raise SystemExit(error.returncode) from None
