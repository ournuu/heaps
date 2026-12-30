# Platform-independent Heaps (experimental branch)

**Historical baseline:** this document describes the platform-independent branch. For the WebGPU-only successor see [WEBGPU.md](WEBGPU.md).

Base: upstream Heaps `f09d6588`, branch `platform-independent`. This is a local refactor, not a new renderer and not a fork of Nipa. No existing project needs to depend on it yet.

## Dependency direction

```text
Game / samples
    ↓
h2d, h3d (scene graph, materials, rendering logic), hxsl (shader IR)
    ↓                       ↓
Portable hxd resource/app  Driver contracts and capability profiles
    ↓                       ↓
hxd.platform.* ─────────── h3d.impl.DriverTypes / concrete GPU drivers
    ↓
Existing low-level window, system, I/O, native buffer, device and codec adapters
    ↓
Haxe target libraries / SDL / OpenGL / WebGL / DirectX / Vulkan / audio APIs
```

The runtime core does not select a target with `#if hl`, `#if js`, `#if sys`, `#if hlsdl`, etc. It calls the service or chooses an algorithm using the selected graphics backend's capabilities. Build flags describing functionality (`editor`, `render_graph`, `multidriver`, etc.) are still valid. Native adapters may depend on upper-level *contracts* (e.g. `Driver` or `Pixels`), not the other way around.

## Responsibilities

| Layer | Responsibility |
|---|---|
| `hxd.platform.Graphics` | Driver factory, native texture format, backend-specific capability/profile defaults, feature requests and indirect-count policy. `configure()` can supply a compatible driver/profile before engine creation. |
| `h3d.impl.DriverTypes` | Compile-time native GPU handle representations. `h3d.impl.Driver` keeps the existing public aliases and rendering contract. No dynamic boxing of GPU buffers or textures added. |
| `hxd.platform.Runtime` | Native event pump, frame lifecycle, timer default, runtime diagnostics and reflection/GC adaptations. |
| `hxd.platform.Memory` | Efficient HL zero-copy float views/blits, JS typed-array views, portable fallback; pixel fill, integer bit packing and shader buffer access. |
| `hxd.platform.Files`, `Storage` | Local resource invalidation, diagnostic file output, material/model metadata, persistent saves. `hxd.Save` keeps its existing override hooks. |
| `hxd.platform.Images`, `Fonts`, `Audio`, `VideoBackend` | Target-specific image decoding, font rasterization, audio driver/format selection and video playback. High-level resource and drawable APIs remain the caller-facing layer. |
| `hxd.platform.EditorProps` | Optional editor UI adapter; core materials/renderer no longer know about jQuery. |
| `hxd.platform.ResourceCache` | Platform-specific resource-map implementation. |

Existing low-level modules (`hxd.System.*`, `hxd.Window.*`, `hxd.File`, `hxd.BitmapData`, `hxd.Cursor`, `hxd.Pad`, `hxd.FloatBuffer`, `hxd.IndexBuffer`, `hxd.impl` memory primitives, `hxd.fs`, `hxd.net`, `hxd.snd` codecs/drivers) remain low-level adapters. They intentionally retain target-specific implementations. This avoids a cosmetic mass rename and preserves source APIs. Offline shader-cache builders, asset embedding and platform-specific tools are also outside the runtime boundary.

## Graphics capabilities instead of target assumptions

- `Engine` delegates driver creation. `LoadingScene` delegates polling; neither knows SDL or DirectX.
- `MeshBatch`, `GPUMeshBatch`, `Skin`, `Blendshape`, `LightBuffer`, and `Texture` use the backend profile, not the Haxe compiler target. CPU/GPU blendshape implementations and existing allocation policies are preserved.
- Native buffer access is inline where it was inline before. Eval has an explicit portable vector-copy fallback.
- Shader variants specialize by capability; cascade loops retain dynamic/unrolled variants. Shader parameters and native float data remain statically typed at the boundary.
- The scene `Video` delegates decoding/playback; it only manages its tile and drawing. Runtime public property access is preserved, but binary/reflection compatibility of moved types is not guaranteed.

## Adding another target/backend

1. Implement `System` and `Window` for that target (following the current `.hl.hx`/`.js.hx` override convention), or supply equivalent low-level services. Adapt input/audio and file storage only where needed.
2. Implement `h3d.impl.Driver`, plus the native typed handles in `DriverTypes`. Configure `Graphics` with the capability profile and feature hooks. Render algorithms should not need to check the target.
3. Adapt the specific services in `hxd.platform` (buffer storage/views, image codecs, text or audio, as necessary) rather than modifying scenes or materials. Keep the Haxe standard-library fallbacks where appropriate.
4. Run the headless core test, boundary check, and official examples. A WebGPU provider or a Go target is **not implemented** by this refactor; this establishes the separation for that work. `Graphics.configure()` supports a driver compatible with the compiled native-handle ABI; switching between unrelated GPU handle ABIs at runtime would be a separate design.

## Checks

```sh
python3 tools/check-platform-boundary.py
haxe -cp . -cp tests -lib format -main PlatformCoreTest --interp
```

The Eval test does not open a window: it tests the portable buffer/pixel path, injects a `NullDriver`, initializes an engine and submits a real 2D scene draw to the driver. This is not proof of GPU rendering on Eval or Go.

Official samples are generated with `samples/gen.hxml` as usual. Build the generated `_hl.hxml`, `_js.hxml` and `_hldx12.hxml` projects. `hl <sample>.hl` runs local SDL/OpenGL samples. DX12 can be compiled here but not run on macOS. The local test harness in `.platform-test/` records results and keeps temporary dependencies separate from global Haxelib/Lix installations.

### Verification on macOS (2026-12-30)

- Haxe 4.3.7; HashLink 2.0.0; official upstream revision `f09d6588`.
- The boundary audit passed for 388 runtime files. The headless Eval regression passed with one submitted draw call.
- All 48 upstream sample projects compiled for each of HL/SDL, JS/WebGL and HL/DX12 (144/144 configurations). The broad upstream `all.hxml` compilation also succeeded for JS, HL/SDL, DX11 and DX12, with dependencies supplied from the isolated local scope/paths.
- Actual Mac OpenGL (Apple A18 Pro, GL 4.1) smoke: Base2D, Base3D, Shadows, PBR, MeshBatch, Skin, DomKit and Texts reached rendered frames with non-zero draw calls. The test wrapper calls the original sample entry point and waits for three observed rendered intervals; it does not modify the sample sources.
- PbrLights compiled but encountered a pre-existing Mac OpenGL shader failure: GLSL 150 output uses `floatBitsToInt`, which the shader compiler rejects. Reproduced the same error from the untouched upstream revision, using the same sample/dependencies and machine. No unrelated GL driver workaround was added.
- JS and DirectX execution, optional HL video decoding, Vulkan, and editor-specific UI rendering were not runtime-tested. Performance was not benchmarked. The Go/WebGPU backends are not yet implemented.

The local Lix scope is configured for this checkout, so an example can be built and run directly without touching the global library setup:

```sh
cd samples/build/base2D
haxe base2D_hl.hxml
hl base2D.hl
```

The baseline and final compile logs, including the PbrLights comparison, are in the ignored `.platform-test/` directory.
