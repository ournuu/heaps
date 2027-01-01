# Experimental WebGPU-only rendering

This branch replaces the hand-written GL, D3D11, D3D12 and Vulkan drivers with
one `h3d.impl.WebGPUDriver`. It is not a dependency on either Bael or Nipa.
The prior multi-backend implementation remains in `platform-independent`.

## Architecture

```text
h2d / h3d / materials / HXSL
    -> h3d.impl.Driver (portable contracts)
    -> WebGPUDriver + hxsl.WgslOut
    -> hxd.platform.webgpu
       - JavaScript: browser WebGPU API
       - HashLink: heaps_webgpu.hdll -> wgpu-native -> native graphics backend
    -> SDL3 window/surface adapter (desktop), canvas (browser)
```

wgpu-native owns the Metal/Vulkan/D3D12/etc. backend selection and translation.
Engine rendering does not select an OS or a native graphics API. SDL3 creates
a non-OpenGL window and supplies the native surface. There is no OpenGL context
or fallback path. Eval and other non-graphical hosts can use NullDriver.

## Build (HashLink + SDL3)

Install HashLink (headers and native library), Haxe, hlsdl linked against SDL3,
and CMake. The native module must use the same SDL3 library as hlsdl.
The SDK is pinned to wgpu-native v29.0.1.1 with SHA-256 for each supported archive
(macOS, Windows, Linux; x86_64 and arm64). CMake downloads it automatically;
an extracted SDK can instead be supplied as `-DWGPU_ROOT=/path/to/sdk`.

From the repository root:

```sh
cmake -S native/webgpu -B build/webgpu -DHASHLINK_ROOT=/path/to/hashlink -DCMAKE_BUILD_TYPE=Release
cmake --build build/webgpu --config Release
```

Place `heaps_webgpu.hdll` and the staged wgpu-native dynamic library beside
your application, or make the directory visible to both HashLink and the
system dynamic loader. On macOS with a local HashLink install:

```sh
export HL_PATH="$PWD/build/webgpu"
export DYLD_LIBRARY_PATH="$PWD/build/webgpu:/path/to/hashlink/lib"
cd samples/build/base2D
haxe base2D_hl.hxml
hl base2D.hl
```

Compile with `-lib heaps -lib hlsdl` as usual. No rendering define is required.
The old `-lib hldx`, `-D dx12`, `-D hlvk`, and `-D usegl` configurations
are intentionally not accepted: use SDL3/WebGPU instead. The native binaries
are not committed to Git.

JavaScript: compile the ordinary JS sample HXML and serve over localhost/HTTPS
in a WebGPU-capable browser. No native module or WebGL fallback.

VSync is requested via the normal window property; the native adapter chooses
FIFO, or Immediate/Mailbox when available. If the adapter supports only FIFO,
the actual VSync property stays true. WebGPU handles platform graphics API
selection independently.

## Current implementation

- GPU buffer and texture uploads, native texture copies/readback, render targets
  and MRT, depth and stencil, samplers, mipmaps, shader and pipeline caches.
- HXSL translation into WGSL; vertex/fragment pipeline creation, indexed draws,
  CPU-authored indexed instancing and command buffers.
- Frames with a minimized/occluded surface are skipped without failing the app.
- Feature flags are conservative. GPU-driven indirect-count draws, bindless,
  wireframe, DLSS/FSR and MSAA are not implemented in this branch. Native GPU timestamps are available through the opt-in below.
  Compute primitives exist but compute/storage integration is not advertised as
  a complete supported feature. The browser's readback API is async; synchronous
  texture/screen readback is only implemented natively. The native SDK bundle for Windows has been runtime-tested; Linux remains unverified.


## Experimental native performance and profiling (HashLink)

Rebuild the pinned native HDLL before enabling extensions. These defines are
independent and opt-in during development:

- `heaps_webgpu_immediates`: pack small per-draw parameters into native
  immediate data, with a uniform-buffer fallback if the feature or limit is
  unavailable. Go and JS retain the UBO path.
- `heaps_webgpu_upload_range`: avoid a redundant CPU byte-range copy before
  queue uploads on HL. A queued write is used only if the current encoder has
  not referenced that buffer; otherwise ordered staging preserves draw order.
- `heaps_webgpu_submission_tracking`: completion tickets per logical frame;
  pages and retired handles survive intermediate submissions and readbacks.
- `heaps_webgpu_transient_geometry`: internal fully initialized transient
  vertex buffers use disjoint slices of pooled 256 KiB pages. Upload the entire
  buffer once before drawing and dispose in the same logical frame. These
  buffers cannot be copied or read back. Other buffers and non-HL targets use
  the regular allocation path. Temporary RenderContext batch geometry opts in.
- `heaps_webgpu_timestamps`: real GPU timestamp/elapsed queries with asynchronous
  query-page resolution and map readback. The engine requests timestamp features
  only with this define and checks an actual GPU timestamp pair at device
  initialization. Check `driver.hasFeature(TimestampQueries)`; do not assume
  `Queries` (which includes sample/occlusion queries). `h3d.impl.Benchmark`
  accepts either capability. Values are nanoseconds relative to a device-local
  origin; no CPU timestamp substitution. `queryResultAvailable()` is
  nonblocking, `queryResult()` may wait if needed. If timestamps inside render
  passes are unavailable, querying can end a pass and perturb profiling.

Native cached groups are invalidated when referenced textures, storage buffers,
or evicted upload pages are disposed. Cached texture views and bind groups are
released after the logical frame completes. This is resource lifetime
management; it does not claim to measure physical VRAM availability.

Windows RTX 3060 (2027-01-02): the new regression fixtures
`WebGPUDriverRegressionTest`, `WebGPUReallocTest`,
`WebGPUUploadOrderingTest`, `WebGPUTimestampTest`,
`WebGPUResourceLifetimeTest`, `WebGPUTransientGeometryTest` and
`WebGPUReadbackTest` passed on actual Vulkan, DX12 and WGPU OpenGL.
JS Base2D/Base3D compile. The final snapshot was also runtime-tested on
Apple A18 Pro / Metal: 11 regression invocations passed, including index
shadow, MRT, 13 color formats, bind-group disposal, upload ordering and
transient geometry (with fallback paths). The native GPU timestamp probe
reported unavailable on this device, so it was skipped rather than replaced
with CPU timing. The Go/Metal fallback passed 36 interleaved draw/readback
checks. Browser and Linux GPU execution remain unverified.

Paired offscreen measurements (1280x720, three frames per completion group)
showed the temporary geometry workload improving from 2.02 ms on original
OpenGL to 1.05 ms on WebGPU/Metal; 500 individual texture-switching draws
were approximately equal (1.01 ms). Single-batch and 3D workloads still
had higher Metal overhead. These are amortized frame costs, not display
refresh or individual frame latency; native encoder completion and drawable
acquisition remain important bottlenecks.
## Validation

```sh
python3 tools/check-platform-boundary.py
haxe -cp . -cp tests -lib format -main PlatformCoreTest --interp
haxe -cp . -cp tests -lib format -lib hlsdl -main WebGPUReadbackTest -hl build/webgpu/readback.hl
hl build/webgpu/readback.hl
```

The readback test renders a textured quad, including a native GPU texture copy,
and checks exact drawn and background colors on the real adapter. It also checks
clear/upload ordering and byte-exact clear/readback/upload/readback round trips
for supported color formats. RG11B10UF render targets require the corresponding
optional WebGPU feature.

Compile all public API types and official samples with:

```sh
haxe all.hxml
(cd samples && haxe all.hxml)
```

Only JS and HashLink/SDL templates are built; removed targets in existing
generated sample directories are ignored.

### Verified on macOS arm64 (Metal), 2026-12-30

- Architecture boundary audit (389 files) and platform core: passed.
- Native module built with wgpu-native v29.0.1.1; full HL and JS API checks passed.
- Official sample build: 96/96 (48 HL and 48 JS, no skipped builds).
- Real Metal headless rendering: 18/18 smoke tests (Base2D, Base3D, Shadows, Pbr,
  MeshBatch, Skin, Domkit, Texts, PbrLights, Blur, CubeTexture, Filters, Mask,
  Particles2d, Sao, ScreenSpaceReflection, ShaderAdvanced, Stencil).
- Native readback: exact quad/background colors, GPU texture copy, command
  ordering and 13 supported color format round trips passed.

The smoke checks require successful GPU submission and several rendered frames;
they are not visual equivalence or performance benchmarks. Browser compilation is verified, but browser GPU execution and Linux remain unverified. See the more recent Windows results above.
Unsupported features and formats are not counted as runtime passes.

## Attribution

The WGSL emitter and initial driver were adapted from
[NotMyBugs Team/Nipa](https://github.com/NMB-Team/Nipa) at `0f76ff0`,
and the API bindings/native bridge from
[NotMyBugs Team/Bael](https://github.com/NMB-Team/Bael) at `6e47d07`.
Their MIT notices, and the wgpu-native MIT/Apache notices, are preserved in
`native/webgpu/licenses/`. The original Heaps license remains at the root.

### HashLink allocation reductions

The native bridge passes the existing HL byte payload to synchronous native calls instead of allocating a `BytesData` wrapper every time. The per-render-pass offset scratch arrays are reused by exact length (native recording consumes them synchronously). Native enum lookup tries canonical values first and falls back to the original normalization for noncanonical aliases. No new HDLL entry point or feature flag is required for these three changes. `WebGPUNativeEnumsTest` checks canonical values, normalized aliases, null and invalid cases.

### Temporary quad submission

`Engine.renderTransientQuads(data, vertices)` is the internal helper used by h2d buffered drawing. With `heaps_webgpu_transient_geometry` on HashLink, it reuses one disposed CPU-side `Buffer` wrapper per engine (unavailable to nested calls while in use) but allocates a fresh disjoint arena slice for every draw. Other targets and extension-disabled builds use the normal temporary buffer fallback. Each draw retains its own GPU slice; a partial submission before upload still uses the existing ordered fallback. Contiguous HL float data is copied directly to not-yet-flushed arena storage, with explicit range checks. Selecting another single buffer of the same format updates only resource references, not the cached vertex mapping. The regression test supports `heaps_webgpu_transient_pool_test` to alternate single and double quads across page boundaries while preserving one explicit delayed-upload fixture.
