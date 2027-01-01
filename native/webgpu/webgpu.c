/* Adapted from Bael under MIT; see licenses/Bael-MIT. */
#define HL_NAME(n) heaps_webgpu_##n
#include <hl.h>
#include <SDL3/SDL.h>
#include <SDL3/SDL_metal.h>
#include <stdbool.h>
#include <stdio.h>
#if defined(_WIN32)
#undef _GUID
#include <windows.h>
#else
#include <time.h>
#endif
#include <webgpu/wgpu.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

typedef enum {
	WEBGPU_DEVICE,
	WEBGPU_BUFFER,
	WEBGPU_TEXTURE,
	WEBGPU_VIEW,
	WEBGPU_SAMPLER,
	WEBGPU_SHADER,
	WEBGPU_GROUP_LAYOUT,
	WEBGPU_PIPELINE_LAYOUT,
	WEBGPU_GROUP,
	WEBGPU_PIPELINE,
	WEBGPU_ENCODER,
	WEBGPU_PASS,
	WEBGPU_COMMAND,
	WEBGPU_COMPUTE,
	WEBGPU_COMPUTE_PASS,
	WEBGPU_SUBMISSION,
	WEBGPU_TIMESTAMP_PAGE
} webgpu_kind;
typedef struct {
	WGPUInstance instance;
	WGPUAdapter adapter;
	WGPUDevice device;
	WGPUQueue queue;
	WGPUSurface surface;
	WGPUTextureFormat format;
	WGPUTextureUsage surface_usage;
	WGPUPresentMode fast_mode;
	WGPUPresentMode present_mode;
	int width, height;
	uint64_t timestamp_origin;
#if defined(__APPLE__)
	void* metal_view;
#endif
} webgpu_device;
typedef struct webgpu_handle {
	void (*finalize)(struct webgpu_handle*);
	webgpu_kind kind;
	void* value;
} webgpu_handle;

typedef struct {
    SDL_AtomicInt refs;
    SDL_AtomicInt status;
} webgpu_submission;

static void submission_release(webgpu_submission *ticket) {
    if (SDL_AtomicDecRef(&ticket->refs)) free(ticket);
}
static void submission_done(WGPUQueueWorkDoneStatus status, WGPUStringView message, void *data, void *unused) {
    webgpu_submission *ticket = data;
    SDL_SetAtomicInt(&ticket->status, status == WGPUQueueWorkDoneStatus_Success ? 1 : -1);
    submission_release(ticket);
}

// Each page owns a query set, resolve buffer and async map-read buffer.
// The native callback holds a separate reference; no GC memory crosses threads.
typedef struct {
    WGPUQuerySet queries;
    WGPUBuffer resolve;
    WGPUBuffer readback;
    SDL_AtomicInt refs;
    SDL_AtomicInt status;
    int capacity;
    int used;
    double period;
    uint64_t origin;
} webgpu_timestamp_page;

static void timestamp_release(webgpu_timestamp_page *p) {
    if (!SDL_AtomicDecRef(&p->refs)) return;
    if (p->readback) {
        if (SDL_GetAtomicInt(&p->status) == 1) wgpuBufferUnmap(p->readback);
        wgpuBufferRelease(p->readback);
    }
    if (p->resolve) wgpuBufferRelease(p->resolve);
    if (p->queries) wgpuQuerySetRelease(p->queries);
    free(p);
}

static void timestamp_mapped(WGPUMapAsyncStatus status, WGPUStringView msg, void *data, void *unused) {
    webgpu_timestamp_page *p = data;
    SDL_SetAtomicInt(&p->status, status == WGPUMapAsyncStatus_Success ? 1 : -1);
    timestamp_release(p);
}

static webgpu_timestamp_page *timestamp_create(webgpu_device *d, int capacity) {
    webgpu_timestamp_page *p = calloc(1,sizeof(*p));
    if (!p) return NULL;
    SDL_SetAtomicInt(&p->refs, 1);
    p->capacity = capacity;
    p->period = wgpuQueueGetTimestampPeriod(d->queue);
    p->origin = d->timestamp_origin;
    WGPUQuerySetDescriptor q = WGPU_QUERY_SET_DESCRIPTOR_INIT;
    q.type = WGPUQueryType_Timestamp;
    q.count = capacity;
    p->queries = wgpuDeviceCreateQuerySet(d->device,&q);
    WGPUBufferDescriptor b = WGPU_BUFFER_DESCRIPTOR_INIT;
    b.size = (uint64_t)capacity * 8;
    b.usage = WGPUBufferUsage_QueryResolve | WGPUBufferUsage_CopySrc;
    p->resolve = wgpuDeviceCreateBuffer(d->device,&b);
    b.usage = WGPUBufferUsage_CopyDst | WGPUBufferUsage_MapRead;
    p->readback = wgpuDeviceCreateBuffer(d->device,&b);
    if (!p->queries || !p->resolve || !p->readback || !(p->period > 0)) {
        timestamp_release(p);
        return NULL;
    }
    return p;
}

static void timestamp_resolve(webgpu_timestamp_page *p, WGPUCommandEncoder enc, int used) {
    p->used = used;
    wgpuCommandEncoderResolveQuerySet(enc,p->queries,0,used,p->resolve,0);
    wgpuCommandEncoderCopyBufferToBuffer(enc,p->resolve,0,p->readback,0,(uint64_t)used*8);
}

static void timestamp_map(webgpu_timestamp_page *p) {
    SDL_AtomicIncRef(&p->refs);
    WGPUBufferMapCallbackInfo cb = WGPU_BUFFER_MAP_CALLBACK_INFO_INIT;
    cb.mode = WGPUCallbackMode_AllowProcessEvents;
    cb.callback = timestamp_mapped;
    cb.userdata1 = p;
    wgpuBufferMapAsync(p->readback,WGPUMapMode_Read,0,(size_t)p->used*8,cb);
}

static bool timestamp_read(webgpu_timestamp_page *p, vbyte *output, int count) {
    if (SDL_GetAtomicInt(&p->status) != 1 || count != p->used) return false;
    const uint64_t *v = wgpuBufferGetConstMappedRange(p->readback,0,(size_t)count*8);
    if (v) for (int i=0;i<count;i++) {
        // Subtract in integer space before converting to double; absolute
        // counters may be ~1e18, losing hundreds of nanoseconds of precision.
        double ns=v[i]>=p->origin ? (double)(v[i]-p->origin)*p->period : -1.0;
        memcpy(output+i*8,&ns,8);
    }
    wgpuBufferUnmap(p->readback);
    SDL_SetAtomicInt(&p->status,0);
    p->used=0;
    return v != NULL;
}

#define THANDLE _ABSTRACT(heaps_webgpu_handle)
#define TWIN _ABSTRACT(sdl_window)

static void release_handle(webgpu_handle* h) {
	if (!h || !h->value)
		return;
	void* v = h->value;
	h->value = NULL;

	switch (h->kind) {
		case WEBGPU_DEVICE:
			{
				webgpu_device* d = v;

				if (d->surface)
					wgpuSurfaceUnconfigure(d->surface);

				if (d->device)
					wgpuDeviceDestroy(d->device);

				if (d->queue)
					wgpuQueueRelease(d->queue);

				if (d->device)
					wgpuDeviceRelease(d->device);

				if (d->surface)
					wgpuSurfaceRelease(d->surface);

				if (d->adapter)
					wgpuAdapterRelease(d->adapter);

				if (d->instance)
					wgpuInstanceRelease(d->instance);
#if defined(__APPLE__)
				if (d->metal_view)
					SDL_Metal_DestroyView(d->metal_view);
#endif
				free(d);
				break;
			}
		case WEBGPU_BUFFER:
			wgpuBufferRelease(v);
			break;
		case WEBGPU_TEXTURE:
			wgpuTextureRelease(v);
			break;
		case WEBGPU_VIEW:
			wgpuTextureViewRelease(v);
			break;
		case WEBGPU_SAMPLER:
			wgpuSamplerRelease(v);
			break;
		case WEBGPU_SHADER:
			wgpuShaderModuleRelease(v);
			break;
		case WEBGPU_GROUP_LAYOUT:
			wgpuBindGroupLayoutRelease(v);
			break;
		case WEBGPU_PIPELINE_LAYOUT:
			wgpuPipelineLayoutRelease(v);
			break;
		case WEBGPU_GROUP:
			wgpuBindGroupRelease(v);
			break;
		case WEBGPU_PIPELINE:
			wgpuRenderPipelineRelease(v);
			break;
		case WEBGPU_ENCODER:
			wgpuCommandEncoderRelease(v);
			break;
		case WEBGPU_PASS:
			wgpuRenderPassEncoderRelease(v);
			break;
		case WEBGPU_COMMAND:
			wgpuCommandBufferRelease(v);
			break;
		case WEBGPU_COMPUTE:
			wgpuComputePipelineRelease(v);
			break;
		case WEBGPU_COMPUTE_PASS:
			wgpuComputePassEncoderRelease(v);
			break;
		case WEBGPU_SUBMISSION:
			submission_release(v);
			break;
		case WEBGPU_TIMESTAMP_PAGE:
			timestamp_release(v);
			break;
	}
}

static webgpu_handle* wrap(webgpu_kind kind, void* v) {
	if (!v)
		hl_error("WebGPU object creation failed");
	webgpu_handle* h = hl_gc_alloc_finalizer(sizeof(*h));
	h->finalize = release_handle;
	h->kind = kind;
	h->value = v;

	return h;
}

static void* get(webgpu_handle* h, webgpu_kind kind) {
	if (!h || !h->value || h->kind != kind)
		hl_error("Invalid or disposed WebGPU handle");

	return h->value;
}

static webgpu_device* device(webgpu_handle* h) {
	return get(h, WEBGPU_DEVICE);
}

static void adapter_callback(WGPURequestAdapterStatus status, WGPUAdapter adapter, WGPUStringView message, void* data, void* unused) {
	WGPUAdapter* result = data;

	if (status != WGPURequestAdapterStatus_Success)
		fprintf(stderr, "WebGPU adapter: %.*s\n", (int)message.length, message.data);
	*result = adapter ? adapter : (WGPUAdapter)(uintptr_t)1;
}
static void device_callback(WGPURequestDeviceStatus status, WGPUDevice dev, WGPUStringView message, void* data, void* unused) {
	WGPUDevice* result = data;

	if (status != WGPURequestDeviceStatus_Success)
		fprintf(stderr, "WebGPU device: %.*s\n", (int)message.length, message.data);
	*result = dev ? dev : (WGPUDevice)(uintptr_t)1;
}
static void gpu_error(WGPUDevice const* dev, WGPUErrorType type, WGPUStringView message, void* a, void* b) {
	fprintf(stderr, "WebGPU: %.*s\n", (int)message.length, message.data);
}
static void wait_event(void) {
#if defined(_WIN32)
	Sleep(1);
#else
	struct timespec delay = { 0, 1000000 };
	nanosleep(&delay, NULL);
#endif
}
static WGPUSurface create_surface(webgpu_device* d, SDL_Window* window) {
    WGPUSurfaceDescriptor desc = WGPU_SURFACE_DESCRIPTOR_INIT;
#if defined(__APPLE__)
    d->metal_view = SDL_Metal_CreateView(window);
    if (!d->metal_view) return NULL;
    WGPUSurfaceSourceMetalLayer source = WGPU_SURFACE_SOURCE_METAL_LAYER_INIT;
    source.layer = SDL_Metal_GetLayer(d->metal_view);
    desc.nextInChain = &source.chain;
    return wgpuInstanceCreateSurface(d->instance, &desc);
#elif defined(_WIN32)
    SDL_PropertiesID props = SDL_GetWindowProperties(window);
    WGPUSurfaceSourceWindowsHWND source = WGPU_SURFACE_SOURCE_WINDOWS_HWND_INIT;
    source.hwnd = SDL_GetPointerProperty(props, SDL_PROP_WINDOW_WIN32_HWND_POINTER, NULL);
    source.hinstance = SDL_GetPointerProperty(props, SDL_PROP_WINDOW_WIN32_INSTANCE_POINTER, NULL);
    desc.nextInChain = &source.chain;
    return wgpuInstanceCreateSurface(d->instance, &desc);
#else
    SDL_PropertiesID props = SDL_GetWindowProperties(window);
    void* display = SDL_GetPointerProperty(props, SDL_PROP_WINDOW_WAYLAND_DISPLAY_POINTER, NULL);
    if (display) {
        WGPUSurfaceSourceWaylandSurface source = WGPU_SURFACE_SOURCE_WAYLAND_SURFACE_INIT;
        source.display = display;
        source.surface = SDL_GetPointerProperty(props, SDL_PROP_WINDOW_WAYLAND_SURFACE_POINTER, NULL);
        desc.nextInChain = &source.chain;
        return wgpuInstanceCreateSurface(d->instance, &desc);
    }
    WGPUSurfaceSourceXlibWindow source = WGPU_SURFACE_SOURCE_XLIB_WINDOW_INIT;
    source.display = SDL_GetPointerProperty(props, SDL_PROP_WINDOW_X11_DISPLAY_POINTER, NULL);
    source.window = SDL_GetNumberProperty(props, SDL_PROP_WINDOW_X11_WINDOW_NUMBER, 0);
    if (!source.display || !source.window) return NULL;
    desc.nextInChain = &source.chain;
    return wgpuInstanceCreateSurface(d->instance, &desc);
#endif
}

HL_PRIM SDL_Window* HL_NAME(window_create)(int width, int height, bool fixed, bool hidden) {
    SDL_WindowFlags flags = hidden ? SDL_WINDOW_HIDDEN : 0;
    if (!fixed) flags |= SDL_WINDOW_RESIZABLE;
#if defined(__APPLE__)
    flags |= SDL_WINDOW_METAL;
#endif
    SDL_Window* w = SDL_CreateWindow("Heaps", width, height, flags);
    if (!w) hl_error("SDL WebGPU window creation failed");
    SDL_SetWindowPosition(w, SDL_WINDOWPOS_CENTERED, SDL_WINDOWPOS_CENTERED);
    SDL_StartTextInput(w);
    return w;
}
DEFINE_PRIM(TWIN, window_create, _I32 _I32 _BOOL _BOOL);

typedef struct {
	WGPUPopErrorScopeStatus status;
	WGPUErrorType type;
} webgpu_error_scope;
static void scope_callback(WGPUPopErrorScopeStatus status, WGPUErrorType type, WGPUStringView message, void* data, void* unused) {
	webgpu_error_scope* scope = data;
	scope->type = type;

	if (type != WGPUErrorType_NoError)
		fprintf(stderr, "WebGPU validation: %.*s\n", (int)message.length, message.data);
	scope->status = status;
}
static webgpu_handle* checked(webgpu_device* d, webgpu_kind kind, void* value) {
	webgpu_error_scope result = { 0 };
	WGPUPopErrorScopeCallbackInfo cb = WGPU_POP_ERROR_SCOPE_CALLBACK_INFO_INIT;
	cb.mode = WGPUCallbackMode_AllowProcessEvents;
	cb.callback = scope_callback;
	cb.userdata1 = &result;
	wgpuDevicePopErrorScope(d->device, cb);

	while (!result.status) {
		wgpuInstanceProcessEvents(d->instance);
		wgpuDevicePoll(d->device, false, NULL);
	}

	webgpu_handle* h = wrap(kind, value);

	if (result.status != WGPUPopErrorScopeStatus_Success || result.type != WGPUErrorType_NoError) {
		release_handle(h);
		hl_error("WebGPU validation failed; see shader or descriptor diagnostics");
	}

	return h;
}

static webgpu_handle* open_device(void* window,bool software,bool enable_timestamps) {
	webgpu_device* d = calloc(1, sizeof(*d));

	if (!d)
		hl_error("WebGPU device allocation failed");
	webgpu_handle* h = wrap(WEBGPU_DEVICE, d);
	d->instance = wgpuCreateInstance(NULL);

	if (!d->instance) {
		release_handle(h);
		hl_error("WebGPU instance unavailable");
	}

	if (window) {
		d->surface = create_surface(d, window);

		if (!d->surface) {
			release_handle(h);
			hl_error("WebGPU surface unavailable");
		}
	}

	WGPURequestAdapterOptions opts = WGPU_REQUEST_ADAPTER_OPTIONS_INIT;
	opts.powerPreference = WGPUPowerPreference_HighPerformance;
	opts.forceFallbackAdapter = software;
	opts.compatibleSurface = d->surface;
	WGPURequestAdapterCallbackInfo acb = WGPU_REQUEST_ADAPTER_CALLBACK_INFO_INIT;
	acb.mode = WGPUCallbackMode_AllowProcessEvents;
	acb.callback = adapter_callback;
	acb.userdata1 = &d->adapter;
	wgpuInstanceRequestAdapter(d->instance, &opts, acb);

	while (!d->adapter) {
		wgpuInstanceProcessEvents(d->instance);
		wait_event();
	}

	if (d->adapter == (WGPUAdapter)(uintptr_t)1) {
		d->adapter = NULL;
		release_handle(h);
		hl_error("WebGPU adapter unavailable");
	}

	WGPUDeviceDescriptor dd = WGPU_DEVICE_DESCRIPTOR_INIT;
	dd.uncapturedErrorCallbackInfo.callback = gpu_error;
	WGPUFeatureName features[8];
	size_t count = 0;

	if (wgpuAdapterHasFeature(d->adapter, WGPUFeatureName_TextureCompressionBC))
		features[count++] = WGPUFeatureName_TextureCompressionBC;

	if (wgpuAdapterHasFeature(d->adapter, WGPUFeatureName_Float32Filterable))
		features[count++] = WGPUFeatureName_Float32Filterable;

	if (wgpuAdapterHasFeature(d->adapter, WGPUFeatureName_Float32Blendable))
		features[count++] = WGPUFeatureName_Float32Blendable;
	if (wgpuAdapterHasFeature(d->adapter, WGPUFeatureName_RG11B10UfloatRenderable))
		features[count++] = WGPUFeatureName_RG11B10UfloatRenderable;
	// Request encoder timestamps only when both the standard and native
	// feature are advertised. Pass timestamps avoid splitting render passes.
	if (enable_timestamps && wgpuAdapterHasFeature(d->adapter,WGPUFeatureName_TimestampQuery) &&
	    wgpuAdapterHasFeature(d->adapter,(WGPUFeatureName)WGPUNativeFeature_TimestampQueryInsideEncoders)) {
	    features[count++]=WGPUFeatureName_TimestampQuery;
	    features[count++]=(WGPUFeatureName)WGPUNativeFeature_TimestampQueryInsideEncoders;
	    if (wgpuAdapterHasFeature(d->adapter,(WGPUFeatureName)WGPUNativeFeature_TimestampQueryInsidePasses))
	        features[count++]=(WGPUFeatureName)WGPUNativeFeature_TimestampQueryInsidePasses;
	}
	// Request the native feature only when supported; the shader path has a UBO fallback.
    // Heaps' deferred renderer can use more than the WebGPU minimum 32 bytes/pixel.
    WGPULimits supported = WGPU_LIMITS_INIT;
    WGPULimits requested = WGPU_LIMITS_INIT;
    if (wgpuAdapterGetLimits(d->adapter, &supported) == WGPUStatus_Success) {
        requested.maxColorAttachmentBytesPerSample = supported.maxColorAttachmentBytesPerSample;
          if (wgpuAdapterHasFeature(d->adapter, (WGPUFeatureName)WGPUNativeFeature_Immediates) && supported.maxImmediateSize >= 16) {
              features[count++] = (WGPUFeatureName)WGPUNativeFeature_Immediates;
              requested.maxImmediateSize = supported.maxImmediateSize < 256 ? supported.maxImmediateSize : 256;
          }
        dd.requiredLimits = &requested;
    }
	dd.requiredFeatureCount = count;
	dd.requiredFeatures = features;
	WGPURequestDeviceCallbackInfo dcb = WGPU_REQUEST_DEVICE_CALLBACK_INFO_INIT;
	dcb.mode = WGPUCallbackMode_AllowProcessEvents;
	dcb.callback = device_callback;
	dcb.userdata1 = &d->device;
	wgpuAdapterRequestDevice(d->adapter, &dd, dcb);

	while (!d->device) {
		wgpuInstanceProcessEvents(d->instance);
		wait_event();
	}

	if (d->device == (WGPUDevice)(uintptr_t)1) {
		d->device = NULL;
		release_handle(h);
		hl_error("WebGPU device unavailable");
	}

	d->queue = wgpuDeviceGetQueue(d->device);
	d->format = WGPUTextureFormat_RGBA8Unorm;

	if (d->surface) {
		WGPUSurfaceCapabilities caps = WGPU_SURFACE_CAPABILITIES_INIT;

		if (wgpuSurfaceGetCapabilities(d->surface, d->adapter, &caps) != WGPUStatus_Success || !caps.formatCount) {
			release_handle(h);
			hl_error("WebGPU surface has no compatible formats");
		}

		d->surface_usage = WGPUTextureUsage_RenderAttachment | (caps.usages & WGPUTextureUsage_CopySrc);
		d->format = caps.formats[0];

		for (size_t i = 0; i < caps.formatCount; i++)
			if (caps.formats[i] == WGPUTextureFormat_BGRA8Unorm)
				d->format = caps.formats[i];
		d->fast_mode = WGPUPresentMode_Fifo;
        for (size_t i = 0; i < caps.presentModeCount; i++) {
            if (caps.presentModes[i] == WGPUPresentMode_Mailbox) d->fast_mode = WGPUPresentMode_Mailbox;
        }
        for (size_t i = 0; i < caps.presentModeCount; i++) {
            if (caps.presentModes[i] == WGPUPresentMode_Immediate) d->fast_mode = WGPUPresentMode_Immediate;
        }
        wgpuSurfaceCapabilitiesFreeMembers(caps);
	}

	return h;
}
HL_PRIM webgpu_handle* HL_NAME(open)(void *window,bool software) { return open_device(window,software,false); }
DEFINE_PRIM(THANDLE,open,TWIN _BOOL);
HL_PRIM webgpu_handle* HL_NAME(open_profile)(void *window,bool software) { return open_device(window,software,true); }
DEFINE_PRIM(THANDLE,open_profile,TWIN _BOOL);
HL_PRIM void HL_NAME(close)(webgpu_handle* h) {
	release_handle(h);
}
DEFINE_PRIM(_VOID, close, THANDLE);
HL_PRIM int HL_NAME(format)(webgpu_handle* h) {
	return device(h)->format;
}
DEFINE_PRIM(_I32, format, THANDLE);
HL_PRIM int HL_NAME(alignment)(webgpu_handle* h) {
	WGPULimits v = WGPU_LIMITS_INIT;
	wgpuDeviceGetLimits(device(h)->device, &v);

	return v.minUniformBufferOffsetAlignment;
}
DEFINE_PRIM(_I32, alignment, THANDLE);
HL_PRIM int HL_NAME(backend)(webgpu_handle* h) {
    WGPUAdapterInfo a = WGPU_ADAPTER_INFO_INIT;
    wgpuAdapterGetInfo(device(h)->adapter, &a);
    int backend = a.backendType;
    wgpuAdapterInfoFreeMembers(a);
    return backend;
}
DEFINE_PRIM(_I32, backend, THANDLE);
HL_PRIM bool HL_NAME(software)(webgpu_handle* h) {
	WGPUAdapterInfo a = WGPU_ADAPTER_INFO_INIT;
	wgpuAdapterGetInfo(device(h)->adapter, &a);
	bool r = a.adapterType == WGPUAdapterType_CPU;
	wgpuAdapterInfoFreeMembers(a);

	return r;
}
DEFINE_PRIM(_BOOL, software, THANDLE);
HL_PRIM bool HL_NAME(rg11b10_renderable)(webgpu_handle* h) {
	return wgpuDeviceHasFeature(device(h)->device, WGPUFeatureName_RG11B10UfloatRenderable);
}
DEFINE_PRIM(_BOOL, rg11b10_renderable, THANDLE);
static void configure_surface(webgpu_device* d) {
    WGPUSurfaceConfiguration cfg = WGPU_SURFACE_CONFIGURATION_INIT;
    cfg.device = d->device;
    cfg.width = d->width;
    cfg.height = d->height;
    cfg.format = d->format;
    cfg.usage = d->surface_usage;
    cfg.presentMode = d->present_mode;
    cfg.alphaMode = WGPUCompositeAlphaMode_Auto;
    wgpuSurfaceConfigure(d->surface, &cfg);
}
HL_PRIM bool HL_NAME(configure)(webgpu_handle* h, int width, int height, bool vsync) {
    webgpu_device* d = device(h);
    if (!d->surface) return false;
    d->width = width;
    d->height = height;
    d->present_mode = vsync ? WGPUPresentMode_Fifo : d->fast_mode;
    configure_surface(d);
    return d->present_mode == WGPUPresentMode_Fifo;
}
DEFINE_PRIM(_BOOL, configure, THANDLE _I32 _I32 _BOOL);
HL_PRIM webgpu_handle* HL_NAME(acquire)(webgpu_handle* h) {
	webgpu_device* d = device(h);

	if (!d->surface)
		return NULL;
	WGPUSurfaceTexture t = WGPU_SURFACE_TEXTURE_INIT;
	wgpuSurfaceGetCurrentTexture(d->surface, &t);

	if (t.status != WGPUSurfaceGetCurrentTextureStatus_SuccessOptimal && t.status != WGPUSurfaceGetCurrentTextureStatus_SuccessSuboptimal) {
		if ((int)t.status != (int)WGPUSurfaceGetCurrentTextureStatus_Occluded && t.status != WGPUSurfaceGetCurrentTextureStatus_Timeout)
			fprintf(stderr, "WebGPU acquire status=%d\n", t.status);
		if (t.texture)
			wgpuTextureRelease(t.texture);
		if (t.status == WGPUSurfaceGetCurrentTextureStatus_Outdated) configure_surface(d);

		return NULL;
	}

	return wrap(WEBGPU_TEXTURE, t.texture);
}
DEFINE_PRIM(THANDLE, acquire, THANDLE);
HL_PRIM void HL_NAME(present)(webgpu_handle* h) {
	webgpu_device* d = device(h);

	if (d->surface)
		wgpuSurfacePresent(d->surface);
}
DEFINE_PRIM(_VOID, present, THANDLE);
HL_PRIM bool HL_NAME(poll)(webgpu_handle* h, bool wait) {
	return wgpuDevicePoll(device(h)->device, wait, NULL);
}
DEFINE_PRIM(_BOOL, poll, THANDLE _BOOL);
HL_PRIM void HL_NAME(poll_submissions)(webgpu_handle* h, bool wait) {
    webgpu_device *d = device(h);
    wgpuDevicePoll(d->device, wait, NULL);
    wgpuInstanceProcessEvents(d->instance);
}
DEFINE_PRIM(_VOID, poll_submissions, THANDLE _BOOL);
HL_PRIM webgpu_handle* HL_NAME(track_submission)(webgpu_handle* h) {
    webgpu_submission *ticket = calloc(1,sizeof(*ticket));
    if (!ticket) hl_error("WebGPU submission allocation failed");
    SDL_SetAtomicInt(&ticket->refs, 2);
    WGPUQueueWorkDoneCallbackInfo cb = WGPU_QUEUE_WORK_DONE_CALLBACK_INFO_INIT;
    cb.mode = WGPUCallbackMode_AllowProcessEvents;
    cb.callback = submission_done;
    cb.userdata1 = ticket;
    wgpuQueueOnSubmittedWorkDone(device(h)->queue, cb);
    return wrap(WEBGPU_SUBMISSION, ticket);
}
DEFINE_PRIM(THANDLE, track_submission, THANDLE);
HL_PRIM int HL_NAME(submission_status)(webgpu_handle* h) {
    webgpu_submission *ticket = get(h,WEBGPU_SUBMISSION);
    return SDL_GetAtomicInt(&ticket->status);
}
DEFINE_PRIM(_I32, submission_status, THANDLE);
HL_PRIM int HL_NAME(immediate_limit)(webgpu_handle* h) {
    WGPUDevice dev = device(h)->device;
    WGPULimits limits = WGPU_LIMITS_INIT;
    if (!wgpuDeviceHasFeature(dev, (WGPUFeatureName)WGPUNativeFeature_Immediates) ||
        wgpuDeviceGetLimits(dev, &limits) != WGPUStatus_Success) return 0;
    return limits.maxImmediateSize;
}
DEFINE_PRIM(_I32, immediate_limit, THANDLE);

// A feature bit alone is not proof of working timestamps. Some adapters
// advertise support yet return only zero. Probe with actual queued work.
HL_PRIM int HL_NAME(timestamp_caps)(webgpu_handle *h) {
    webgpu_device *d=device(h);
    if (!wgpuDeviceHasFeature(d->device,WGPUFeatureName_TimestampQuery) ||
        !wgpuDeviceHasFeature(d->device,(WGPUFeatureName)WGPUNativeFeature_TimestampQueryInsideEncoders)) return 0;
    webgpu_timestamp_page *p=timestamp_create(d,2);
    if (!p) return 0;
    WGPUBufferDescriptor b=WGPU_BUFFER_DESCRIPTOR_INIT;
    b.size=4096;b.usage=WGPUBufferUsage_CopyDst;
    WGPUBuffer scratch=wgpuDeviceCreateBuffer(d->device,&b);
    WGPUCommandEncoder enc=wgpuDeviceCreateCommandEncoder(d->device,NULL);
    wgpuCommandEncoderWriteTimestamp(enc,p->queries,0);
    wgpuCommandEncoderClearBuffer(enc,scratch,0,4096);
    wgpuCommandEncoderWriteTimestamp(enc,p->queries,1);
    timestamp_resolve(p,enc,2);
    WGPUCommandBuffer cmd=wgpuCommandEncoderFinish(enc,NULL);
    wgpuQueueSubmit(d->queue,1,&cmd);
    wgpuCommandBufferRelease(cmd);
    wgpuCommandEncoderRelease(enc);
    wgpuBufferRelease(scratch);
    timestamp_map(p);
    wgpuDevicePoll(d->device,true,NULL);
    wgpuInstanceProcessEvents(d->instance);
    bool valid=false;
    if (SDL_GetAtomicInt(&p->status)==1) {
        const uint64_t *v=wgpuBufferGetConstMappedRange(p->readback,0,16);
        if (v && v[1]>v[0]) {
            d->timestamp_origin=v[0];
            valid=true;
        }
        wgpuBufferUnmap(p->readback);
        SDL_SetAtomicInt(&p->status,0);
    }
    timestamp_release(p);
    if (!valid) return 0;
    return 1 | (wgpuDeviceHasFeature(d->device,(WGPUFeatureName)WGPUNativeFeature_TimestampQueryInsidePasses)?2:0);
}
DEFINE_PRIM(_I32,timestamp_caps,THANDLE);

HL_PRIM webgpu_handle* HL_NAME(timestamp_page)(webgpu_handle *h,int capacity) {
    if (capacity < 1 || capacity > 256) hl_error("Invalid WebGPU timestamp page capacity");
    return wrap(WEBGPU_TIMESTAMP_PAGE,timestamp_create(device(h),capacity));
}
DEFINE_PRIM(THANDLE,timestamp_page,THANDLE _I32);

HL_PRIM void HL_NAME(timestamp_write)(webgpu_handle *cmd,webgpu_handle *page,int slot,bool in_pass) {
    webgpu_timestamp_page *p=get(page,WEBGPU_TIMESTAMP_PAGE);
    if (slot < 0 || slot >= p->capacity) hl_error("Invalid WebGPU timestamp slot");
    if (in_pass)
        wgpuRenderPassEncoderWriteTimestamp(get(cmd,WEBGPU_PASS),p->queries,slot);
    else
        wgpuCommandEncoderWriteTimestamp(get(cmd,WEBGPU_ENCODER),p->queries,slot);
}
DEFINE_PRIM(_VOID,timestamp_write,THANDLE THANDLE _I32 _BOOL);

HL_PRIM void HL_NAME(timestamp_resolve)(webgpu_handle *page,webgpu_handle *encoder,int count) {
    webgpu_timestamp_page *p=get(page,WEBGPU_TIMESTAMP_PAGE);
    if (count < 1 || count > p->capacity) hl_error("Invalid WebGPU timestamp count");
    timestamp_resolve(p,get(encoder,WEBGPU_ENCODER),count);
}
DEFINE_PRIM(_VOID,timestamp_resolve,THANDLE THANDLE _I32);

HL_PRIM void HL_NAME(timestamp_map)(webgpu_handle *page) {
    timestamp_map(get(page,WEBGPU_TIMESTAMP_PAGE));
}
DEFINE_PRIM(_VOID,timestamp_map,THANDLE);

HL_PRIM int HL_NAME(timestamp_status)(webgpu_handle *page) {
    webgpu_timestamp_page *p=get(page,WEBGPU_TIMESTAMP_PAGE);
    return SDL_GetAtomicInt(&p->status);
}
DEFINE_PRIM(_I32,timestamp_status,THANDLE);

HL_PRIM bool HL_NAME(timestamp_read)(webgpu_handle *page,vbyte *data,int count) {
    return timestamp_read(get(page,WEBGPU_TIMESTAMP_PAGE),data,count);
}
DEFINE_PRIM(_BOOL,timestamp_read,THANDLE _BYTES _I32);

HL_PRIM void HL_NAME(timestamp_events)(webgpu_handle *h,bool wait) {
    webgpu_device *d=device(h);
    wgpuDevicePoll(d->device,wait,NULL);
    wgpuInstanceProcessEvents(d->instance);
}
DEFINE_PRIM(_VOID,timestamp_events,THANDLE _BOOL);

HL_PRIM webgpu_handle* HL_NAME(buffer)(webgpu_handle* h, int size, int usage, bool mapped) {
	WGPUBufferDescriptor d = WGPU_BUFFER_DESCRIPTOR_INIT;
	d.size = size;
	d.usage = usage;
	d.mappedAtCreation = mapped;

	return wrap(WEBGPU_BUFFER, wgpuDeviceCreateBuffer(device(h)->device, &d));
}
DEFINE_PRIM(THANDLE, buffer, THANDLE _I32 _I32 _BOOL);
HL_PRIM void HL_NAME(write_buffer)(webgpu_handle* h, webgpu_handle* b, int offset, vbyte* bytes, int size) {
	wgpuQueueWriteBuffer(device(h)->queue, get(b, WEBGPU_BUFFER), offset, bytes, size);
}
DEFINE_PRIM(_VOID, write_buffer, THANDLE THANDLE _I32 _BYTES _I32);
HL_PRIM void HL_NAME(write_buffer_range)(webgpu_handle* h, webgpu_handle* b, int offset, vbyte* bytes, int source, int size) {
    wgpuQueueWriteBuffer(device(h)->queue, get(b, WEBGPU_BUFFER), offset, bytes + source, size);
}
DEFINE_PRIM(_VOID, write_buffer_range, THANDLE THANDLE _I32 _BYTES _I32 _I32);
HL_PRIM void HL_NAME(mapped_write)(webgpu_handle* h, vbyte* bytes, int size) {
	void* p = wgpuBufferGetMappedRange(get(h, WEBGPU_BUFFER), 0, size);

	if (!p)
		hl_error("WebGPU buffer is not mapped");
	memcpy(p, bytes, size);
	wgpuBufferUnmap(get(h, WEBGPU_BUFFER));
}
DEFINE_PRIM(_VOID, mapped_write, THANDLE _BYTES _I32);
HL_PRIM webgpu_handle* HL_NAME(texture)(webgpu_handle* h, int format, int dim, int usage, int w, int he, int layers, int mips) {
	WGPUTextureDescriptor d = WGPU_TEXTURE_DESCRIPTOR_INIT;
	d.format = format;
	d.dimension = dim;
	d.usage = usage;
	d.size = (WGPUExtent3D){ w, he, layers };
	d.mipLevelCount = mips;

	return wrap(WEBGPU_TEXTURE, wgpuDeviceCreateTexture(device(h)->device, &d));
}
DEFINE_PRIM(THANDLE, texture, THANDLE _I32 _I32 _I32 _I32 _I32 _I32 _I32);
HL_PRIM webgpu_handle* HL_NAME(view)(webgpu_handle* h, int dim, int aspect, int mip, int mips, int layer, int layers) {
	WGPUTextureViewDescriptor d = WGPU_TEXTURE_VIEW_DESCRIPTOR_INIT;
	d.dimension = dim;
	d.aspect = aspect;
	d.baseMipLevel = mip;
	d.mipLevelCount = mips < 0 ? WGPU_MIP_LEVEL_COUNT_UNDEFINED : mips;
	d.baseArrayLayer = layer;
	d.arrayLayerCount = layers < 0 ? WGPU_ARRAY_LAYER_COUNT_UNDEFINED : layers;

	return wrap(WEBGPU_VIEW, wgpuTextureCreateView(get(h, WEBGPU_TEXTURE), &d));
}
DEFINE_PRIM(THANDLE, view, THANDLE _I32 _I32 _I32 _I32 _I32 _I32);
HL_PRIM void HL_NAME(write_texture)(webgpu_handle* h, webgpu_handle* t, vbyte* bytes, int size, int mip, int x, int y, int z, int row, int rows, int width, int height, int layers) {
	WGPUTexelCopyTextureInfo dst = WGPU_TEXEL_COPY_TEXTURE_INFO_INIT;
	dst.texture = get(t, WEBGPU_TEXTURE);
	dst.mipLevel = mip;
	dst.origin = (WGPUOrigin3D){ x, y, z };
	WGPUTexelCopyBufferLayout layout = WGPU_TEXEL_COPY_BUFFER_LAYOUT_INIT;
	layout.bytesPerRow = row;
	layout.rowsPerImage = rows;
	WGPUExtent3D extent = { width, height, layers };
	wgpuQueueWriteTexture(device(h)->queue, &dst, bytes, size, &layout, &extent);
}
DEFINE_PRIM(_VOID, write_texture, THANDLE THANDLE _BYTES _I32 _I32 _I32 _I32 _I32 _I32 _I32 _I32 _I32 _I32);
HL_PRIM webgpu_handle* HL_NAME(shader)(webgpu_handle* h, vbyte* code, int size) {
	WGPUShaderSourceWGSL src = WGPU_SHADER_SOURCE_WGSL_INIT;
	src.code = (WGPUStringView){ (char*)code, size };
	WGPUShaderModuleDescriptor d = WGPU_SHADER_MODULE_DESCRIPTOR_INIT;
	d.nextInChain = &src.chain;
	webgpu_device* dev = device(h);
	wgpuDevicePushErrorScope(dev->device, WGPUErrorFilter_Validation);

	return checked(dev, WEBGPU_SHADER, wgpuDeviceCreateShaderModule(dev->device, &d));
}
DEFINE_PRIM(THANDLE, shader, THANDLE _BYTES _I32);
HL_PRIM webgpu_handle* HL_NAME(sampler)(webgpu_handle* h, int u, int v, int w, int mag, int min, int mip, float lod) {
	WGPUSamplerDescriptor d = WGPU_SAMPLER_DESCRIPTOR_INIT;
	d.addressModeU = u;
	d.addressModeV = v;
	d.addressModeW = w;
	d.magFilter = mag;
	d.minFilter = min;
	d.mipmapFilter = mip;
	d.lodMinClamp = lod;

	return wrap(WEBGPU_SAMPLER, wgpuDeviceCreateSampler(device(h)->device, &d));
}
DEFINE_PRIM(THANDLE, sampler, THANDLE _I32 _I32 _I32 _I32 _I32 _I32 _F32);
HL_PRIM webgpu_handle* HL_NAME(group_layout)(webgpu_handle* h, varray* data) {
	int* v = hl_aptr(data, int);
	int count = data->size / 7;

	if (count > 64 || data->size % 7)
		hl_error("Invalid WebGPU layout");
	WGPUBindGroupLayoutEntry entries[64];

	for (int i = 0; i < count; i++, v += 7) {
		const WGPUBindGroupLayoutEntry entry = WGPU_BIND_GROUP_LAYOUT_ENTRY_INIT;
		entries[i] = entry;
		entries[i].binding = v[0];
		entries[i].visibility = v[1];

		if (v[2] == 0) {
			entries[i].buffer.type = v[3];
			entries[i].buffer.hasDynamicOffset = v[4];
			entries[i].buffer.minBindingSize = v[5];
		} else if (v[2] == 1) {
			entries[i].texture.sampleType = v[3];
			entries[i].texture.viewDimension = v[4];
		} else if (v[2] == 2) {
			entries[i].sampler.type = v[3];
		} else
			hl_error("Unsupported WebGPU layout entry");
	}

	WGPUBindGroupLayoutDescriptor d = WGPU_BIND_GROUP_LAYOUT_DESCRIPTOR_INIT;
	d.entryCount = count;
	d.entries = entries;
	webgpu_device* dev = device(h);
	wgpuDevicePushErrorScope(dev->device, WGPUErrorFilter_Validation);

	return checked(dev, WEBGPU_GROUP_LAYOUT, wgpuDeviceCreateBindGroupLayout(dev->device, &d));
}
DEFINE_PRIM(THANDLE, group_layout, THANDLE _ARR);
static webgpu_handle* make_pipeline_layout(webgpu_handle* h, varray* arr, int immediate_size) {
	int n = arr->size;

	if (n > 8)
		hl_error("Invalid WebGPU pipeline layout");
	WGPUBindGroupLayout layouts[8];
	webgpu_handle** v = hl_aptr(arr, webgpu_handle*);

	for (int i = 0; i < n; i++)
		layouts[i] = get(v[i], WEBGPU_GROUP_LAYOUT);
	WGPUPipelineLayoutDescriptor d = WGPU_PIPELINE_LAYOUT_DESCRIPTOR_INIT;
	d.bindGroupLayoutCount = n;
	d.bindGroupLayouts = layouts;
	d.immediateSize = immediate_size;
	webgpu_device* dev = device(h);
	wgpuDevicePushErrorScope(dev->device, WGPUErrorFilter_Validation);

	return checked(dev, WEBGPU_PIPELINE_LAYOUT, wgpuDeviceCreatePipelineLayout(dev->device, &d));
}
HL_PRIM webgpu_handle* HL_NAME(pipeline_layout)(webgpu_handle* h, varray* arr) {
    return make_pipeline_layout(h, arr, 0);
}
DEFINE_PRIM(THANDLE, pipeline_layout, THANDLE _ARR);
HL_PRIM webgpu_handle* HL_NAME(immediate_pipeline_layout)(webgpu_handle* h, varray* arr, int size) {
    return make_pipeline_layout(h, arr, size);
}
DEFINE_PRIM(THANDLE, immediate_pipeline_layout, THANDLE _ARR _I32);
HL_PRIM webgpu_handle* HL_NAME(group)(webgpu_handle* h, webgpu_handle* layout, varray* arr, varray* data) {
	int count = arr->size;

	if (count > 64 || data->size != count * 3)
		hl_error("Invalid WebGPU group");
	WGPUBindGroupEntry entries[64];
	webgpu_handle** r = hl_aptr(arr, webgpu_handle*);
	int* v = hl_aptr(data, int);

	for (int i = 0; i < count; i++, v += 3) {
		const WGPUBindGroupEntry entry = WGPU_BIND_GROUP_ENTRY_INIT;
		entries[i] = entry;
		entries[i].binding = v[0];

		if (r[i]->kind == WEBGPU_BUFFER) {
			entries[i].buffer = get(r[i], WEBGPU_BUFFER);
			entries[i].offset = v[1];
			entries[i].size = v[2] < 0 ? WGPU_WHOLE_SIZE : v[2];
		} else if (r[i]->kind == WEBGPU_VIEW)
			entries[i].textureView = get(r[i], WEBGPU_VIEW);
		else if (r[i]->kind == WEBGPU_SAMPLER)
			entries[i].sampler = get(r[i], WEBGPU_SAMPLER);
		else
			hl_error("Invalid WebGPU binding");
	}

	WGPUBindGroupDescriptor d = WGPU_BIND_GROUP_DESCRIPTOR_INIT;
	d.layout = get(layout, WEBGPU_GROUP_LAYOUT);
	d.entries = entries;
	d.entryCount = count;

	return wrap(WEBGPU_GROUP, wgpuDeviceCreateBindGroup(device(h)->device, &d));
}
DEFINE_PRIM(THANDLE, group, THANDLE THANDLE _ARR _ARR);
HL_PRIM webgpu_handle* HL_NAME(render_pipeline)(webgpu_handle* h, webgpu_handle* layout, webgpu_handle* vs, webgpu_handle* fs, varray* vertices, varray* colors, varray* settings, float slope) {
	int vn = vertices->size / 5, cn = colors->size / 8;

	if (vn > 32 || cn > 8 || vertices->size % 5 || colors->size % 8 || settings->size != 17)
		hl_error("Invalid WebGPU pipeline descriptor");
	WGPUVertexBufferLayout vb[8];
	WGPUVertexAttribute va[32];
	int* v = hl_aptr(vertices, int);
	int slots = 0;

	for (int i = 0; i < vn; i++, v += 5) {
		int slot = v[0];

		if (slot < 0 || slot >= 8 || slot > slots)
			hl_error("Invalid WebGPU vertex slot");
		const WGPUVertexAttribute attribute = WGPU_VERTEX_ATTRIBUTE_INIT;
		va[i] = attribute;
		va[i].shaderLocation = v[1];
		va[i].offset = v[2];
		va[i].format = v[3];

		if (slot == slots) {
			const WGPUVertexBufferLayout buffer = WGPU_VERTEX_BUFFER_LAYOUT_INIT;
			vb[slot] = buffer;
			vb[slot].arrayStride = v[4];
			vb[slot].stepMode = WGPUVertexStepMode_Vertex;
			vb[slot].attributes = &va[i];
			slots++;
		}

		vb[slot].attributeCount++;
	}

	WGPUColorTargetState ct[8];
	WGPUBlendState bl[8];
	v = hl_aptr(colors, int);

	for (int i = 0; i < cn; i++, v += 8) {
		const WGPUColorTargetState target = WGPU_COLOR_TARGET_STATE_INIT;
		ct[i] = target;
		ct[i].format = v[0];
		ct[i].writeMask = v[1];
		const WGPUBlendState blend = WGPU_BLEND_STATE_INIT;
		bl[i] = blend;
		bl[i].color = (WGPUBlendComponent){ v[2], v[3], v[4] };
		bl[i].alpha = (WGPUBlendComponent){ v[5], v[6], v[7] };
		ct[i].blend = v[2] ? &bl[i] : NULL;
	}

	int* p = hl_aptr(settings, int);
	WGPUFragmentState frag = WGPU_FRAGMENT_STATE_INIT;
	frag.module = get(fs, WEBGPU_SHADER);
	frag.entryPoint = (WGPUStringView){ "main", 4 };
	frag.targets = ct;
	frag.targetCount = cn;
	WGPUDepthStencilState depth = WGPU_DEPTH_STENCIL_STATE_INIT;
	depth.format = p[3];
	depth.depthWriteEnabled = p[4] ? WGPUOptionalBool_True : WGPUOptionalBool_False;
	depth.depthCompare = p[5];
	depth.depthBias = p[6];
	depth.depthBiasSlopeScale = slope;
	depth.stencilReadMask = p[7];
	depth.stencilWriteMask = p[8];
	depth.stencilFront.compare = p[9];
	depth.stencilFront.failOp = p[10];
	depth.stencilFront.depthFailOp = p[11];
	depth.stencilFront.passOp = p[12];
	depth.stencilBack.compare = p[13];
	depth.stencilBack.failOp = p[14];
	depth.stencilBack.depthFailOp = p[15];
	depth.stencilBack.passOp = p[16];
	WGPURenderPipelineDescriptor d = WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT;
	d.layout = get(layout, WEBGPU_PIPELINE_LAYOUT);
	d.vertex.module = get(vs, WEBGPU_SHADER);
	d.vertex.entryPoint = (WGPUStringView){ "main", 4 };
	d.vertex.buffers = vb;
	d.vertex.bufferCount = slots;
	d.fragment = &frag;
	d.primitive.topology = p[0];
	d.primitive.frontFace = p[1];
	d.primitive.cullMode = p[2];
	d.depthStencil = p[3] ? &depth : NULL;
	webgpu_device* dev = device(h);
	wgpuDevicePushErrorScope(dev->device, WGPUErrorFilter_Validation);

	return checked(dev, WEBGPU_PIPELINE, wgpuDeviceCreateRenderPipeline(dev->device, &d));
}
DEFINE_PRIM(THANDLE, render_pipeline, THANDLE THANDLE THANDLE THANDLE _ARR _ARR _ARR _F32);
HL_PRIM webgpu_handle* HL_NAME(encoder)(webgpu_handle* h) {
	return wrap(WEBGPU_ENCODER, wgpuDeviceCreateCommandEncoder(device(h)->device, NULL));
}
DEFINE_PRIM(THANDLE, encoder, THANDLE);
HL_PRIM webgpu_handle* HL_NAME(render_pass)(webgpu_handle* h, varray* views, varray* ops, varray* vals, webgpu_handle* depth, varray* ds, float clearDepth) {
	int n = views->size;

	if (n > 8 || ops->size != n * 2 || vals->size != n * 4 || ds->size != 7)
		hl_error("Invalid WebGPU render pass");
	WGPURenderPassColorAttachment colors[8];
	webgpu_handle** a = hl_aptr(views, webgpu_handle*);
	int* v = hl_aptr(ops, int);
	float* f = hl_aptr(vals, float);

	for (int i = 0; i < n; i++, v += 2, f += 4) {
		const WGPURenderPassColorAttachment attachment = WGPU_RENDER_PASS_COLOR_ATTACHMENT_INIT;
		colors[i] = attachment;
		colors[i].view = get(a[i], WEBGPU_VIEW);
		colors[i].loadOp = v[0];
		colors[i].storeOp = v[1];
		colors[i].clearValue = (WGPUColor){ f[0], f[1], f[2], f[3] };
	}

	WGPURenderPassDepthStencilAttachment d = WGPU_RENDER_PASS_DEPTH_STENCIL_ATTACHMENT_INIT;
	v = hl_aptr(ds, int);

	if (depth) {
		d.view = get(depth, WEBGPU_VIEW);
		d.depthLoadOp = v[0];
		d.depthStoreOp = v[1];
		d.depthClearValue = clearDepth;
		d.depthReadOnly = v[2];
		d.stencilLoadOp = v[3];
		d.stencilStoreOp = v[4];
		d.stencilReadOnly = v[5];
		d.stencilClearValue = v[6];
	}

	WGPURenderPassDescriptor desc = WGPU_RENDER_PASS_DESCRIPTOR_INIT;
	desc.colorAttachments = colors;
	desc.colorAttachmentCount = n;
	desc.depthStencilAttachment = depth ? &d : NULL;

	return wrap(WEBGPU_PASS, wgpuCommandEncoderBeginRenderPass(get(h, WEBGPU_ENCODER), &desc));
}
DEFINE_PRIM(THANDLE, render_pass, THANDLE _ARR _ARR _ARR THANDLE _ARR _F32);
HL_PRIM void HL_NAME(set_pipeline)(webgpu_handle* h, webgpu_handle* p) {
	wgpuRenderPassEncoderSetPipeline(get(h, WEBGPU_PASS), get(p, WEBGPU_PIPELINE));
}
DEFINE_PRIM(_VOID, set_pipeline, THANDLE THANDLE);
HL_PRIM void HL_NAME(set_group)(webgpu_handle* h, int slot, webgpu_handle* g, varray* offsets) {
	wgpuRenderPassEncoderSetBindGroup(get(h, WEBGPU_PASS), slot, get(g, WEBGPU_GROUP), offsets->size, (uint32_t*)hl_aptr(offsets, int));
}
DEFINE_PRIM(_VOID, set_group, THANDLE _I32 THANDLE _ARR);
HL_PRIM void HL_NAME(set_immediates)(webgpu_handle* h, vbyte* data, int size) {
    wgpuRenderPassEncoderSetImmediates(get(h, WEBGPU_PASS), 0, data, size);
}
DEFINE_PRIM(_VOID, set_immediates, THANDLE _BYTES _I32);
HL_PRIM void HL_NAME(vertex)(webgpu_handle* h, int slot, webgpu_handle* b) {
	wgpuRenderPassEncoderSetVertexBuffer(get(h, WEBGPU_PASS), slot, get(b, WEBGPU_BUFFER), 0, WGPU_WHOLE_SIZE);
}
DEFINE_PRIM(_VOID, vertex, THANDLE _I32 THANDLE);
HL_PRIM void HL_NAME(vertex_range)(webgpu_handle* h,int slot,webgpu_handle* b,int offset,int size) {
    wgpuRenderPassEncoderSetVertexBuffer(get(h,WEBGPU_PASS),slot,get(b,WEBGPU_BUFFER),offset,size);
}
DEFINE_PRIM(_VOID,vertex_range,THANDLE _I32 THANDLE _I32 _I32);
HL_PRIM void HL_NAME(index)(webgpu_handle* h, webgpu_handle* b, int fmt) {
	wgpuRenderPassEncoderSetIndexBuffer(get(h, WEBGPU_PASS), get(b, WEBGPU_BUFFER), fmt, 0, WGPU_WHOLE_SIZE);
}
DEFINE_PRIM(_VOID, index, THANDLE THANDLE _I32);
HL_PRIM void HL_NAME(scissor)(webgpu_handle* h, int x, int y, int w, int he) {
	wgpuRenderPassEncoderSetScissorRect(get(h, WEBGPU_PASS), x, y, w, he);
}
DEFINE_PRIM(_VOID, scissor, THANDLE _I32 _I32 _I32 _I32);
HL_PRIM void HL_NAME(draw)(webgpu_handle* h, int count, int instances, int start, int base, int first) {
	wgpuRenderPassEncoderDrawIndexed(get(h, WEBGPU_PASS), count, instances, start, base, first);
}
DEFINE_PRIM(_VOID, draw, THANDLE _I32 _I32 _I32 _I32 _I32);
HL_PRIM void HL_NAME(end_pass)(webgpu_handle* h) {
	wgpuRenderPassEncoderEnd(get(h, WEBGPU_PASS));
	release_handle(h);
}
DEFINE_PRIM(_VOID, end_pass, THANDLE);
HL_PRIM void HL_NAME(copy_buffer)(webgpu_handle* h, webgpu_handle* a, int aoff, webgpu_handle* b, int boff, int size) {
	wgpuCommandEncoderCopyBufferToBuffer(get(h, WEBGPU_ENCODER), get(a, WEBGPU_BUFFER), aoff, get(b, WEBGPU_BUFFER), boff, size);
}
DEFINE_PRIM(_VOID, copy_buffer, THANDLE THANDLE _I32 THANDLE _I32 _I32);
HL_PRIM webgpu_handle* HL_NAME(finish)(webgpu_handle* devh, webgpu_handle* h) {
	webgpu_device* d = device(devh);
	wgpuDevicePushErrorScope(d->device, WGPUErrorFilter_Validation);
	WGPUCommandBuffer b = wgpuCommandEncoderFinish(get(h, WEBGPU_ENCODER), NULL);
	release_handle(h);

	return checked(d, WEBGPU_COMMAND, b);
}
DEFINE_PRIM(THANDLE, finish, THANDLE THANDLE);
HL_PRIM void HL_NAME(submit)(webgpu_handle* h, varray* a) {
	int n = a->size;

	if (n > 16)
		hl_error("Too many WebGPU command buffers");
	WGPUCommandBuffer b[16];
	webgpu_handle** v = hl_aptr(a, webgpu_handle*);

	for (int i = 0; i < n; i++)
		b[i] = get(v[i], WEBGPU_COMMAND);
	wgpuQueueSubmit(device(h)->queue, n, b);

	for (int i = 0; i < n; i++)
		release_handle(v[i]);
}
DEFINE_PRIM(_VOID, submit, THANDLE _ARR);

HL_PRIM void HL_NAME(copy_texture)(webgpu_handle* h, webgpu_handle* a, webgpu_handle* b, int width, int height, int layers, int mip) {
    WGPUTexelCopyTextureInfo src = WGPU_TEXEL_COPY_TEXTURE_INFO_INIT;
    WGPUTexelCopyTextureInfo dst = WGPU_TEXEL_COPY_TEXTURE_INFO_INIT;
    src.texture = get(a, WEBGPU_TEXTURE);
    dst.texture = get(b, WEBGPU_TEXTURE);
    src.mipLevel = dst.mipLevel = mip;
    WGPUExtent3D size = { width, height, layers };
    wgpuCommandEncoderCopyTextureToTexture(get(h, WEBGPU_ENCODER), &src, &dst, &size);
}
DEFINE_PRIM(_VOID, copy_texture, THANDLE THANDLE THANDLE _I32 _I32 _I32 _I32);

HL_PRIM void HL_NAME(copy_texture_buffer)(webgpu_handle* h, webgpu_handle* t, webgpu_handle* b, int width, int height, int row, int mip, int layer, int x, int y) {
	WGPUTexelCopyTextureInfo src = WGPU_TEXEL_COPY_TEXTURE_INFO_INIT;
	src.texture = get(t, WEBGPU_TEXTURE);
	src.mipLevel = mip;
	src.origin = (WGPUOrigin3D){ x, y, layer };
	WGPUTexelCopyBufferInfo dst = WGPU_TEXEL_COPY_BUFFER_INFO_INIT;
	dst.buffer = get(b, WEBGPU_BUFFER);
	dst.layout.bytesPerRow = row;
	dst.layout.rowsPerImage = height;
	WGPUExtent3D size = { width, height, 1 };
	wgpuCommandEncoderCopyTextureToBuffer(get(h, WEBGPU_ENCODER), &src, &dst, &size);
}
DEFINE_PRIM(_VOID, copy_texture_buffer, THANDLE THANDLE THANDLE _I32 _I32 _I32 _I32 _I32 _I32 _I32);
static void map_callback(WGPUMapAsyncStatus status, WGPUStringView msg, void* data, void* unused) {
	*(WGPUMapAsyncStatus*)data = status;
}
HL_PRIM bool HL_NAME(read_buffer)(webgpu_handle* h, webgpu_handle* buf, vbyte* bytes, int size) {
	WGPUBuffer b = get(buf, WEBGPU_BUFFER);
	WGPUMapAsyncStatus status = 0;
	WGPUBufferMapCallbackInfo cb = WGPU_BUFFER_MAP_CALLBACK_INFO_INIT;
	cb.mode = WGPUCallbackMode_AllowProcessEvents;
	cb.callback = map_callback;
	cb.userdata1 = &status;
	wgpuBufferMapAsync(b, WGPUMapMode_Read, 0, size, cb);

	while (!status) {
		wgpuDevicePoll(device(h)->device, true, NULL);
		wgpuInstanceProcessEvents(device(h)->instance);
	}

	if (status != WGPUMapAsyncStatus_Success)
		return false;
	const void* p = wgpuBufferGetConstMappedRange(b, 0, size);

	if (p)
		memcpy(bytes, p, size);
	wgpuBufferUnmap(b);

	return p != NULL;
}
DEFINE_PRIM(_BOOL, read_buffer, THANDLE THANDLE _BYTES _I32);

HL_PRIM void HL_NAME(stencil_reference)(webgpu_handle* h, int reference) {
	wgpuRenderPassEncoderSetStencilReference(get(h, WEBGPU_PASS), reference);
}
DEFINE_PRIM(_VOID, stencil_reference, THANDLE _I32);
HL_PRIM webgpu_handle* HL_NAME(compute_pipeline)(webgpu_handle* h, webgpu_handle* layout, webgpu_handle* shader) {
	WGPUComputePipelineDescriptor d = WGPU_COMPUTE_PIPELINE_DESCRIPTOR_INIT;
	d.layout = get(layout, WEBGPU_PIPELINE_LAYOUT);
	d.compute.module = get(shader, WEBGPU_SHADER);
	d.compute.entryPoint = (WGPUStringView){ "main", 4 };
	webgpu_device* dev = device(h);
	wgpuDevicePushErrorScope(dev->device, WGPUErrorFilter_Validation);

	return checked(dev, WEBGPU_COMPUTE, wgpuDeviceCreateComputePipeline(dev->device, &d));
}
DEFINE_PRIM(THANDLE, compute_pipeline, THANDLE THANDLE THANDLE);
HL_PRIM webgpu_handle* HL_NAME(compute_pass)(webgpu_handle* h) {
	return wrap(WEBGPU_COMPUTE_PASS, wgpuCommandEncoderBeginComputePass(get(h, WEBGPU_ENCODER), NULL));
}
DEFINE_PRIM(THANDLE, compute_pass, THANDLE);
HL_PRIM void HL_NAME(compute_set_pipeline)(webgpu_handle* h, webgpu_handle* p) {
	wgpuComputePassEncoderSetPipeline(get(h, WEBGPU_COMPUTE_PASS), get(p, WEBGPU_COMPUTE));
}
DEFINE_PRIM(_VOID, compute_set_pipeline, THANDLE THANDLE);
HL_PRIM void HL_NAME(compute_set_group)(webgpu_handle* h, int slot, webgpu_handle* g, varray* offsets) {
	wgpuComputePassEncoderSetBindGroup(get(h, WEBGPU_COMPUTE_PASS), slot, get(g, WEBGPU_GROUP), offsets->size, (uint32_t*)hl_aptr(offsets, int));
}
DEFINE_PRIM(_VOID, compute_set_group, THANDLE _I32 THANDLE _ARR);
HL_PRIM void HL_NAME(dispatch)(webgpu_handle* h, int x, int y, int z) {
	wgpuComputePassEncoderDispatchWorkgroups(get(h, WEBGPU_COMPUTE_PASS), x, y, z);
}
DEFINE_PRIM(_VOID, dispatch, THANDLE _I32 _I32 _I32);
HL_PRIM void HL_NAME(end_compute)(webgpu_handle* h) {
	wgpuComputePassEncoderEnd(get(h, WEBGPU_COMPUTE_PASS));
	release_handle(h);
}
DEFINE_PRIM(_VOID, end_compute, THANDLE);
