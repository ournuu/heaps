# Experimental Go target

The Go target is a separate experiment based on the WebGPU-only renderer.
The regular Heaps project still uses its existing Haxe version. The Go probes
use their own Lix scope in the ignored `.platform-test/go` directory.

## Quick start from a fresh checkout

The current graphics backend requires the compiler fixes in
[ournuu/hx2go PR #444](https://github.com/go2hx/hx2go/pull/444). Use the
reviewed, CI-tested revision `0c8a7269361dcc1603eaa2f74a8f3d585be985f1`
until the required fixes are available upstream. Install Git, Lix, Python 3,
Go 1.27.4 or newer, SDL3, and the platform/architecture-matched
[wgpu-native v29.0.1.1](https://github.com/gfx-rs/wgpu-native/releases/tag/v29.0.1.1).

```sh
# Clone the published experiment and the matching compiler, including submodules.
git clone --branch experiment/go https://github.com/cadence-cove/heaps.git
git clone --recursive --branch fix/heaps-regressions https://github.com/ournuu/hx2go.git
cd hx2go
git checkout --detach 0c8a7269361dcc1603eaa2f74a8f3d585be985f1
git submodule update --init --recursive
lix scope create
lix download haxe 9873b03
lix use haxe 9873b03
lix dev hx2go .
haxe Bootstrap.hxml
cd ../heaps
python3 tools/go/graphics.py Base2D --local-hx2go ../hx2go --native-compiler --wgpu-native /path/to/platform/wgpu-library --sdl-native /path/to/platform/SDL3-library --run
```

Use actual `.dylib`, `.dll` or `.so` paths for the native libraries. The
graphics harness prepares its scoped Haxe dependencies, the Go module,
and the temporary depth-only WebGPU binding fix automatically. The native
compiler and dynamic libraries are built or obtained locally; no platform
binaries are included in Git. Native window and GPU execution have been
verified on macOS/Metal; Windows/Linux builds were cross-compiled but their
GPU execution still needs verification. Audio and input features are incomplete.

This experimental backend and its tests were developed with extensive AI
assistance.

## Run

Requirements: Lix, Git, Python 3, Go 1.27.4 or newer. For the GPU probe, use the
matching wgpu-native dynamic library (see [WEBGPU.md](../../WEBGPU.md)).
The tested version is v29.0.1.1; go-webgpu v0.6.3 documents support for
v29.0.0.0.

```sh
python3 tools/go/check.py memory --local-hx2go ~/Projects/hx2go
python3 tools/go/check.py gpu --local-hx2go ~/Projects/hx2go --wgpu-native /path/to/libwgpu_native.dylib
# Run both (auto-detects the existing Heaps native build, or set WGPU_NATIVE_PATH):
python3 tools/go/check.py all --local-hx2go ~/Projects/hx2go
```

The script pins Haxe nightly `9873b03` (5.0.0-preview.1) via Lix, hx2go
`c1c55834d1ca46c94823c098ce49abad40262b6b` and go-webgpu v0.6.3. The upstream scope uses an unmodified compiler; pass
`--local-hx2go ~/Projects/hx2go` for our corrected compiler. CGO is disabled.
Nothing changes the root Haxe scope.

## What works (macOS arm64, Go 1.27.5)

- `GoMemoryTest`: Heaps FloatBuffer, byte packing/unpacking and masked pixels.
- `hxd.platform.webgpu.GoDevice`: initial headless GPU host, using generated
  Go externs, with idempotent device/adapter/instance release.
- `GoWebGPUProbe`: shader, render pipeline, offscreen triangle, exact
  center/background readback on actual Metal (backend 5).
- The upstream Go WebGPU primitive and viewport GPU tests also passed.
- The generated Haxe/Go WebGPU probe cross-compiled on macOS to Windows x64
  (PE32+ executable with CGO disabled). Windows runtime still needs testing.
- Haxe 4.3.7's portable core test and the existing HL/JS API check still pass.

## Local compiler and one temporary Haxe frontend workaround

The separate local hx2go checkout (branch `experiment/compiler-fixes`)
fixes 16 compiler bugs in code generation and macro handling. Its regression
suite passed 25/26 cases; the only failure is the Haxe frontend's optional
argument restriction for custom targets. Upstream hx2go's own Go tests
passed 805/805 and Eval tests 723/723. The corrected compiler bootstraps into
a native arm64 executable.

Unlike the earlier prototype, Heaps no longer contains conditional hx2go
codegen workarounds, compiler patches, format overlays or hxbit overlays.
The only define retained is `heaps_haxe_optional_skip`, which inserts explicit
default optional arguments into five existing call sites in four files, with
54 external Hide optional-argument edits generated in the isolated scope.
The public Haxe platform configuration does not expose the flag controlling
skipping non-nullable optional arguments. No shared dependency source is edited.

```sh
python3 tools/go/check.py core --local-hx2go ~/Projects/hx2go --haxe-optional-skip
python3 tools/go/check.py workarounds --local-hx2go ~/Projects/hx2go --haxe-optional-skip
python3 tools/go/samples.py --local-hx2go ~/Projects/hx2go --haxe-optional-skip --tag local-optional
```

The name of the behaviour test command (`workarounds`) is historical: it
checks actual runtime behaviour of previously failing features. It does
not enable old fixes. The portable core renders one draw via NullDriver.
Both passed using the local compiler with the single frontend flag.
The representative native builds Base3D, Domkit, Flows, FxView,
GpuParticles, Network, Pad and Pbr passed 8/8 before removing the
inactive legacy branches. Subsequent builds use the same active paths
with the old code physically removed. **Final matrix: 48/48 native macOS arm64
executables, zero compilation failures** (8 before legacy cleanup, 40 after;
all 48 binary files verified as Mach-O arm64). Haxe 4.3.7 Eval core/behaviour
and HL/JS API checks passed after cleanup, as did the Go core and behaviour
tests. The 389-file platform-boundary audit passed. This is compilation
coverage, not graphical runtime coverage.

### Retest upstream

```sh
python3 tools/go/check.py core --without-workarounds
python3 tools/go/check.py repros
python3 tools/go/check.py repros --hx2go-rev FULL_COMMIT_SHA
python3 tools/go/check.py core --hx2go-rev FULL_COMMIT_SHA
```

The unmodified upstream compiler is the default when no local checkout
is supplied. Standalone repros never enable the frontend workaround and
write detailed Eval/Go results. Once Haxe exposes or fixes optional
argument skipping for custom platforms, remove
`heaps_haxe_optional_skip` and the optional-only Hide manifest and
rerun the core, behaviour and sample tests. The historical workaround
matrix (initial 16/48; second pass 33/34 completed, Pad failed) and old
source/patches are preserved in the ignored local test archive.

### Official sample compilation

```sh
# A few representative builds
python3 tools/go/samples.py --local-hx2go ~/Projects/hx2go --haxe-optional-skip Base2D Base3D Pbr Network FxView
# All 48 official sample binaries
python3 tools/go/samples.py --local-hx2go ~/Projects/hx2go --haxe-optional-skip --tag local-final
# Continue an interrupted run with identical active code
python3 tools/go/samples.py --local-hx2go ~/Projects/hx2go --haxe-optional-skip --tag local-final --resume
# Verify an upstream revision without workarounds
python3 tools/go/samples.py --hx2go-rev FULL_COMMIT_SHA --tag clean
```

The sample harness compiles actual native executables; it never launches
application windows. It uses the root Lix configuration for optional
DomKit, hxbit and Hide dependencies. The hash-checked
`sample-overlays.json` manifest contains only the Haxe optional-argument
fixes; generated overlays and incremental results live under the
isolated ignored Go test directory.

## Graphics-enabled Go target

The `heaps_go_webgpu` experimental profile uses the same WebGPUDriver and
native descriptor translation as HashLink. The Go host is implemented
in `native/go/bridge`: Go WebGPU bindings (no CGO), SDL3 through goffi,
and native surface creation for macOS, Windows and Linux. The common
Heaps scene, shader, rendering and material code stays shared. The graphics
builds have a separate Lix scope and output from the 48 headless builds.

```sh
# Actual windowed rendering.
python3 tools/go/graphics.py Base2D --local-hx2go ~/Projects/hx2go --run
# Re-run without compiling. Native wgpu/SDL libraries are next to the binary.
.platform-test/go/graphics-samples/Base2D/main/main
# 120 frames, framebuffer check, automatic close.
python3 tools/go/graphics.py Base2D --local-hx2go ~/Projects/hx2go --run --smoke-frames 120
# Offscreen real GPU, exact pixel checks.
python3 tools/go/graphics.py WebGPUReadbackTest --local-hx2go ~/Projects/hx2go --run
# Representative official samples on real GPU, without opening windows.
python3 tools/go/graphics_matrix.py --local-hx2go ~/Projects/hx2go --tag representative --resume
```

The graphics harness builds a Go application with a local module
replacement for `native/go/bridge`; it packages the native WebGPU library
(and SDL3 on this Mac) beside the binary. Explicit `WGPU_NATIVE_PATH` and
`HEAPS_SDL3_PATH` overrides remain supported. If the native library is
not found, supply `--wgpu-native` and optionally `--sdl-native`.
These dynamic libraries are still required at runtime.

### Verified so far (macOS arm64 / Metal)

- Independently tested the Go bridge's indexed triangle and exact GPU
  readback and real SDL3 surface presentation.
- The shared existing WebGPUReadbackTest passed all **13/13 texture
  formats** and exact rendered/background colors using the final Go host.
  The earlier run without optional format features passed 12.
- The official Base2D sample rendered 120 real frames with 17 draw calls;
  the framebuffer contained real drawn pixels.
- The deterministic `tests/Base2DVisualTest.hx` freezes Base2D at the same
  phase, captures both backends at 640×480 and compares RGBA. Exactly
  **307,200/307,200 pixels match** between HL and Go. The local PNGs
  are in `.platform-test/go/visual-parity/{hl,go}.png`.
- Base3D rendered 30 real offscreen Metal frames, and the deterministic
  `tests/Base3DVisualTest.hx` produced the same 640×480 RGBA image on
  HL and the native hx2go compiler's Go target: 307,200/307,200 pixels match.
- In the native compiler build of Base3DVisualTest (sequential, MacBook),
  code generation was 8.17 s and total compile 49.55 s. Unchanged warm
  rebuilds took 3.97 s and 3.78 s total, including 1.76 s/1.53 s codegen,
  with a successful capture after fixing native library bundling. This
  is an incremental build measurement, not a controlled HL/C++ comparison.
  Enable `--native-compiler` for the locally bootstrapped hx2go and its
  regular cache. The default source-Eval mode disables caching for
  compiler-fix verification.
- Go host unit tests verify event decoding, explicit idempotent release
  and queued GC cleanup on the render thread. Native Go module cross-builds
  for Windows and Linux amd64 with CGO disabled; graphics on those OSes
  has not been tested.

### Representative GPU runtime matrix

Seven official examples rendered 30 real offscreen Metal frames each,
with nonuniform framebuffer readback:

| Example | Draw calls in checked frame |
| --- | ---: |
| Base3D | 2 |
| Pbr | 51 |
| MeshBatch | 5 |
| Skin | 7 |
| Flows | 6 |
| Particles2d | 19 |
| GpuParticles | 23 |

Skin and GpuParticles first revealed two actual runtime defects, both
now passed on retest. Skin needs depth-only shadow passes; the pinned
go-webgpu v0.6.3 `BeginRenderPass` incorrectly rejected zero color
attachments despite a valid depth/stencil attachment. The harness
applies a minimal correction to a module copy in its ignored local
dependency directory and uses a Go module replacement, without modifying
the global dependency cache. This should be removed when the binding
ships the correction. GpuParticles exposed a shared HXSL-to-WGSL defect:
affine `vec3 *= mat3x4` must lower to a multiplication of the implicit
homogeneous vec4, followed by assignment. Indexed/swizzled destinations
are handled once and regression-tested by `WgslAffineAssignTest`.
The Go bridge captures shader validation errors via WebGPU error scopes
rather than allowing an uncaptured native panic.

Original and retest logs are retained under
`.platform-test/go/graphics-matrix` (`representative` and
`depth-shader-fixes`). Five cases passed initially; both previously
failing cases passed after the corrections. The full set is real GPU
execution coverage rather than just code generation. The same corrected
GpuParticles example also rendered 30 real HL frames with 23 draw calls.
The independent WGSL regression, Haxe 4.3.7 HL/JS API check, and
389-file platform boundary audit passed.

The Go window host has basic keyboard/mouse, wheel, focus, resize, window
close and borderless window paths; full IME/text input, cursor/relative
mouse modes, gamepads, audio and video remain incomplete. These and the
full suite of graphics-enabled official samples need runtime validation.
The earlier 48/48 result is compilation coverage, not a claim that all
examples work graphically. The Go integration remains experimental; see the pinned compiler revision above.

## Compact release profile

Use normal sourcemaps (disabling them slightly increased the test file).
The release and lean options are independent of the Go backend; existing
debug and ordinary builds retain their previous behavior.

```sh
python3 tools/go/graphics.py Base3D --local-hx2go ~/Projects/hx2go --native-compiler --release --lean
```

- `--release`: Go linker `-s -w`, strips native debug information/symbols.
- `--lean`: enables `heaps_prebaked_assets` and `heaps_no_shader_reload`.
  Built-in asset conversion still runs at Haxe macro/build time, but is
  omitted from the shipping runtime; load baked HMD/BFNT assets rather
  than raw FBX/FNT files at runtime. Explicit custom converter registration
  remains available. Only shader *source hot reload* is omitted, not the
  ordinary runtime HXSL evaluation, linking, shader translation or rendering.
- Shared HMD collision configuration is now in `hxd.fmt.hmd.CollideParams`
  rather than depending on the FBX exporter; the original `HMDOut`
  type names remain compatible aliases.

Measured on this Mac (decimal MB):

| Build | Executable |
| --- | ---: |
| Ordinary Base3D (same emitted source, with debug info) | 43.90 MB |
| Go release relink (same emitted source) | 29.81 MB |
| Base3DVisualTest release | 29.86 MB |
| Base3DVisualTest release without sourcemaps | 29.90 MB |
| Base3DVisualTest release, no sourcemaps, initial lean flags | 29.08 MB |
| Base3DVisualTest release, sourcemaps retained, lean + isolated HMD types | 28.15 MB |

Each visual-test profile captured the same 640×480 frame with all
307,200 RGBA pixels matching the HL reference. The lean Skin sample
still converted its FBX asset at build time, built a 28.43 MB native
executable and rendered 30 real Metal frames. Ordinary and lean custom
asset-converter registration tests passed, as did the HL/JS API check.

The lean visual-test distribution, including the native WebGPU and SDL3
libraries, is 37.61 MB unpacked and 10.68 MB in a standard ZIP archive.
This is a package size, not the executable's on-disk size. The major
remaining cost is the generated Go program, especially Go's function,
stack and type metadata (which cannot simply be stripped without
breaking runtime behavior); embedded sample assets are only ~100 KB.
No shared dependency or Cadence files were changed.

A separate (not default) test disabled Go inlining for the generated
main package using `-gcflags='-e -l'`. It reduced the lean executable
from 28.15 MB to 27.41 MB, and captured identical pixels. The modest
0.74 MB saving is not worth making a default without CPU performance
measurements. The normal profile keeps Go's optimizer enabled.
