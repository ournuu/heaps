#!/usr/bin/env python3
"""Build the experimental graphics-enabled Go target without touching headless output."""
import argparse
import filecmp
import json
import stat
import tempfile
import os
from pathlib import Path
import shutil
import subprocess
import sys
import time

import check
import samples

ROOT = check.ROOT
BRIDGE = ROOT / "native/go/bridge"

def prepare_wgpu_binding():
    module = "github.com/go-webgpu/webgpu"
    version = "v0.6.3"
    info = json.loads(subprocess.check_output(["go","mod","download","-json",module+"@"+version],text=True))
    source = Path(info["Dir"])
    dest = ROOT / ".platform-test/go/deps/webgpu-v0.6.3-depth-only"
    render = source / "wgpu/render.go"
    original = render.read_text()
    old = 'if len(desc.ColorAttachments) == 0 {\n\t\treturn nil, &WGPUError{Op: "BeginRenderPass", Message: "no color attachments"}\n\t}'
    new = 'if len(desc.ColorAttachments) == 0 && desc.DepthStencilAttachment == nil {\n\t\treturn nil, &WGPUError{Op: "BeginRenderPass", Message: "no render attachments"}\n\t}'
    if original.count(old) != 1:
        raise SystemExit("Unexpected pinned WebGPU render-pass guard; inspect upstream.")
    corrected = original.replace(old,new).replace("or desc has no color attachments.","or desc has no attachments.")
    if not dest.is_dir():
        shutil.copytree(source,dest)
    local = dest / "wgpu/render.go"
    if local.read_text() != corrected:
        if local.read_text() != original:
            raise SystemExit("Unexpected modification in isolated WebGPU dependency.")
        local.chmod(local.stat().st_mode | stat.S_IWUSR)
        local.write_text(corrected)
    return dest

def bundle_library(source: Path, dest: Path):
    """Skip identical copies; replace atomically even if the vendor file is read-only."""
    if source.resolve() == dest.resolve():
        return
    if dest.is_file() and filecmp.cmp(source,dest,shallow=False):
        return
    fd,tmp = tempfile.mkstemp(prefix=dest.name+".",dir=dest.parent)
    os.close(fd)
    try:
        shutil.copy2(source,tmp)
        os.replace(tmp,dest)
    finally:
        Path(tmp).unlink(missing_ok=True)

def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("main", nargs="?", default="WebGPUReadbackTest")
    p.add_argument("--local-hx2go", type=Path, required=True)
    p.add_argument("--wgpu-native", default=os.environ.get("WGPU_NATIVE_PATH"))
    p.add_argument("--sdl-native", type=Path, help="SDL3 shared library to copy beside the executable.")
    p.add_argument("--run", action="store_true")
    p.add_argument("--release",action="store_true",help="Strip DWARF and the native symbol table at link time.")
    p.add_argument("--no-sourcemap",action="store_true",help="Omit Haxe source mapping (Go runtime stack traces still exist).")
    p.add_argument("--lean",action="store_true",help="Release profile with prebaked asset converters and shader source reload omitted.")
    p.add_argument("--native-compiler", action="store_true", help="Use the already bootstrapped native hx2go compiler; normal incremental cache enabled.")
    p.add_argument("--headless", action="store_true", help="Render into a real offscreen GPU texture instead of a visible window.")
    p.add_argument("--smoke-frames", type=int, default=0)
    p.add_argument("--build-only", action="store_true", help="Alias for the default compile-only mode.")
    args = p.parse_args()
    check.LOCAL_HX2GO = args.local_hx2go.expanduser().resolve()
    check.HAXE_OPTIONAL_SKIP = True
    check.SCOPE = ROOT / ".platform-test/go/graphics-scope"
    check.HX2GO = check.LOCAL_HX2GO
    check.ENV.update(GOMAXPROCS="2", GOFLAGS="-p=2 -gcflags=-e")
    check.prepare()
    check.prepare_format()
    test = ROOT / "tests" / (args.main + ".hx")
    sample = ROOT / "samples" / (args.main + ".hx")
    extra = []
    if test.is_file():
        cp = test.parent
        if args.main in ("Base2DVisualTest","Base3DVisualTest"):
            extra = ["-cp",str(ROOT / "samples"),"-D","resourcesPath=" + str(ROOT / "samples/res")]
    elif sample.is_file():
        cp = sample.parent
        _, resources, params, libs = samples.spec(sample)
        samples.SCOPE = check.SCOPE
        samples.OVERLAYS = check.SCOPE / "sample-dependency-overlay"
        samples.dependencies(libs)
        extra = ["-D", "resourcesPath=" + resources, "-D", "windowSize=1024x768", *params]
        for lib in sorted(libs):
            path = samples.OVERLAYS / lib
            if path.is_dir():
                extra += ["-cp", str(path)]
    else:
        raise SystemExit("Unknown test or official sample")
    out = ROOT / ".platform-test/go/graphics-samples"
    if args.release or args.no_sourcemap or args.lean:
        variant = ("release" if args.release else "debug") + ("-no-sourcemap" if args.no_sourcemap else "") + ("-lean" if args.lean else "")
        out = out / variant
    if args.native_compiler:
        out = out / "native"
    if args.headless:
        out = out / "headless"
    out = out / args.main
    module = out / "main"
    module.mkdir(parents=True, exist_ok=True)
    if not (module / "go.mod").exists():
        for name in ("go.mod", "go.sum"):
            shutil.copyfile(check.LOCAL_HX2GO / "std" / name, module / name)
    check.run("go", "-C", module, "mod", "edit", "-module=main",
              "-require=heaps.local/bridge@v0.0.0", f"-replace=heaps.local/bridge={BRIDGE}",
              f"-replace=github.com/go-webgpu/webgpu={prepare_wgpu_binding()}")
    if args.native_compiler:
        compiler = check.LOCAL_HX2GO / "output/bootstrap/main" / ("main.exe" if os.name == "nt" else "main")
        if not compiler.is_file():
            raise SystemExit("Native bootstrap not found; build the local compiler first.")
        compiler_args = ["-D", "go-no-rebuild"]
        print("Native hx2go:",compiler,flush=True)
    else:
        compiler_args = ["-D","go-no-bootstrap","-D","go-no-cache"]
    start = time.monotonic()
    check.run("haxe", "-cp", ROOT, "-cp", cp, "-lib", "format", "-main", args.main,
              "-L", "hx2go", "--custom-target", "go=" + str(out),
              *(["-D","go-build"] if not args.release else []),
              *compiler_args, "-D", "heaps_go_webgpu",
              "-D", "heaps_haxe_optional_skip", "-dce", "full", *extra,
              *(["-D", "heaps_go_smoke"] if args.smoke_frames else []),
              *(["-D","heaps_go_headless"] if args.headless else []),
              *(["-D","go-no-sourcemap"] if args.no_sourcemap else []),
              *(["-D","heaps_prebaked_assets","-D","heaps_no_shader_reload"] if args.lean else []))
    if args.release:
        check.run("go","-C",module,"build","-ldflags","-s -w",".")
    print(f"Total compile: {time.monotonic()-start:.2f}s",flush=True)
    binary = module / ("main.exe" if os.name == "nt" else "main")
    if not binary.is_file():
        raise SystemExit("No binary produced")
    try:
        native = check.native_library(args.wgpu_native)
    except SystemExit:
        if args.run or args.wgpu_native:
            raise
        native = None
    if native is not None:
        name = "wgpu_native.dll" if os.name == "nt" else "libwgpu_native.dylib" if sys.platform == "darwin" else "libwgpu_native.so"
        dest = module / name
        bundle_library(native,dest)
    sdl = args.sdl_native
    if sdl is None and sys.platform == "darwin":
        sdl = next((p for p in (Path("/opt/homebrew/lib/libSDL3.dylib"),Path("/usr/local/lib/libSDL3.dylib")) if p.is_file()),None)
    if sdl is not None:
        name = "SDL3.dll" if os.name == "nt" else "libSDL3.dylib" if sys.platform == "darwin" else "libSDL3.so.0"
        dest = module / name
        bundle_library(sdl,dest)
    print(f"Binary size: {binary.stat().st_size} bytes",flush=True)
    print(binary, flush=True)
    if args.run:
        env = dict(os.environ)
        if args.smoke_frames:
            env["HEAPS_GO_SMOKE_FRAMES"] = str(args.smoke_frames)
        if args.smoke_frames:
            try:
                result = subprocess.run([str(binary)], cwd=ROOT, env=env,
                                        timeout=90, capture_output=True,text=True)
            except subprocess.TimeoutExpired as error:
                for stream in (error.stdout,error.stderr):
                    if stream:
                        print(stream.decode(errors="replace") if isinstance(stream,bytes) else stream,end="")
                raise SystemExit("Graphics smoke timed out") from error
            print(result.stdout,end="")
            print(result.stderr,end="")
            if result.returncode:
                raise SystemExit(result.returncode)
            if "HEAPS-GO-PRESENT-PASS" not in result.stdout:
                raise SystemExit("Window sample exited before rendering requested frames")
        else:
            subprocess.run([str(binary)], cwd=ROOT, env=env, check=True)

if __name__ == "__main__":
    main()
