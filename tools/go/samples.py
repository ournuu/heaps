#!/usr/bin/env python3
"""Compile the official Heaps samples into native Go binaries (never run them)."""
import argparse
import concurrent.futures
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import time

import check

ROOT = check.ROOT
SAMPLES = ROOT / "samples"
SCOPE = check.SCOPE
OUT = SCOPE / "samples"
OVERLAYS = SCOPE / "sample-dependency-overlay"


def dependencies(libraries):
    # Reuse the user's existing pinned Lix libraries without modifying them.
    config_dir = SCOPE / "haxe_libraries"
    (config_dir / "heaps.hxml").write_text(f"-cp {ROOT}\n-D heaps=2.1.0\n-lib format\n")
    for name in sorted(libraries | ({"castle", "hscript", "hxbit", "domkit"} if "hide" in libraries else set())):
        src = ROOT / "haxe_libraries" / (name + ".hxml")
        if not src.is_file():
            raise SystemExit(f"Missing root Lix library {name}; install it in the root scope first.")
        shutil.copyfile(src, config_dir / src.name)
    if not check.HAXE_OPTIONAL_SKIP:
        return
    manifest = json.loads(Path(__file__).with_name("sample-overlays.json").read_text())
    for module in manifest:
        lib = module["library"]
        if lib not in libraries:
            continue
        config = (config_dir / (lib + ".hxml")).read_text()
        roots = [Path(line[4:].strip()) for line in config.splitlines() if line.startswith("-cp ")]
        src = next((root / module["path"] for root in roots if (root / module["path"]).is_file()), None)
        if src is None:
            raise SystemExit(f"Cannot locate pinned dependency module {lib}/{module['path']}")
        source = src.read_text()
        if hashlib.sha256(source.encode()).hexdigest() != module["sha256"]:
            raise SystemExit(f"Dependency revision changed: review Go workaround for {src.name}")
        edits = [e for e in module["edits"] if e.get("issue") == "optional-skip"]
        if not edits:
            continue
        for edit in edits:
            if source.count(edit["old"]) != edit["count"]:
                raise SystemExit(f"Unexpected dependency content: {src}")
            source = source.replace(edit["old"], edit["new"])
        target = OVERLAYS / lib / module["path"]
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(source)


def spec(path):
    name = path.stem
    folder = name[0].lower() + name[1:]
    resource = SAMPLES / (folder + "_res")
    resources = str(resource if resource.is_dir() else SAMPLES / "res")
    args = []
    libs = set()
    for param in re.findall(r"//PARAM=(.*)", path.read_text()):
        key, value = param.strip().split(" ", 1)
        if key == "-D" and value.startswith("resourcesPath="):
            resources = ";".join(str((SAMPLES / "build" / folder / part).resolve())
                                 for part in value.split("=", 1)[1].split(";"))
        else:
            args.extend([key, value])
            if key == "-lib":
                libs.add(value)
    return name, resources, args, libs


def compile_sample(sample, tag):
    name, resources, args, libs = sample
    target = OUT / name
    executable = target / "main" / ("main.exe" if os.name == "nt" else "main")
    # Require a freshly produced executable for each successful compile.
    if executable.is_file():
        executable.unlink()
    overlays = []
    for lib in sorted(libs):
        if check.HAXE_OPTIONAL_SKIP and (OVERLAYS / lib).is_dir():
            overlays.extend(["-cp", str(OVERLAYS / lib)])
    defines = []
    if check.HAXE_OPTIONAL_SKIP:
        defines += ["-D", "heaps_haxe_optional_skip"]
    if check.LOCAL_HX2GO is not None:
        defines += ["-D", "go-no-bootstrap", "-D", "go-no-cache"]
    argv = ["haxe", "-cp", str(ROOT), "-cp", str(SAMPLES), "-lib", "format",
            "-D", "heaps=2.1.0", *defines, "-L", "hx2go",
            "--custom-target", "go=" + str(target), "-D", "go-build",
            "-D", "windowSize=1024x768", "-D", "resourcesPath=" + resources,
            "-dce", "full", "-main", name, *args, *overlays]
    start = time.monotonic()
    try:
        result = subprocess.run(argv, cwd=SCOPE, text=True, capture_output=True,
                                env=dict(os.environ, CGO_ENABLED="0", GOMAXPROCS="2",
                                         GOFLAGS="-p=2 -gcflags=-e"), timeout=300)
        log = result.stdout + result.stderr
        code = result.returncode
    except subprocess.TimeoutExpired as error:
        log, code = str(error), 124
    (OUT / f"{name}-{tag}.log").write_text(log)
    binary = str(executable) if code == 0 and executable.is_file() else None
    elapsed = round(time.monotonic() - start, 2)
    print(name, "PASS" if binary else "FAIL", elapsed, log[-450:].replace("\n", " "), flush=True)
    return {"name": name, "exit": code, "binary": binary, "seconds": elapsed, "log": log[-30000:]}


def main():
    global SCOPE, OUT, OVERLAYS
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("samples", nargs="*")
    parser.add_argument("--jobs", type=int, default=2, choices=(1, 2, 3))
    parser.add_argument("--tag", default="current")
    parser.add_argument("--resume", action="store_true", help="Continue the same tagged run.")
    parser.add_argument("--without-workarounds", action="store_true")
    parser.add_argument("--hx2go-rev", help="Test an unmodified upstream full commit SHA in its own scope.")
    parser.add_argument("--local-hx2go", type=Path, help="Use a local compiler checkout without engine or dependency workarounds.")
    parser.add_argument("--haxe-optional-skip", action="store_true", help="Keep only the Haxe frontend optional-argument workaround (local compiler only).")
    args = parser.parse_args()
    check.HAXE_OPTIONAL_SKIP = args.haxe_optional_skip
    if check.HAXE_OPTIONAL_SKIP and not args.local_hx2go:
        parser.error("--haxe-optional-skip requires --local-hx2go")
    if args.local_hx2go and (args.without_workarounds or args.hx2go_rev):
        parser.error("--local-hx2go selects a separate unpatched local scope")
    if args.local_hx2go:
        check.LOCAL_HX2GO = args.local_hx2go.expanduser().resolve()
        check.SCOPE = check.SCOPE / ("local-compiler-optional" if check.HAXE_OPTIONAL_SKIP else "local-compiler")
        check.HX2GO = check.LOCAL_HX2GO
        SCOPE = check.SCOPE
        OUT = SCOPE / "samples"
        OVERLAYS = SCOPE / "sample-dependency-overlay"
    else:
        if args.hx2go_rev:
            if not re.fullmatch(r"[0-9a-f]{40}", args.hx2go_rev):
                parser.error("--hx2go-rev requires a full 40-character commit SHA")
            check.HX2GO_REV = args.hx2go_rev
            check.SCOPE = check.SCOPE / ("clean-" + check.HX2GO_REV)
            check.HX2GO = check.SCOPE / "hx2go"
        else:
            check.SCOPE = check.SCOPE / "issues"
            check.HX2GO = check.SCOPE / "hx2go-clean"
        SCOPE = check.SCOPE
        OUT = SCOPE / "samples"
        OVERLAYS = SCOPE / "sample-dependency-overlay"
    if not re.fullmatch(r"[a-zA-Z0-9_-]+", args.tag):
        parser.error("--tag must contain only letters, numbers, underscores or hyphens")
    wanted = {name.lower() for name in args.samples}
    sources = sorted(p for p in SAMPLES.glob("*.hx") if p.stem not in ("Generator", "SampleApp", "BenchApp"))
    specs = [spec(p) for p in sources if not wanted or p.stem.lower() in wanted]
    if wanted - {s[0].lower() for s in specs}:
        parser.error("Unknown sample")
    check.prepare()
    check.prepare_format()
    dependencies(set().union(*(s[3] for s in specs)))
    OUT.mkdir(parents=True, exist_ok=True)
    path = OUT / ("results-" + args.tag + ".json")
    results = json.loads(path.read_text()) if args.resume and path.exists() else []
    done = {r["name"] for r in results}
    pending = [s for s in specs if s[0] not in done]
    with concurrent.futures.ThreadPoolExecutor(max_workers=args.jobs) as pool:
        futures = [pool.submit(compile_sample, s, args.tag) for s in pending]
        for future in concurrent.futures.as_completed(futures):
            results.append(future.result())
            path.write_text(json.dumps(sorted(results, key=lambda r: r["name"]), indent=2))
    print(f"SUMMARY {sum(bool(r['binary']) for r in results)}/{len(results)}", flush=True)
    if any(not r["binary"] for r in results):
        raise SystemExit(1)


if __name__ == "__main__":
    main()
