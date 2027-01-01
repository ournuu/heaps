// Package bridge is the Go host for the common Heaps WebGPU driver.
// It converts the existing native adapter's flat descriptors to typed wgpu
// descriptors. No engine policy or shader logic belongs here.
package bridge

import (
	"errors"
	"fmt"
	"github.com/go-webgpu/webgpu/wgpu"
	g "github.com/gogpu/gputypes"
	"os"
	"path/filepath"
	"runtime"
	"sync"
)

type Handle struct {
	value   any
	kind    string
	owner   *gpuHost
	release func() // device-level explicit release
	state   *resourceState
	cleanup runtime.Cleanup
}

// Resources are tracked independently from their public handles. GC cleanups
// enqueue release only; all WebGPU calls remain on the host/render thread.
type resourceState struct {
	host    *gpuHost
	release func()
}
type gpuHost struct {
	instance      *wgpu.Instance
	adapter       *wgpu.Adapter
	device        *wgpu.Device
	surface       *wgpu.Surface
	acquired      *Handle
	format        g.TextureFormat
	capabilities  *wgpu.SurfaceCapabilities
	width, height int32
	vsync         bool
	resources     map[*resourceState]struct{}
	cleanupMu     sync.Mutex
	pending       []*resourceState
}

func must[T any](v T, err error) T {
	if err != nil {
		panic(err)
	}
	return v
}
func check(err error) {
	if err != nil {
		panic(err)
	}
}
func obj[T any](h *Handle) T {
	if h == nil || h.value == nil {
		panic("WebGPU invalid/released handle")
	}
	return h.value.(T)
}
func host(h *Handle) *gpuHost { return obj[*gpuHost](h) }
func res[T interface{ Release() }](h *gpuHost, v T) *Handle {
	state := &resourceState{host: h, release: v.Release}
	h.cleanupMu.Lock()
	h.resources[state] = struct{}{}
	h.cleanupMu.Unlock()
	r := &Handle{value: v, kind: fmt.Sprintf("%T", v), owner: h, state: state}
	r.cleanup = runtime.AddCleanup(r, enqueueRelease, state)
	return r
}
func enqueueRelease(state *resourceState) {
	h := state.host
	h.cleanupMu.Lock()
	if _, ok := h.resources[state]; ok {
		h.pending = append(h.pending, state)
	}
	h.cleanupMu.Unlock()
}
func (h *gpuHost) releaseState(state *resourceState) {
	h.cleanupMu.Lock()
	_, ok := h.resources[state]
	delete(h.resources, state)
	h.cleanupMu.Unlock()
	if ok && state.release != nil {
		state.release()
	}
}
func (h *gpuHost) drain() {
	h.cleanupMu.Lock()
	pending := h.pending
	h.pending = nil
	h.cleanupMu.Unlock()
	for _, r := range pending {
		h.releaseState(r)
	}
}
func Close(h *Handle) {
	if h == nil || h.value == nil {
		return
	}
	if h.state != nil {
		h.cleanup.Stop()
		h.owner.releaseState(h.state)
		h.state = nil
	} else if h.release != nil {
		h.release()
	}
	h.value = nil
	h.release = nil
}
func besideExecutable(name string) string {
	exe, err := os.Executable()
	if err != nil {
		return ""
	}
	dir := filepath.Dir(exe)
	for _, p := range []string{filepath.Join(dir, name), filepath.Join(dir, "lib", name)} {
		if st, err := os.Stat(p); err == nil && st.Mode().IsRegular() {
			return p
		}
	}
	return ""
}

// Undefined sentinels preserve WebGPU defaults for every unrelated limit.
func attachmentLimits(bytes uint32) *wgpu.Limits {
	return &wgpu.Limits{
		MaxTextureDimension1D:                     ^uint32(0),
		MaxTextureDimension2D:                     ^uint32(0),
		MaxTextureDimension3D:                     ^uint32(0),
		MaxTextureArrayLayers:                     ^uint32(0),
		MaxBindGroups:                             ^uint32(0),
		MaxBindGroupsPlusVertexBuffers:            ^uint32(0),
		MaxBindingsPerBindGroup:                   ^uint32(0),
		MaxDynamicUniformBuffersPerPipelineLayout: ^uint32(0),
		MaxDynamicStorageBuffersPerPipelineLayout: ^uint32(0),
		MaxSampledTexturesPerShaderStage:          ^uint32(0),
		MaxSamplersPerShaderStage:                 ^uint32(0),
		MaxStorageBuffersPerShaderStage:           ^uint32(0),
		MaxStorageTexturesPerShaderStage:          ^uint32(0),
		MaxUniformBuffersPerShaderStage:           ^uint32(0),
		MaxUniformBufferBindingSize:               ^uint64(0),
		MaxStorageBufferBindingSize:               ^uint64(0),
		MinUniformBufferOffsetAlignment:           ^uint32(0),
		MinStorageBufferOffsetAlignment:           ^uint32(0),
		MaxVertexBuffers:                          ^uint32(0),
		MaxBufferSize:                             ^uint64(0),
		MaxVertexAttributes:                       ^uint32(0),
		MaxVertexBufferArrayStride:                ^uint32(0),
		MaxInterStageShaderVariables:              ^uint32(0),
		MaxColorAttachments:                       ^uint32(0),
		MaxColorAttachmentBytesPerSample:          bytes,
		MaxComputeWorkgroupStorageSize:            ^uint32(0),
		MaxComputeInvocationsPerWorkgroup:         ^uint32(0),
		MaxComputeWorkgroupSizeX:                  ^uint32(0),
		MaxComputeWorkgroupSizeY:                  ^uint32(0),
		MaxComputeWorkgroupSizeZ:                  ^uint32(0),
		MaxComputeWorkgroupsPerDimension:          ^uint32(0),
	}
}
func Open(window *Window, software bool) *Handle {
	// Honour an explicit user override, then look beside the executable.
	// The binding itself still handles its usual cwd and system search.
	if os.Getenv("WGPU_NATIVE_PATH") == "" {
		name := "libwgpu_native.so"
		if runtime.GOOS == "darwin" {
			name = "libwgpu_native.dylib"
		} else if runtime.GOOS == "windows" {
			name = "wgpu_native.dll"
		}
		if path := besideExecutable(name); path != "" {
			check(os.Setenv("WGPU_NATIVE_PATH", path))
		}
	}
	check(wgpu.Init())
	h := &gpuHost{resources: make(map[*resourceState]struct{}), format: g.TextureFormatRGBA8Unorm}
	defer func() {
		if e := recover(); e != nil {
			h.close()
			panic(e)
		}
	}()
	h.instance = must(wgpu.CreateInstance(nil))
	if window != nil {
		h.surface = makeSurface(h.instance, window)
	}
	h.adapter = must(h.instance.RequestAdapter(&wgpu.RequestAdapterOptions{CompatibleSurface: h.surface, ForceFallbackAdapter: software}))
	// Match the existing native backend: request supported optional formats
	// and the adapter's color attachment byte budget for deferred rendering.
	desc := &wgpu.DeviceDescriptor{}
	for _, f := range []wgpu.FeatureName{wgpu.FeatureNameTextureCompressionBC, wgpu.FeatureNameFloat32Filterable, wgpu.FeatureNameFloat32Blendable, wgpu.FeatureNameRG11B10UfloatRenderable} {
		if h.adapter.HasFeature(f) {
			desc.RequiredFeatures = append(desc.RequiredFeatures, f)
		}
	}
	limits := h.adapter.Limits()
	if limits.MaxColorAttachmentBytesPerSample != 0 {
		desc.RequiredLimits = attachmentLimits(limits.MaxColorAttachmentBytesPerSample)
	}
	h.device = must(h.adapter.RequestDevice(desc))
	if h.surface != nil {
		h.capabilities = must(h.surface.GetCapabilities(h.adapter))
		if len(h.capabilities.Formats) == 0 {
			panic("WebGPU no surface formats")
		}
		h.format = h.capabilities.Formats[0]
		for _, f := range h.capabilities.Formats {
			if f == g.TextureFormatBGRA8Unorm || f == g.TextureFormatRGBA8Unorm {
				h.format = f
				break
			}
		}
	}
	return &Handle{value: h, release: h.close}
}
func (h *gpuHost) close() {
	if h.device != nil {
		h.device.Poll(true)
	}
	h.drain()
	h.cleanupMu.Lock()
	remaining := make([]*resourceState, 0, len(h.resources))
	for r := range h.resources {
		remaining = append(remaining, r)
	}
	h.cleanupMu.Unlock()
	for _, r := range remaining {
		h.releaseState(r)
	}
	if h.surface != nil {
		h.surface.Release()
		h.surface = nil
	}
	if h.device != nil {
		h.device.Release()
		h.device = nil
	}
	if h.adapter != nil {
		h.adapter.Release()
		h.adapter = nil
	}
	if h.instance != nil {
		h.instance.Release()
		h.instance = nil
	}
}
func Format(h *Handle) int32 { return int32(host(h).format) }
func Alignment(h *Handle) int32 {
	return int32(host(h).device.Limits().MinUniformBufferOffsetAlignment)
}
func Backend(h *Handle) int32 { return int32(must(host(h).adapter.Info()).BackendType) }
func Software(h *Handle) bool { return must(host(h).adapter.Info()).AdapterType == wgpu.AdapterTypeCPU }
func Rg11b10Renderable(h *Handle) bool {
	return host(h).device.HasFeature(wgpu.FeatureNameRG11B10UfloatRenderable)
}
func Configure(handle *Handle, w, height int32, vsync bool) bool {
	h := host(handle)
	if h.surface == nil {
		return false
	}
	if w <= 0 || height <= 0 {
		return vsync
	}
	mode := g.PresentModeFifo
	if !vsync {
		for _, m := range h.capabilities.PresentModes {
			if m == g.PresentModeImmediate || m == g.PresentModeMailbox {
				mode = m
				break
			}
		}
	}
	usage := g.TextureUsageRenderAttachment
	if h.capabilities.Usages&g.TextureUsageCopySrc != 0 {
		usage |= g.TextureUsageCopySrc
	}
	alpha := h.capabilities.AlphaModes[0]
	check(h.surface.Configure(h.device, &wgpu.SurfaceConfiguration{Format: h.format, Usage: usage, Width: uint32(w), Height: uint32(height), PresentMode: mode, AlphaMode: alpha}))
	h.width = w
	h.height = height
	h.vsync = mode == g.PresentModeFifo
	return h.vsync
}
func Acquire(handle *Handle) *Handle {
	h := host(handle)
	st, _, err := h.surface.GetCurrentTexture()
	if err != nil {
		if st != nil {
			st.Release()
		}
		if errors.Is(err, wgpu.ErrSurfaceOccluded) || errors.Is(err, wgpu.ErrSurfaceTimeout) {
			return nil
		}
		if errors.Is(err, wgpu.ErrSurfaceNeedsReconfigure) {
			Configure(handle, h.width, h.height, h.vsync)
			return nil
		}
		panic(err)
	}
	h.acquired = res(h, st.Texture)
	return h.acquired
}
func Present(handle *Handle) {
	h := host(handle)
	if err := h.surface.Present(); err != nil {
		if h.acquired != nil {
			h.acquired.state.release = nil
			Close(h.acquired)
		}
		h.acquired = nil
		panic(err)
	}
	h.acquired = nil
}
func Poll(h *Handle, wait bool) bool { d := host(h); d.drain(); return d.device.Poll(wait) }
func Buffer(h *Handle, size, usage int32, mapped bool) *Handle {
	d := host(h)
	return res(d, must(d.device.CreateBuffer(&wgpu.BufferDescriptor{Size: uint64(size), Usage: g.BufferUsage(usage), MappedAtCreation: mapped})))
}
func WriteBuffer(h, b *Handle, offset int32, data []byte) {
	check(host(h).device.Queue().WriteBuffer(obj[*wgpu.Buffer](b), uint64(offset), data))
}
func MappedWrite(h *Handle, data []byte) {
	b := obj[*wgpu.Buffer](h)
	copy(must(b.MappedRange(0, uint64(len(data)))).Bytes(), data)
	check(b.Unmap())
}
func ReadBuffer(h, b *Handle, data []byte) bool {
	buf := obj[*wgpu.Buffer](b)
	if err := buf.MapAsyncBlocking(host(h).device, wgpu.MapModeRead, 0, uint64(len(data))); err != nil {
		return false
	}
	copy(data, must(buf.MappedRange(0, uint64(len(data)))).Bytes())
	check(buf.Unmap())
	return true
}
func extent(w, h, l int32) g.Extent3D {
	return g.Extent3D{Width: uint32(w), Height: uint32(h), DepthOrArrayLayers: uint32(l)}
}
func origin(x, y, z int32) g.Origin3D { return g.Origin3D{X: uint32(x), Y: uint32(y), Z: uint32(z)} }
func texcopy(t *Handle, mip, x, y, z int32) wgpu.ImageCopyTexture {
	return wgpu.ImageCopyTexture{Texture: obj[*wgpu.Texture](t), MipLevel: uint32(mip), Origin: origin(x, y, z), Aspect: wgpu.TextureAspectAll}
}
func Texture(h *Handle, format, dim, usage, w, height, layers, mips int32) *Handle {
	d := host(h)
	return res(d, must(d.device.CreateTexture(&wgpu.TextureDescriptor{Format: g.TextureFormat(format), Dimension: g.TextureDimension(dim), Usage: g.TextureUsage(usage), Size: extent(w, height, layers), MipLevelCount: uint32(mips), SampleCount: 1})))
}
func View(h *Handle, dim, aspect, mip, mips, layer, layers int32) *Handle {
	return res(h.owner, must(obj[*wgpu.Texture](h).CreateView(&wgpu.TextureViewDescriptor{Dimension: g.TextureViewDimension(dim), Aspect: wgpu.TextureAspect(aspect), BaseMipLevel: uint32(mip), MipLevelCount: uint32(mips), BaseArrayLayer: uint32(layer), ArrayLayerCount: uint32(layers)})))
}
func WriteTexture(h, t *Handle, data []byte, mip, x, y, z, row, rows, w, height, layers int32) {
	dst := texcopy(t, mip, x, y, z)
	size := extent(w, height, layers)
	check(host(h).device.Queue().WriteTexture(&dst, data, &wgpu.ImageDataLayout{BytesPerRow: uint32(row), RowsPerImage: uint32(rows)}, &size))
}
func Shader(h *Handle, data []byte) *Handle {
	d := host(h)
	check(d.device.PushErrorScope(wgpu.ErrorFilterValidation))
	shader, err := d.device.CreateShaderModuleWGSL(string(data))
	validation, popErr := d.device.PopErrorScope()
	if popErr != nil || validation != nil || err != nil {
		if shader != nil {
			shader.Release()
		}
		if popErr != nil {
			panic(popErr)
		}
		if validation != nil {
			panic(validation)
		}
		panic(err)
	}
	return res(d, shader)
}

func Sampler(h *Handle, u, v, w, mag, min, mip int32, lod float32) *Handle {
	d := host(h)
	return res(d, must(d.device.CreateSampler(&wgpu.SamplerDescriptor{AddressModeU: g.AddressMode(u), AddressModeV: g.AddressMode(v), AddressModeW: g.AddressMode(w), MagFilter: g.FilterMode(mag), MinFilter: g.FilterMode(min), MipmapFilter: g.MipmapFilterMode(mip), LodMinClamp: lod, LodMaxClamp: 32, Anisotropy: 1})))
}
func GroupLayout(h *Handle, data []int32) *Handle {
	d := host(h)
	entries := make([]wgpu.BindGroupLayoutEntry, 0, len(data)/7)
	for i := 0; i < len(data); i += 7 {
		a := data[i : i+7]
		e := wgpu.BindGroupLayoutEntry{Binding: uint32(a[0]), Visibility: g.ShaderStage(a[1])}
		switch a[2] {
		case 0:
			e.Buffer = &g.BufferBindingLayout{Type: g.BufferBindingType(a[3] - 1), HasDynamicOffset: a[4] != 0, MinBindingSize: uint64(a[5])}
		case 1:
			e.Texture = &g.TextureBindingLayout{SampleType: g.TextureSampleType(a[3] - 1), ViewDimension: g.TextureViewDimension(a[4])}
		case 2:
			e.Sampler = &g.SamplerBindingLayout{Type: g.SamplerBindingType(a[3] - 1)}
		default:
			panic("Unsupported WebGPU binding")
		}
		entries = append(entries, e)
	}
	return res(d, must(d.device.CreateBindGroupLayoutSimple(entries)))
}
func PipelineLayout(h *Handle, a []*Handle) *Handle {
	d := host(h)
	layouts := make([]*wgpu.BindGroupLayout, len(a))
	for i, v := range a {
		layouts[i] = obj[*wgpu.BindGroupLayout](v)
	}
	return res(d, must(d.device.CreatePipelineLayoutSimple(layouts)))
}
func Group(h, layout *Handle, a []*Handle, data []int32) *Handle {
	d := host(h)
	entries := make([]wgpu.BindGroupEntry, len(a))
	for i, v := range a {
		e := wgpu.BindGroupEntry{Binding: uint32(data[i*3])}
		switch x := v.value.(type) {
		case *wgpu.Buffer:
			e.Buffer = x
			e.Offset = uint64(data[i*3+1])
			e.Size = uint64(data[i*3+2])
			if data[i*3+2] < 0 {
				e.Size = ^uint64(0)
			}
		case *wgpu.Sampler:
			e.Sampler = x
		case *wgpu.TextureView:
			e.TextureView = x
		default:
			panic(fmt.Sprintf("Unsupported WebGPU resource binding=%d type=%T original=%s", e.Binding, v.value, v.kind))
		}
		entries[i] = e
	}
	return res(d, must(d.device.CreateBindGroupSimple(obj[*wgpu.BindGroupLayout](layout), entries)))
}
func vertexFormat(v int32) g.VertexFormat {
	for i, x := range []int32{0, 2, 3, 5, 6, 8, 9, 11, 12, 14, 15, 17, 18, 20, 21, 23, 24, 26, 27, 28, 29, 30, 31, 32, 33, 34, 35, 36, 37, 38, 39, 40} {
		if x == v {
			return g.VertexFormat(i)
		}
	}
	panic(fmt.Sprintf("Unsupported vertex format %d", v))
}
func RenderPipeline(h, layout, vs, fs *Handle, vertices, colors, settings []int32, slope float32) *Handle {
	d := host(h)
	var attributes [][]wgpu.VertexAttribute
	var buffers []wgpu.VertexBufferLayout
	for i := 0; i < len(vertices); i += 5 {
		a := vertices[i : i+5]
		slot := int(a[0])
		for len(attributes) <= slot {
			attributes = append(attributes, nil)
			buffers = append(buffers, wgpu.VertexBufferLayout{})
		}
		attributes[slot] = append(attributes[slot], wgpu.VertexAttribute{ShaderLocation: uint32(a[1]), Offset: uint64(a[2]), Format: vertexFormat(a[3])})
		buffers[slot].ArrayStride = uint64(a[4])
		buffers[slot].StepMode = g.VertexStepModeVertex
	}
	for i, a := range attributes {
		if len(a) > 0 {
			buffers[i].AttributeCount = uintptr(len(a))
			buffers[i].Attributes = &a[0]
		}
	}
	targets := make([]wgpu.ColorTargetState, 0, len(colors)/8)
	for i := 0; i < len(colors); i += 8 {
		a := colors[i : i+8]
		t := wgpu.ColorTargetState{Format: g.TextureFormat(a[0]), WriteMask: g.ColorWriteMask(a[1])}
		if a[2] != 0 {
			t.Blend = &wgpu.BlendState{Color: wgpu.BlendComponent{Operation: g.BlendOperation(a[2]), SrcFactor: g.BlendFactor(a[3]), DstFactor: g.BlendFactor(a[4])}, Alpha: wgpu.BlendComponent{Operation: g.BlendOperation(a[5]), SrcFactor: g.BlendFactor(a[6]), DstFactor: g.BlendFactor(a[7])}}
		}
		targets = append(targets, t)
	}
	a := settings
	topology := map[int32]g.PrimitiveTopology{1: g.PrimitiveTopologyPointList, 2: g.PrimitiveTopologyLineList, 3: g.PrimitiveTopologyLineStrip, 4: g.PrimitiveTopologyTriangleList, 5: g.PrimitiveTopologyTriangleStrip}[a[0]]
	desc := wgpu.RenderPipelineDescriptor{Layout: obj[*wgpu.PipelineLayout](layout), Vertex: wgpu.VertexState{Module: obj[*wgpu.ShaderModule](vs), EntryPoint: "main", Buffers: buffers}, Primitive: wgpu.PrimitiveState{Topology: topology, FrontFace: g.FrontFace(a[1] - 1), CullMode: g.CullMode(a[2] - 1)}, Multisample: wgpu.MultisampleState{Count: 1, Mask: 0xffffffff}, Fragment: &wgpu.FragmentState{Module: obj[*wgpu.ShaderModule](fs), EntryPoint: "main", Targets: targets}}
	if a[3] != 0 {
		stencil := func(i int) wgpu.StencilFaceState {
			return wgpu.StencilFaceState{Compare: g.CompareFunction(a[i]), FailOp: g.StencilOperation(a[i+1]), DepthFailOp: g.StencilOperation(a[i+2]), PassOp: g.StencilOperation(a[i+3])}
		}
		desc.DepthStencil = &wgpu.DepthStencilState{Format: g.TextureFormat(a[3]), DepthWriteEnabled: a[4] != 0, DepthCompare: g.CompareFunction(a[5]), DepthBias: a[6], StencilReadMask: uint32(a[7]), StencilWriteMask: uint32(a[8]), StencilFront: stencil(9), StencilBack: stencil(13), DepthBiasSlopeScale: slope}
	}
	return res(d, must(d.device.CreateRenderPipeline(&desc)))
}
func Encoder(h *Handle) *Handle {
	d := host(h)
	return res(d, must(d.device.CreateCommandEncoder(nil)))
}
func RenderPass(h *Handle, views []*Handle, ops []int32, vals []float32, depth *Handle, ds []int32, clearDepth float32) *Handle {
	a := make([]wgpu.RenderPassColorAttachment, len(views))
	for i, v := range views {
		c := vals[i*4 : i*4+4]
		a[i] = wgpu.RenderPassColorAttachment{View: obj[*wgpu.TextureView](v), LoadOp: g.LoadOp(ops[i*2]), StoreOp: g.StoreOp(ops[i*2+1]), ClearValue: wgpu.Color{R: float64(c[0]), G: float64(c[1]), B: float64(c[2]), A: float64(c[3])}}
	}
	desc := wgpu.RenderPassDescriptor{ColorAttachments: a}
	if depth != nil {
		desc.DepthStencilAttachment = &wgpu.RenderPassDepthStencilAttachment{View: obj[*wgpu.TextureView](depth), DepthLoadOp: g.LoadOp(ds[0]), DepthStoreOp: g.StoreOp(ds[1]), DepthReadOnly: ds[2] != 0, DepthClearValue: clearDepth, StencilLoadOp: g.LoadOp(ds[3]), StencilStoreOp: g.StoreOp(ds[4]), StencilReadOnly: ds[5] != 0, StencilClearValue: uint32(ds[6])}
	}
	return res(h.owner, must(obj[*wgpu.CommandEncoder](h).BeginRenderPass(&desc)))
}
func SetPipeline(h, p *Handle) {
	obj[*wgpu.RenderPassEncoder](h).SetPipeline(obj[*wgpu.RenderPipeline](p))
}
func offsets(a []int32) []uint32 {
	out := make([]uint32, len(a))
	for i, v := range a {
		out[i] = uint32(v)
	}
	return out
}
func SetGroup(h *Handle, slot int32, p *Handle, a []int32) {
	obj[*wgpu.RenderPassEncoder](h).SetBindGroup(uint32(slot), obj[*wgpu.BindGroup](p), offsets(a))
}
func Vertex(h *Handle, slot int32, b *Handle) {
	obj[*wgpu.RenderPassEncoder](h).SetVertexBuffer(uint32(slot), obj[*wgpu.Buffer](b), 0, ^uint64(0))
}
func Index(h, b *Handle, fmt int32) {
	obj[*wgpu.RenderPassEncoder](h).SetIndexBuffer(obj[*wgpu.Buffer](b), g.IndexFormat(fmt), 0, ^uint64(0))
}
func Scissor(h *Handle, x, y, w, height int32) {
	obj[*wgpu.RenderPassEncoder](h).SetScissorRect(uint32(x), uint32(y), uint32(w), uint32(height))
}
func Draw(h *Handle, count, instances, start, base, first int32) {
	obj[*wgpu.RenderPassEncoder](h).DrawIndexed(uint32(count), uint32(instances), uint32(start), base, uint32(first))
}
func EndPass(h *Handle) { obj[*wgpu.RenderPassEncoder](h).End(); Close(h) }
func StencilReference(h *Handle, i int32) {
	obj[*wgpu.RenderPassEncoder](h).SetStencilReference(uint32(i))
}
func CopyBuffer(h, a *Handle, aoff int32, b *Handle, boff, size int32) {
	obj[*wgpu.CommandEncoder](h).CopyBufferToBuffer(obj[*wgpu.Buffer](a), uint64(aoff), obj[*wgpu.Buffer](b), uint64(boff), uint64(size))
}
func CopyTexture(h, a, b *Handle, w, height, layers, mip int32) {
	obj[*wgpu.CommandEncoder](h).CopyTextureToTexture(obj[*wgpu.Texture](a), obj[*wgpu.Texture](b), []wgpu.TextureCopy{{Source: texcopy(a, mip, 0, 0, 0), Destination: texcopy(b, mip, 0, 0, 0), Size: extent(w, height, layers)}})
}
func CopyTextureBuffer(h, t, b *Handle, w, height, row, mip, layer, x, y int32) {
	obj[*wgpu.CommandEncoder](h).CopyTextureToBuffer(obj[*wgpu.Texture](t), obj[*wgpu.Buffer](b), []wgpu.BufferTextureCopy{{BufferLayout: wgpu.ImageDataLayout{BytesPerRow: uint32(row), RowsPerImage: uint32(height)}, TextureBase: texcopy(t, mip, x, y, layer), Size: extent(w, height, 1)}})
}
func Finish(d, h *Handle) *Handle {
	r := res(host(d), must(obj[*wgpu.CommandEncoder](h).Finish()))
	Close(h)
	return r
}
func Submit(h *Handle, a []*Handle) {
	commands := make([]*wgpu.CommandBuffer, len(a))
	for i, v := range a {
		commands[i] = obj[*wgpu.CommandBuffer](v)
	}
	must(host(h).device.Queue().Submit(commands...))
	for _, v := range a {
		Close(v)
	}
}
func ComputePipeline(h, layout, shader *Handle) *Handle {
	d := host(h)
	return res(d, must(d.device.CreateComputePipelineSimple(obj[*wgpu.PipelineLayout](layout), obj[*wgpu.ShaderModule](shader), "main")))
}
func ComputePass(h *Handle) *Handle {
	return res(h.owner, must(obj[*wgpu.CommandEncoder](h).BeginComputePass(nil)))
}
func ComputeSetPipeline(h, p *Handle) {
	obj[*wgpu.ComputePassEncoder](h).SetPipeline(obj[*wgpu.ComputePipeline](p))
}
func ComputeSetGroup(h *Handle, slot int32, p *Handle, a []int32) {
	obj[*wgpu.ComputePassEncoder](h).SetBindGroup(uint32(slot), obj[*wgpu.BindGroup](p), offsets(a))
}
func Dispatch(h *Handle, x, y, z int32) {
	obj[*wgpu.ComputePassEncoder](h).DispatchWorkgroups(uint32(x), uint32(y), uint32(z))
}
func EndCompute(h *Handle) { obj[*wgpu.ComputePassEncoder](h).End(); Close(h) }
