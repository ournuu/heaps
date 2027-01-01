// Adapted from Nipa under MIT; see native/webgpu/licenses/Nipa-MIT.
package h3d.impl;

#if (!macro && (js || (hl && hlsdl) || (go && heaps_go_webgpu)))
#if js
import hxd.platform.webgpu.BrowserDevice;
#else
import hxd.platform.webgpu.NativeGpuApi.Device as BrowserDevice;
#end
import hxd.platform.webgpu.WebGpuApi;
import h3d.impl.Driver;
import h3d.impl.Driver.Feature;
import h3d.impl.Driver.GPUBuffer;
import h3d.impl.Driver.Texture;
import h3d.mat.Pass;
import hxd.BufferFormat;
import hxsl.Ast;
using hxsl.Ast;

typedef WebGPUTextureData = {
	var tex:GPUTexture;
	var view:GPUTextureView;
	var format:GPUTextureFormat;
	var views:Map<String,GPUTextureView>;
	var id:Int;
	var binding:StageResource;
	var samplerKey:Int;
	var samplerBinding:SamplerEntry;
};

typedef WebGPUBufferData = {
	var buf:GPU_Buffer;
	var shadow:haxe.io.Bytes;
	var encoderUse:Int;
	var id:Int;
	var transient:TransientSlice;
};

#if (hl && heaps_webgpu_timestamps)
class WebGPUTimestampQuery {
	public final kind:QueryKind;
	public var generation = 0;
	public var started = false;
	public var ended = false;
	public var deleted = false;
	public var failed = false;
	public var start:Null<Float>;
	public var end:Null<Float>;
	public function new(kind) this.kind = kind;
	public function reset() {
		generation++;
		started = true;
		ended = false;
		failed = false;
		start = end = null;
	}
}
private typedef TimestampMarker = {q:WebGPUTimestampQuery,generation:Int,start:Bool};
private typedef TimestampPage = {handle:hxd.platform.webgpu.NativeGpuApi.TimestampPage, markers:Array<TimestampMarker>};
#end

private typedef TextureBinding = {binding:Int, type:Type};
private typedef UniformBinding = {binding:Int, size:Int};
private typedef StageResource = {resource:GPUBindingResource, key:Int, texture:Null<h3d.mat.Texture>};
private typedef StageGroup = {keys:Array<Int>,group:GPUBindGroup,stage:Stage,hash:Int};
private typedef SamplerEntry = {sampler:GPUSampler, id:Int,binding:StageResource};
private class Stage {
	public var module:GPUShaderModule;
	public var source:String;
	public var layout:GPUBindGroupLayout;
	public var globals:Array<UniformBinding> = [];
	public var params:Array<UniformBinding> = [];
	public var textures:Array<TextureBinding> = [];
	public var buffers:Array<Int> = [];
	public var resourcesDirty = true;
	public var lastUseFrame = -1;
	public var resources:Array<StageResource> = [];
	public var offsets:Array<Int> = [];
	public var groups:Map<Int,Array<StageGroup>> = [];
	public var groupCount = 0;
	public var lastGroup:GPUBindGroup;
	public var lastKeys:Array<Int> = [];
	public var dynamicBindings:Array<Int> = [];
	#if (hl && heaps_webgpu_immediates)
	public var immediateParams:{offset:Int,size:Int};
	#end
	public var dynamicOffsets:Array<Int> = [];

	public function new() {}
}
private class Program {
	public var vertex:Stage;
	public var fragment:Stage;
	public var compute:GPUComputePipeline;
	public var shader:hxsl.RuntimeShader;
	public var variant:String;
	public var format:BufferFormat;
	public var layout:GPUPipelineLayout;
	public var pipelines:Map<String,GPURenderPipeline> = [];
	#if (hl && heaps_webgpu_immediates)
	public var immediateData:haxe.io.Bytes;
	#end

	public function new() {}
}

private typedef UploadPage = {buffer:GPU_Buffer,staging:haxe.io.Bytes,used:Int,uploaded:Int,id:Int,geometry:Bool};
private typedef TransientSlice = {page:UploadPage,offset:Int,size:Int,frame:Int,uploaded:Bool};
private typedef VertexStream = {bufferIndex:Int, buffer:GPU_Buffer, data:WebGPUBufferData, stride:Int, attributes:Array<GPUVertexAttribute>};
private typedef PipelineState = {
	var program:Program;
	var bits:Int;
	var colorMask:Int;
	var stencilMasks:Int;
	var stencilOps:Int;
	var depthBias:Float;
	var slopeBias:Float;
	var depthReadOnly:Bool;
	var colorFormats:Array<GPUTextureFormat>;
	var depthFormat:GPUTextureFormat;
	var streamLayout:String;
};

/** WebGPU graphics backend. GPU handles originate from the platform WebGPU binding. */
@:access(h3d.impl.InstanceBuffer)
@:access(h3d.Buffer)
@:access(h3d.mat.Texture)
class WebGPUDriver extends Driver {
	var surface:BrowserDevice;
	var device:GPUDevice;
	var encoder:GPUCommandEncoder;
	var encoderEpoch = 0;

	inline function newEncoder() {
		encoderEpoch++;
		return device.createCommandEncoder();
	}
	var renderPass:GPURenderPassEncoder;
	var passDesc:GPURenderPassDescriptor;
	var current:Program;
	var programs:Map<Int,Program> = [];
	var variants:Map<String,Program> = [];
	var pass:Pass;
	var colorFormats:Array<GPUTextureFormat> = [];
	var depthFormat:GPUTextureFormat;
	var depthReadOnly:Bool;
	var targetWidth:Int;
	var targetHeight:Int;
	var defaultDepth:h3d.mat.Texture;
	var screen:GPUTexture;
    #if !js
    var screenView:GPUTextureView;
    #end
	var screenWidth:Int;
	var screenHeight:Int;
	var disposed = true;
	var lost = false;
	var clearPending = false;
	var frameOpen = false;
	var frameSubmitted = false;
	#if (hl && heaps_webgpu_timestamps)
	static inline var TIMESTAMP_PAGE_SIZE = 64;
	var timestampRecording:Array<TimestampPage> = [];
	var timestampPending:Array<TimestampPage> = [];
	var timestampFree:Array<hxd.platform.webgpu.NativeGpuApi.TimestampPage> = [];
	var timestampScratch:haxe.io.Bytes;
	#end
	#if (hl && heaps_webgpu_submission_tracking)
	var inFlight:Array<{retired:Array<{function destroy():Void;}>,pages:Array<UploadPage>,ticket:hxd.platform.webgpu.NativeGpuApi.Submission,frameEnd:Bool}> = [];
	var inFlightFrames = 0;
	#elseif !js
	var inFlight:Array<{retired:Array<{function destroy():Void;}>, pages:Array<UploadPage>}> = [];
	#end
	var streams:Array<VertexStream> = [];
	var streamMapping:Array<BufferMapping>;
	var streamFormat:BufferFormat;
	var streamLayout = "";
	var pipelineState:PipelineState;
	var lastPipeline:GPURenderPipeline;

	// command state belongs to a single render pass
	var boundPipeline:GPURenderPipeline;
	var boundGroups:Array<GPUBindGroup> = [];
	var boundOffsets:Array<Array<Int>> = [[], []];
	var boundVertices:Array<WebGPUBufferData> = [];
	var boundIndex:GPU_Buffer;
	var boundIndexFormat:GPUIndexFormat;
	var boundZone:Array<Int>;
	var boundStencil = -1;
	var pendingFree:Array<{function destroy():Void;}> = [];
	var pages:Array<UploadPage> = [];
	var geometryPages:Array<UploadPage> = [];
	var freeGeometryPages:Array<UploadPage> = [];
	var freeGeometryBytes=0;
	var frameEpoch=0;
	var uniformWrites = 0;
	var freePages:Array<UploadPage> = [];
	var freePageBytes = 0;
	static inline var MAX_FREE_UPLOAD_BYTES = 8 * 1024 * 1024;
	var samplers:Map<Int,SamplerEntry> = [];
	var resourceGroups:Map<Int,Array<StageGroup>> = [];
	var nextId = 1;
	var zone:Array<Int>;
	var depthBias = 0.0;
	var slopeBias = 0.0;

	var headless:Bool;
    #if !js
    public var vsync(default,null) = true;
    var requestedVsync = true;
    var vsyncDirty = false;

    public function setVsync(value:Bool):Bool {
        requestedVsync = value;
        vsyncDirty = true;
        if (surface != null && screen == null && encoder == null && screenWidth > 0) configureSurface();
        return vsync;
    }

    function configureSurface() {
        vsync = surface.configure(screenWidth,screenHeight,requestedVsync);
        vsyncDirty = false;
    }
    #end

    #if go
    static function shaderBytes(data:hxd.impl.TypedArray.Float32Array,size:Int):haxe.io.Bytes {
        var bytes=haxe.io.Bytes.alloc(size);
        for(i in 0...(size>>2)) bytes.setFloat(i<<2,data[i]);
        return bytes;
    }
    #end

	static function onFeatureRequested(f:Feature):Bool return false;

	public function new(headless = false) { this.headless = headless; }

	override function init(onCreate:Bool->Void, forceSoftware = false) {
		#if js
		var canvas = @:privateAccess hxd.Window.getInstance().canvas;
		BrowserDevice.request(canvas, forceSoftware).then(s -> {
			surface = s;
			device = s.device;
			disposed = false;
			device.lost.then(info -> {
				lost = true;
				js.Browser.console.error("WebGPU device lost: " + info.message);
			});
			untyped device.addEventListener("uncapturederror", e -> js.Browser.console.error("WebGPU: " + e.error.message));
			onCreate(false);
		}, err -> js.Browser.console.error("WebGPU initialization failed: " + err));
		#else
		surface = BrowserDevice.open(headless ? null :  #if go cast(hxd.Window.getInstance(), hxd.platform.webgpu.GoWindow) #else @:privateAccess hxd.Window.getInstance().window #end,forceSoftware);
		device = surface;
		disposed = false;
		haxe.Timer.delay(onCreate.bind(false),1);
		#end
	}

	override function isDisposed() return disposed || lost;

	override function getDriverName(details:Bool) {
        #if !js
        return details && surface != null ? "WebGPU (" + surface.backend + ")" : "WebGPU";
        #else
        return "WebGPU";
        #end
    }

	public function getRendererName(includeHardwareVersion = true) {
		if(surface == null) return "WebGPU";
		 #if js
		var info:Dynamic = untyped surface.adapter.info;

		return info == null ? "WebGPU" : info.description;
		#else
		return surface.software ? "WebGPU (software)" : "WebGPU";
		#end
	}

	override function hasFeature(f:Feature):Bool {
		return switch(f) {
			case StandardDerivatives | FloatTextures | AllocDepthBuffer | MultipleRenderTargets | SRGBTextures | ShaderModel3 | DepthTextureArray | InstancedRendering: true;
			#if (hl && heaps_webgpu_timestamps)
			case TimestampQueries: device != null && device.timestampCaps != 0;
			#end
			case HardwareAccelerated: surface != null && #if js !surface.adapter.isFallbackAdapter #else !surface.software #end;
			default: false;
		};
	}

	#if (hl && heaps_webgpu_timestamps)
	override function allocQuery(kind:QueryKind):Query {
		if(!hasFeature(TimestampQueries) || kind == Samples) return null;
		return new WebGPUTimestampQuery(kind);
	}

	override function deleteQuery(q:Query) {
		if(q == null) return;
		q.deleted = true;
		q.generation++;
	}

	function stamp(q:Query,start:Bool) {
		if(q == null || q.deleted) throw "Invalid WebGPU timestamp query";
		if(encoder == null) encoder = newEncoder();
		// If a clear was deferred, it logically precedes the timestamp.
		if(clearPending && renderPass == null) finishPass();
		var inPass = renderPass != null && (device.timestampCaps & 2) != 0;
		if(!inPass) finishPass();
		var p = timestampRecording.length == 0 ? null : timestampRecording[timestampRecording.length-1];
		if(p == null || p.markers.length == TIMESTAMP_PAGE_SIZE) {
			var h = timestampFree.pop();
			if(h == null) h = device.timestampPage(TIMESTAMP_PAGE_SIZE);
			p = {handle:h,markers:[]};
			timestampRecording.push(p);
		}
		var slot = p.markers.length;
		p.markers.push({q:q,generation:q.generation,start:start});
		p.handle.write(inPass ? cast renderPass : cast encoder,slot,inPass);
		if(!frameOpen) submit();
	}

	override function beginQuery(q:Query) {
		if(q == null || q.deleted || q.kind != TimeElapsed) throw "WebGPU: beginQuery requires TimeElapsed";
		q.reset();
		stamp(q,true);
	}

	override function endQuery(q:Query) {
		if(q == null || q.deleted) throw "Invalid WebGPU timestamp query";
		if(q.kind == TimeStamp) q.reset();
		else if(!q.started || q.ended) throw "WebGPU: beginQuery required";
		q.ended = true;
		stamp(q,false);
	}

	function collectTimestamps() {
		if(timestampScratch == null) timestampScratch = haxe.io.Bytes.alloc(TIMESTAMP_PAGE_SIZE*8);
		var i = 0;
		while(i < timestampPending.length) {
			var p = timestampPending[i];
			var status = p.handle.status();
			// Retire pages in submission order, even if callbacks arrive out of order.
			if(status == 0) break;
			var ok = status > 0 && p.handle.read(timestampScratch,p.markers.length);
			for(slot=>m in p.markers) {
				if(m.q.deleted || m.q.generation != m.generation) continue;
				if(!ok) {m.q.failed = true;continue;}
				var ns = timestampScratch.getDouble(slot*8);
				if(!Math.isFinite(ns) || ns < 0) {m.q.failed = true;continue;}
				if(m.start) m.q.start = ns; else m.q.end = ns;
			}
			timestampPending.splice(i,1);
			if(ok && !disposed && timestampFree.length < 4) timestampFree.push(p.handle);
			else p.handle.destroy();
		}
	}

	inline function timestampReady(q:Query) {
		return q != null && !q.deleted && q.ended && (q.failed || (q.end != null && (q.kind != TimeElapsed || q.start != null)));
	}

	override function queryResultAvailable(q:Query) {
		if(timestampReady(q)) return true;
		if(timestampPending.length != 0) {
			device.timestampEvents(false);
			collectTimestamps();
		}
		return timestampReady(q);
	}

	override function queryResult(q:Query):Float {
		if(!timestampReady(q)) {
			if(q == null || q.deleted || !q.ended) throw "WebGPU: timestamp query has not ended";
			if(timestampRecording.length > 0) submit();
			device.timestampEvents(true);
			collectTimestamps();
		}
		if(!timestampReady(q) || q.failed) throw "WebGPU: timestamp result unavailable";
		if(q.kind == TimeElapsed && q.end < q.start) throw "WebGPU: timestamp counter moved backwards";
		return q.kind == TimeElapsed ? q.end-q.start : q.end;
	}
	#end

	override function resize(width:Int,height:Int) {
		if(disposed) return;
		screenWidth = width;
		screenHeight = height;
		#if js surface.resize(width,height); #else configureSurface(); #end
		if(defaultDepth != null) {
			disposeTexture(defaultDepth);
			defaultDepth.width = width;
			defaultDepth.height = height;
			defaultDepth.t = allocDepthBuffer(defaultDepth);
		}
	}

	override function getDefaultDepthBuffer():h3d.mat.Texture {
		if(defaultDepth == null) {
			defaultDepth = new h3d.mat.Texture(0,0,Depth24Stencil8);
			defaultDepth.name = "defaultDepthBuffer";
			defaultDepth.width = screenWidth;
			defaultDepth.height = screenHeight;
			if(screenWidth > 0) defaultDepth.t = allocDepthBuffer(defaultDepth);
		}

		return defaultDepth;
	}

	override function begin(frame:Int) {
		// Flush commands issued outside the frame (e.g. environment precomputation).
		submit();
		frameSubmitted = false;
		frameEpoch++;
		frameOpen = true;
		#if js
		screen = surface.acquire();
		#else
		if(screen == null) screen = surface.acquire();
		#end
		if(screen == null) throw "WebGPU surface acquisition failed";
		encoder = newEncoder();
		current = null;
		setRenderTarget(null);
	}

	public function beginOffscreen(frame:Int) {
		submit();
		frameSubmitted = false;
		frameEpoch++;
		frameOpen = true;
		encoder = newEncoder();
		current = null;
		screen = null;
		passDesc = null;
	}

	function resetPassState() {
		boundPipeline = null;
		boundGroups.resize(0);
		boundVertices.resize(0);
		boundIndex = null;
		boundZone = null;
		boundStencil = -1;
	}

	function finishPass() {
		if(clearPending && renderPass == null) startPass();
		if(renderPass != null) {
			renderPass.end();
			renderPass = null;
			resetPassState();
		}
	}

	function startPass() {
		if(renderPass != null) return;
		if(passDesc == null) throw "WebGPU: no render target";
		if (encoder == null) encoder = newEncoder();
		renderPass = encoder.beginRenderPass(passDesc);
		for(c in passDesc.colorAttachments) { c.loadOp = Load; c.clearValue = #if js js.Lib.undefined #else null #end; }
		var d = passDesc.depthStencilAttachment;
		if(d != null) {
			if(!depthReadOnly) {
				d.depthLoadOp = Load;
				d.depthClearValue = #if js js.Lib.undefined #else null #end;
				if(depthFormat == Depth24plus_stencil8 || depthFormat == Depth32float_stencil8) {
					d.stencilLoadOp = Load;
					d.stencilClearValue = #if js js.Lib.undefined #else null #end;
				}
			}
		}

		clearPending = false;
	}

	function submitEncoder() {
		flushUploadPages();
		#if (hl && heaps_webgpu_timestamps)
		for(p in timestampRecording) p.handle.resolve(encoder,p.markers.length);
		#end
		device.queue.submit([encoder.finish()]);
		#if (hl && heaps_webgpu_timestamps)
		for(p in timestampRecording) {
			p.handle.map();
			timestampPending.push(p);
		}
		timestampRecording.resize(0);
		#end
		if(frameOpen) frameSubmitted = true;
	}

	function submit(frameEnd = false) {
		var hasCommands = encoder != null || clearPending;
		if(hasCommands) {
			finishPass();
			submitEncoder();
			encoder = null;
		}
		// A partial submission (texture upload/readback) may leave uniforms
		// bound for later draws in the same logical frame. Retain the entire
		// frame's pages until the last command referencing them is submitted.
		if(frameOpen && !frameEnd) return;
		var trackFrame = frameEnd && frameSubmitted;
		if(frameEnd) {
			frameOpen = false;
			frameSubmitted = false;
		}
		if(!hasCommands && !trackFrame && pendingFree.length == 0 && pages.length == 0 && geometryPages.length == 0) return;

		var retired = pendingFree;
		var used = pages;
		for(p in geometryPages) used.push(p);
		geometryPages = [];
		pendingFree = [];
		pages = [];
		uniformWrites = 0;

		// wait for pending GPU reads before reusing upload storage
		#if js
		device.queue.onSubmittedWorkDone().then(_ -> {
			for(r in retired) r.destroy();
			for(p in used) recycleUploadPage(p);
		}, _ -> {
			for(r in retired) r.destroy();
			for(p in used) destroyUploadPage(p);
		});
		#elseif (hl && heaps_webgpu_submission_tracking)
		inFlight.push({retired:retired,pages:used,ticket:device.trackSubmission(),frameEnd:trackFrame});
		if(trackFrame) inFlightFrames++;
		#else
		inFlight.push({retired:retired,pages:used});
		#end
	}

	override function end() submit(true);

	override function present() {
		submit();
		#if !js
		if(screen != null) {
			surface.present();
            if(screenView != null) { screenView.destroy(); screenView = null; }
			if(!headless) screen.destroy();
			screen = null;
		}
		#end
	}
	#if !js
	function pollCompleted(wait = false) {
		#if (hl && heaps_webgpu_submission_tracking)
		if(device == null) return;
		device.pollSubmissions(wait);
		while(inFlight.length > 0) {
			var batch = inFlight[0];
			var status = batch.ticket.status();
			if(status == 0) break;
			inFlight.shift();
			batch.ticket.destroy();
			if(batch.frameEnd) inFlightFrames--;
			for(r in batch.retired) r.destroy();
			if(status > 0) for(p in batch.pages) recycleUploadPage(p);
			else {
				for(p in batch.pages) destroyUploadPage(p);
				lost = true;
			}
		}
		#else
		if(device != null && device.poll(wait)) {
			for(batch in inFlight) {
				for(r in batch.retired) r.destroy();
				for(p in batch.pages) recycleUploadPage(p);
			}

			inFlight = [];
		}
		#end
		#if (hl && heaps_webgpu_timestamps)
		if(timestampPending.length != 0) {
			#if !heaps_webgpu_submission_tracking
			device.timestampEvents(false);
			#end
			collectTimestamps();
		}
		#end
	}

	override function isFrameReady() {
		if (disposed || lost) return false;
		pollCompleted();
		#if (hl && heaps_webgpu_submission_tracking)
		if(lost || inFlightFrames >= 3 || inFlight.length >= 32) return false;
		#else
		if (inFlight.length >= 3) return false;
		#end
		if (screen == null && vsyncDirty) configureSurface();
		if (screen == null) screen = surface.acquire();
		return screen != null;
	}
	#end

	function retire(v:{function destroy():Void;}) {
		if(!frameOpen && encoder == null && !clearPending) v.destroy(); else pendingFree.push(v);
	}

	override function dispose() {
		if(disposed) return;
		submit(frameOpen);
		#if !js pollCompleted(true); #end
		#if (hl && heaps_webgpu_timestamps)
		for(p in timestampPending) {
			for(m in p.markers) if(m.q.generation == m.generation) m.q.failed = true;
			p.handle.destroy();
		}
		timestampPending.resize(0);
		for(p in timestampFree) p.destroy();
		timestampFree.resize(0);
		#end
		disposed = true;
        #if !js
        if(screenView != null) { screenView.destroy(); screenView=null; }
        if(screen != null && !headless) screen.destroy();
        screen=null;
        #end
        for(p in freePages) destroyUploadPage(p);
		freePages = [];
		freePageBytes = 0;
		for(p in programs) {clearStageGroups(p.vertex);if(p.fragment != null) clearStageGroups(p.fragment);}
		for(p in variants) {clearStageGroups(p.vertex);if(p.fragment != null) clearStageGroups(p.fragment);}
		resourceGroups.clear();
		for(p in freeGeometryPages) destroyUploadPage(p);
		freeGeometryPages = [];
		freeGeometryBytes=0;
		if(defaultDepth != null && defaultDepth.t != null) {disposeTexture(defaultDepth);defaultDepth.t=null;}
		if(mipIndices != null) mipIndices.destroy();
		programs.clear();variants.clear();samplers.clear();mipPipelines.clear();
		current = null;
		pipelineState = null;
		lastPipeline = null;
		streamMapping = null;
		streamFormat = null;
		lastSingleData = null;
		lastSingleFormat = null;
		lastSingleBufferFormat = null;
		streamLayout = "";
		streams.resize(0);
		resetPassState();
		#if js surface.dispose(); #else surface.destroy(); #end
	}

	function view(t:h3d.mat.Texture,layer:Int,mip:Int):GPUTextureView {
		if(t.t == null) t.alloc();
		t.lastFrame = hxd.Timer.frameCount;

		var d:WebGPUTextureData = t.t;
		var key = layer + ":" + mip;
		var v = d.views.get(key);
		if(v == null) {
			v = d.tex.createView({dimension:D2, baseArrayLayer:layer, arrayLayerCount:1, baseMipLevel:mip, mipLevelCount:1});
			d.views.set(key,v);
		}

		return v;
	}

	function targets(colors:Array<GPURenderPassColorAttachment>, formats:Array<GPUTextureFormat>, depth:h3d.mat.Texture, layer:Int, w:Int, h:Int, readOnly:Bool) {
		finishPass();
		colorFormats = formats;
		depthFormat = null;
		depthReadOnly = readOnly;
		targetWidth = w;
		targetHeight = h;
		zone = [0,0,w,h];
		passDesc = {colorAttachments:colors};
		if(depth != null) {
			depthFormat = texFormat(depth.format);

			var d:GPURenderPassDepthStencilAttachment = {view:view(depth, layer, 0), depthReadOnly:readOnly};
			if(!readOnly) {
				d.depthLoadOp = Load;
				d.depthStoreOp = Store;
			}

			if(depth.hasStencil()) {
				d.stencilReadOnly = readOnly;
				if(!readOnly) {
					d.stencilLoadOp = Load;
					d.stencilStoreOp = Store;
				}
			}

			passDesc.depthStencilAttachment = d;
		}
	}

	override function setRenderTarget(tex:Null<h3d.mat.Texture>,layer = 0,mipLevel = 0,depthBinding:h3d.Engine.DepthBinding = ReadWrite) {
		if(tex == null) {
			if(screen == null) { finishPass(); passDesc = null; return; }
			#if js
            var screenTargetView = screen.createView();
            #else
            if(screenView == null) screenView = screen.createView();
            var screenTargetView = screenView;
            #end
            targets([{view:screenTargetView,loadOp:Load,storeOp:Store}], [surface.format], getDefaultDepthBuffer(),0,screenWidth,screenHeight,false);
			return;
		}

		if(tex.isDepth()) throw "WebGPU: use setDepth for a depth-only render target";
		var depth = depthBinding == NotBound ? null : tex.depthBuffer;
		targets([{view:view(tex,layer,mipLevel),loadOp:Load,storeOp:Store}], [texFormat(tex.format)],depth,0,Std.int(Math.max(1,tex.width>>mipLevel)),Std.int(Math.max(1,tex.height>>mipLevel)),depthBinding == ReadOnly);
		if(!tex.flags.has(WasCleared)) {
			tex.flags.set(WasCleared);
			clear(new h3d.Vector4(0,0,0,0),depth == null ? null : 1,depth != null && depth.hasStencil() ? 0 : null);
		}
	}

	override function setRenderTargets(textures:Array<h3d.mat.Texture>,depthBinding:h3d.Engine.DepthBinding = ReadWrite) {
		for(tex in textures) if(tex.isDepth()) throw "WebGPU: color attachment cannot have a depth format";
		var t = textures[0];
		var depth = depthBinding == NotBound ? null : t.depthBuffer;
		targets([for(t in textures) {view:view(t,0,0), loadOp:Load, storeOp:Store}], [for(t in textures) texFormat(t.format)],depth,0,t.width,t.height,depthBinding == ReadOnly);
		for(i => tex in textures) if(!tex.flags.has(WasCleared)) {
			tex.flags.set(WasCleared);
			passDesc.colorAttachments[i].loadOp = Clear;
			passDesc.colorAttachments[i].clearValue = {r:0,g:0,b:0,a:0};
			clearPending = true;
		}
	}

	override function setDepth(tex:Null<h3d.mat.Texture>,layer = 0) {
		if(tex == null) throw "WebGPU: missing depth texture";
		targets([],[],tex,layer,tex.width,tex.height,false);
	}

	override function clear(?color:h3d.Vector4,?depth:Float,?stencil:Int) {
		if(passDesc == null) return;
		finishPass();
		if(color != null)
			for(c in passDesc.colorAttachments) { c.loadOp = Clear; c.clearValue = {r:color.r,g:color.g,b:color.b,a:color.a}; clearPending = true; }
		var d = passDesc.depthStencilAttachment;
		if(d != null && !depthReadOnly) {
			if(depth != null) {d.depthLoadOp = Clear; d.depthClearValue = depth; clearPending = true;}
			if(stencil != null && (depthFormat == Depth24plus_stencil8 || depthFormat == Depth32float_stencil8)) {
				d.stencilLoadOp = Clear; d.stencilClearValue = stencil; clearPending = true;
			}
		}
	}

	override function setRenderZone(x:Int,y:Int,width:Int,height:Int) {
		if(width < 0 || height < 0) zone = [0,0,targetWidth,targetHeight];
		else {
			var x0 = Std.int(Math.max(0,Math.min(x,targetWidth)));
			var y0 = Std.int(Math.max(0,Math.min(y,targetHeight)));
			var x1 = Std.int(Math.max(x0,Math.min(x+width,targetWidth)));
			var y1 = Std.int(Math.max(y0,Math.min(y+height,targetHeight)));
			zone = [x0,y0,x1-x0,y1-y0];
		}
	}

	static function texFormat(f:hxd.PixelFormat):GPUTextureFormat {
		return switch(f) {
			case RGBA: Rgba8unorm;
			case BGRA: Bgra8unorm;
			case SRGB_ALPHA: Rgba8unorm_srgb;
			case R8: R8unorm;
			case RG8: Rg8unorm;
			case R16F: R16float;
			case RG16F: Rg16float;
			case RGBA16F: Rgba16float;
			case R32F: R32float;
			case RG32F: Rg32float;
			case RGBA32F: Rgba32float;
			case RGB10A2: Rgb10a2unorm;
			case RG11B10UF: Rg11b10ufloat;
			case Depth16: Depth16unorm;
			case Depth24: Depth24plus;
			case Depth24Stencil8: Depth24plus_stencil8;
			case Depth32: Depth32float;
			default: throw "WebGPU: unsupported texture format " + f;
		};
	}

	override function isSupportedFormat(f:h3d.mat.Data.TextureFormat) {
		if(f == RG11B10UF) return surface != null && surface.rg11b10Renderable;
		try { texFormat(f); return true; } catch(e:Dynamic) return false;
	}

	override function allocDepthBuffer(t:h3d.mat.Texture):Texture return allocTexture(t);

	override function allocTexture(t:h3d.mat.Texture):Texture {
		var format = texFormat(t.format);
		if(t.format == RG11B10UF && (t.flags.has(Target) || t.flags.has(MipMapped)) && !surface.rg11b10Renderable)
			throw "WebGPU adapter cannot render to RG11B10UF textures";
		var usage:GPUTextureUsageFlags = (TEXTURE_BINDING:GPUTextureUsageFlags) | COPY_DST | COPY_SRC;
		if(t.flags.has(Target) || t.isDepth() || t.flags.has(MipMapped)) usage |= RENDER_ATTACHMENT;
		if(t.flags.has(Writable)) usage |= STORAGE_BINDING;

		var tex = device.createTexture({
			size:{width:t.width,height:t.height,depthOrArrayLayers:t.layerCount},
			format:format, dimension:t.flags.has(Is3D) ? D3 : D2, usage:usage, mipLevelCount:t.mipLevels
		});

		var id = nextId++;
		var shaderView = tex.createView({dimension:t.flags.has(Cube) ? Cube : t.flags.has(Is3D) ? D3 : t.layerCount > 1 ? D2_array : D2, aspect:t.hasStencil() ? Depth_only : All});
		return cast {tex:tex,format:format,id:id,view:shaderView,views:new Map<String,GPUTextureView>(),
			binding:{resource:shaderView,key:id,texture:t},samplerKey:-1,samplerBinding:null};
	}

	override function disposeTexture(t:h3d.mat.Texture) {
		var d:WebGPUTextureData = t.t;
		if(d != null) {
			invalidateResource(d.id);
			#if !js
			for(v in d.views) if(v != d.view) retire(v);
			retire(d.view);
			#end
			retire(d.tex);
		}
	}

	override function uploadTextureBitmap(t:h3d.mat.Texture,bmp:hxd.BitmapData,mipLevel:Int,side:Int) {
		var pixels = bmp.getPixels();
		uploadTexturePixels(t,pixels,mipLevel,side);
		pixels.dispose();
	}

	override function uploadTexturePixels(t:h3d.mat.Texture,pixels:hxd.Pixels,mipLevel:Int,side:Int) {
		var p = pixels;
		var required:hxd.PixelFormat = switch(t.format) {case RGB8 | SRGB: RGBA; case SRGB_ALPHA: p.format == SRGB_ALPHA ? SRGB_ALPHA : RGBA; case ARGB: BGRA; default:t.format;};
		if(p.format != required) {p = p.clone(); p.convert(required);}
		var d:WebGPUTextureData = t.t;
		var stride = hxd.Pixels.calcStride(p.width,p.format);

		// submit previous draws before changing a texture they could reference
		if(encoder != null || clearPending) {submit(); encoder = newEncoder();}
		device.queue.writeTexture({texture:d.tex,mipLevel:mipLevel,origin:{z:side}}, #if js p.bytes.getData() #else p.bytes #end,{offset:p.offset,bytesPerRow:stride,rowsPerImage:p.height},{width:p.width,height:p.height,depthOrArrayLayers:1});
		if(p != pixels) p.dispose();
	}

	#if js
	private function uploadTextureVideoElement(t:h3d.mat.Texture, video:js.html.VideoElement, mipLevel:Int, side:Int) {
		var d:WebGPUTextureData = t.t;

		// submit previous draws before changing a texture they could reference
		if (encoder != null || clearPending) {
			submit();
			encoder = newEncoder();
		}
		device.queue.copyExternalImageToTexture(
			{source:video, flipY:false},
			{texture:d.tex, mipLevel:mipLevel, origin:{z:side}, colorSpace:srgb, premultipliedAlpha:false},
			{width:video.videoWidth, height:video.videoHeight, depthOrArrayLayers:1});
	}
	#end

	var mipLayout:GPUBindGroupLayout;
	var mipPipelineLayout:GPUPipelineLayout;
	var mipVertex:GPUShaderModule;
	var mipFragment:GPUShaderModule;
	var mipSampler:GPUSampler;
	var mipIndices:GPU_Buffer;
	var mipPipelines:Map<String,GPURenderPipeline> = [];

	override function generateMipMaps(t:h3d.mat.Texture) {
		if(t.mipLevels <= 1) return;
		if(t.isDepth() || t.flags.has(Is3D)) throw "WebGPU: unsupported mipmap target";
		if(mipLayout == null) {
			mipLayout = device.createBindGroupLayout({entries:[{binding:0,visibility:FRAGMENT,texture:{sampleType:Float,viewDimension:D2}},{binding:1,visibility:FRAGMENT,sampler:{type:Filtering}}]});
			mipPipelineLayout = device.createPipelineLayout({bindGroupLayouts:[mipLayout]});
			mipVertex = device.createShaderModule({code:"struct Out { @builtin(position) pos: vec4f, @location(0) uv: vec2f }; @vertex fn main(@builtin(vertex_index) i: u32) -> Out { var o: Out; let uv = vec2f(f32((i << 1u) & 2u), f32(i & 2u)); o.pos = vec4f(uv * vec2f(2.0,-2.0) + vec2f(-1.0,1.0),0.0,1.0); o.uv = uv; return o; }"});
			mipFragment = device.createShaderModule({code:"@group(0) @binding(0) var src: texture_2d<f32>; @group(0) @binding(1) var smp: sampler; @fragment fn main(@location(0) uv:vec2f) -> @location(0) vec4f { return textureSample(src,smp,uv); }"});
			mipSampler = device.createSampler({minFilter:Linear,magFilter:Linear});
			mipIndices = device.createBuffer({size:8,usage:(INDEX:GPUBufferUsageFlags)|COPY_DST});

			var bytes = haxe.io.Bytes.alloc(8);bytes.setUInt16(2,1);bytes.setUInt16(4,2);
			device.queue.writeBuffer(mipIndices,0,#if js bytes.getData() #else bytes #end);
		}

		var d:WebGPUTextureData = t.t;
		var key:String = cast d.format;
		var p = mipPipelines.get(key);
		if(p == null) {
			p=device.createRenderPipeline({layout:mipPipelineLayout,vertex:{module:mipVertex,entryPoint:"main",buffers:[]},fragment:{module:mipFragment,entryPoint:"main",targets:[{format:d.format}]},primitive:{topology:Triangle_list,cullMode:None,frontFace:CCW}});
			mipPipelines.set(key,p);
		}

		var active = encoder != null;
		if(active) finishPass(); else encoder=newEncoder();
		for(layer in 0...t.layerCount) for(mip in 1...t.mipLevels) {
			var g=device.createBindGroup({layout:mipLayout,entries:[{binding:0,resource:view(t,layer,mip-1)},{binding:1,resource:mipSampler}]});
			var rp=encoder.beginRenderPass({colorAttachments:[{view:view(t,layer,mip),loadOp:Clear,storeOp:Store,clearValue:{r:0,g:0,b:0,a:0}}]});
			rp.setPipeline(p);rp.setBindGroup(0,g,[]);rp.setIndexBuffer(mipIndices,Uint16);rp.drawIndexed(3,1,0,0,0);rp.end();
		}

		if(!active)submit();
	}

	override function allocBuffer(b:h3d.Buffer):GPUBuffer {
		var usage:GPUBufferUsageFlags = (COPY_DST:GPUBufferUsageFlags) | COPY_SRC;
		if(b.flags.has(IndexBuffer)) usage |= INDEX;
		else if(b.flags.has(UniformBuffer)) usage |= (UNIFORM:GPUBufferUsageFlags) | STORAGE;
		else if(b.flags.has(ReadWriteBuffer)) usage |= (STORAGE:GPUBufferUsageFlags) | VERTEX;
		else usage |= VERTEX;

		var size = (b.getMemSize()+3)&~3;
		#if (hl && heaps_webgpu_transient_geometry)
		if(frameOpen && b.flags.has(Transient) && !b.flags.has(IndexBuffer) && !b.flags.has(UniformBuffer)
			&& !b.flags.has(ReadWriteBuffer) && size == b.getMemSize() && size > 0) {
			var slice=reserveGeometry(size);
			return cast {buf:slice.page.buffer,id:nextId++,encoderUse:-1,shadow:null,transient:slice};
		}
		#end
		return cast {buf:device.createBuffer({size:size,usage:usage}), id:nextId++, encoderUse:-1, shadow:b.flags.has(IndexBuffer) && b.format.strideBytes == 2 ? haxe.io.Bytes.alloc(size) : null,transient:null};
	}

	override function disposeBuffer(b:h3d.Buffer) {
		var d:WebGPUBufferData = b.vbuf;
		if(d != null) {
			if(d.transient != null) return; // the page is owned by the frame
			if(b.flags.has(UniformBuffer) || b.flags.has(ReadWriteBuffer)) invalidateResource(d.id);
			retire(d.buf);
		}
	}

	public function discardBuffer(b:h3d.Buffer) {
		disposeBuffer(b);
		b.vbuf = allocBuffer(b);
	}

	function writeBuffer(b:h3d.Buffer,offset:Int,bytes:haxe.io.Bytes,src:Int,size:Int) {
		var d:WebGPUBufferData = b.vbuf;
		#if (hl && heaps_webgpu_transient_geometry)
		var slice=d.transient;
		if(slice != null) {
			if(!frameOpen || slice.frame != frameEpoch || slice.uploaded || offset != 0 || size != slice.size)
				throw "WebGPU: transient vertex buffer requires one complete upload in its own frame";
			// A partial submission may have flushed a reserved slice before
			// its first upload. That slice cannot have been drawn yet, so
			// a direct write to its disjoint range preserves ordering.
			if(slice.offset < slice.page.uploaded)
				device.queue.writeBufferRange(slice.page.buffer,slice.offset,bytes,src,size);
			else slice.page.staging.blit(slice.offset,bytes,src,size);
			slice.uploaded=true;
			return;
		}
		#end
		if(d.shadow != null) {
			d.shadow.blit(offset,bytes,src,size);

			var end = (offset+size+3)&~3;
			offset &= ~3;
			bytes = d.shadow; src = offset; size = end-offset;
		}

		// Queue writes may precede the current encoder only if it has not
		// referenced this buffer. Storage buffers retain the conservative path.
		if(encoder != null && (d.encoderUse == encoderEpoch || b.flags.has(UniformBuffer) || b.flags.has(ReadWriteBuffer))) {
			d.encoderUse = encoderEpoch;
			finishPass();

			var copy = device.createBuffer({size:size,usage:COPY_SRC,mappedAtCreation:true});
			#if js
			new js.lib.Uint8Array(copy.getMappedRange()).set(new js.lib.Uint8Array(bytes.getData(),src,size));
			copy.unmap();
			#else
			copy.writeMapped(bytes.sub(src,size));
			#end
			encoder.copyBufferToBuffer(copy,0,d.buf,offset,size);
			pendingFree.push(copy);
		} else {
			#if js
			device.queue.writeBuffer(d.buf,offset,new js.lib.Uint8Array(bytes.getData(),src,size));
			#else
			device.queue.writeBufferRange(d.buf,offset,bytes,src,size);
			#end
		}
	}

	override function uploadBufferBytes(b:h3d.Buffer,startVertex:Int,vertexCount:Int,buf:haxe.io.Bytes,bufPos:Int)
		writeBuffer(b,startVertex*b.format.strideBytes,buf,bufPos,vertexCount*b.format.strideBytes);

	override function uploadBufferData(b:h3d.Buffer,startVertex:Int,vertexCount:Int,buf:hxd.FloatBuffer,bufPos:Int) {
		#if js
		var arr:js.lib.Float32Array = buf.getNative();
		writeBuffer(b,startVertex*b.format.strideBytes,haxe.io.Bytes.ofData(arr.buffer),arr.byteOffset+bufPos*4,vertexCount*b.format.strideBytes);
		#else
		#if (hl && heaps_webgpu_transient_geometry)
		var d:WebGPUBufferData = b.vbuf;
		var slice = d.transient;
		if(slice != null && slice.offset >= slice.page.uploaded) {
			var size = vertexCount*b.format.strideBytes;
			var src = bufPos*4;
			if(!frameOpen || slice.frame != frameEpoch || slice.uploaded || startVertex != 0 || size != slice.size)
				throw "WebGPU: transient vertex buffer requires one complete upload in its own frame";
			if(src < 0 || size > buf.length*4-src) throw haxe.io.Error.OutsideBounds;
			(@:privateAccess slice.page.staging.b).blit(slice.offset,hl.Bytes.getArray(buf.getNative()),src,size);
			slice.uploaded=true;
			return;
		}
		#end
		var bytes = hxd.platform.Memory.floatsToBytes(buf);
		writeBuffer(b,startVertex*b.format.strideBytes,bytes,bufPos*4,vertexCount*b.format.strideBytes);
		#end
	}

	override function uploadIndexData(b:h3d.Buffer,startIndice:Int,indiceCount:Int,buf:hxd.IndexBuffer,bufPos:Int) {
		var data = haxe.io.Bytes.alloc(indiceCount*2);
		for(i in 0...indiceCount) data.setUInt16(i*2,buf[bufPos+i]);
		writeBuffer(b,startIndice*2,data,0,data.length);
	}

	function compileStage(source:hxsl.RuntimeShader.RuntimeShaderData,group:Int,locations:Map<String,Int>,compute = false,?depthSlots:Array<Bool>,?immediateOffsets:Map<Int,Int>):Stage {
		final out = new hxsl.WgslOut(group,locations,depthSlots,immediateOffsets);
		final s = new Stage();
		#if (hl && heaps_webgpu_immediates)
		if(immediateOffsets != null) for(v in source.data.vars) if(immediateOffsets.exists(v.id)) {
			var range = {offset:immediateOffsets.get(v.id),size:v.type.size()*4};
			s.immediateParams = range;
		}
		#end
		s.source = out.run(source.data);

		s.module = device.createShaderModule({code:s.source});

		var entries:Array<GPUBindGroupLayoutEntry> = [];
		var visibility:GPUShaderStageFlags = compute ? COMPUTE : group == 0 ? VERTEX : FRAGMENT;
		var texSlot = 0;
		for(b in out.bindings) {
			switch(b.variable.type) {
				case TArray(t,_) if(t.match(TSampler(_,_))):
					s.textures.push({binding:b.binding,type:t});
					var dim:GPUTextureViewDimension = switch(t) {
						case TSampler(T2D,false): D2;
						case TSampler(T2D,true): D2_array;
						case TSampler(TCube,false): Cube;
						case TSampler(T3D,false): D3;
						default: throw "WebGPU: unsupported sampler type " + t;
					};

					var depth = depthSlots != null && depthSlots[texSlot++] == true;
					entries.push({binding:b.binding,visibility:visibility,texture:{sampleType:depth ? Depth : Float,viewDimension:dim}});
					entries.push({binding:b.binding+1,visibility:visibility,sampler:{type:depth ? Non_filtering : Filtering}});
				case TBuffer(_,_,kind):
					s.buffers.push(b.binding);
					entries.push({binding:b.binding,visibility:visibility,buffer:{type:kind == Uniform ? Uniform : kind == RW ? Storage : Read_only_storage}});
				default:
					var size = b.variable.type.size()*4;
					(b.variable.kind == Global ? s.globals : s.params).push({binding:b.binding,size:size});
					entries.push({binding:b.binding,visibility:visibility,buffer:{type:Uniform, minBindingSize:size,hasDynamicOffset:true}});
					s.dynamicBindings.push(b.binding);
			}
		}

		s.layout = device.createBindGroupLayout({entries:entries});

		return s;
	}

	#if (hl && heaps_webgpu_immediates)
	static function packedUniform(data:hxsl.RuntimeShader.RuntimeShaderData,kind:VarKind):TVar {
		var packed:TVar = null;
		for(v in data.data.vars) if(v.kind == kind) switch(v.type) {
			case TArray(TVec(4,VFloat),SConst(n)):
				if(packed != null || n == 0) return null;
				packed = v;
			case TArray(TSampler(_,_),_) | TBuffer(_,_,_):
			default: return null;
		}
		return packed;
	}
	#end

	function compile(shader:hxsl.RuntimeShader,?vd:Array<Bool>,?fd:Array<Bool>,variant=""):Program {
		var s = new Program();
		s.shader = shader; s.variant = variant;

		var locations:Map<String,Int> = [];
		if(shader.mode == Compute) {
			s.vertex = compileStage(shader.compute,0,locations,true,vd);
			s.layout = device.createPipelineLayout({bindGroupLayouts:[s.vertex.layout]});
			s.compute = device.createComputePipeline({layout:s.layout,compute:{module:s.vertex.module,entryPoint:"main"}});

			return s;
		}

		#if (hl && heaps_webgpu_immediates)
		var limit = device.immediateLimit;
		var vo:Map<Int,Int> = [], fo:Map<Int,Int> = [];
		var size = 0;
		function reserve(data:hxsl.RuntimeShader.RuntimeShaderData,kind:VarKind,offsets:Map<Int,Int>) {
			var v = packedUniform(data,kind);
			if(v == null) return;
			var n = v.type.size()*4;
			if(n > limit-size) return;
			offsets.set(v.id,size);
			size += n;
		}
		reserve(shader.vertex,Param,vo);
		reserve(shader.fragment,Param,fo);
		s.vertex = compileStage(shader.vertex,0,locations,false,vd,vo);
		s.fragment = compileStage(shader.fragment,1,locations,false,fd,fo);
		if(size > 0) {
			s.immediateData = haxe.io.Bytes.alloc(size);
			s.layout = device.createImmediatePipelineLayout({bindGroupLayouts:[s.vertex.layout,s.fragment.layout]},size);
		} else s.layout = device.createPipelineLayout({bindGroupLayouts:[s.vertex.layout,s.fragment.layout]});
		#else
		s.vertex = compileStage(shader.vertex,0,locations,false,vd);
		s.fragment = compileStage(shader.fragment,1,locations,false,fd);
		s.layout = device.createPipelineLayout({bindGroupLayouts:[s.vertex.layout,s.fragment.layout]});
		#end
		s.format = BufferFormat.make([for(v in shader.vertex.data.vars) if(v.kind == Input) {name:v.name,type:InputFormat.fromHXSL(v.type)}]);

		return s;
	}

	override function selectShader(shader:hxsl.RuntimeShader) {
		if(current != null && current.shader == shader) return false;

		var s = programs.get(shader.id);
		if(s == null) {s = compile(shader); programs.set(shader.id,s);}
		if(current == s) return false;
		current = s;

		return true;
	}

	override function getNativeShaderCode(shader:hxsl.RuntimeShader) {
		var s = current != null && current.shader == shader ? current : programs.get(shader.id);

		return s == null ? null : s.vertex.source + (s.fragment == null ? "" : "\n\n" + s.fragment.source);
	}

	override function selectMaterial(pass:Pass) this.pass = pass;

	override function setDepthBias(depthBias:Float,slopeScaledBias:Float) { this.depthBias = depthBias; slopeBias = slopeScaledBias; }

	// Bound the retained GPU allocation and its matching CPU staging bytes
	// even when a frame temporarily uploads a very large mesh.
	#if (hl && heaps_webgpu_transient_geometry)
	function reserveGeometry(size:Int):TransientSlice {
		var p = geometryPages.length == 0 ? null : geometryPages[geometryPages.length-1];
		var offset = p == null ? 0 : p.used;
		if(p == null || offset+size > p.buffer.size) {
			p=freeGeometryPages.pop();
			if(p != null) freeGeometryBytes-=p.buffer.size;
			if(p == null || p.buffer.size<size) {
				if(p != null) destroyUploadPage(p);
				var capacity=Std.int(Math.max(256*1024,size));
				p={buffer:device.createBuffer({size:capacity,usage:(VERTEX:GPUBufferUsageFlags)|COPY_DST}),
					staging:haxe.io.Bytes.alloc(capacity),used:0,uploaded:0,id:nextId++,geometry:true};
			}
			geometryPages.push(p);
			offset=0;
		}
		p.used=offset+size;
		return {page:p,offset:offset,size:size,frame:frameEpoch,uploaded:false};
	}
	#end

	function recycleUploadPage(page:UploadPage) {
		if(page.geometry) {
			if(disposed || lost || freeGeometryPages.length >= 8 || page.buffer.size > MAX_FREE_UPLOAD_BYTES-freeGeometryBytes) {
				destroyUploadPage(page);
				return;
			}
			page.used=page.uploaded=0;
			freeGeometryBytes+=page.buffer.size;
			freeGeometryPages.push(page);
			return;
		}
		if (disposed || lost || freePages.length >= 8 || page.buffer.size > MAX_FREE_UPLOAD_BYTES - freePageBytes) {
			destroyUploadPage(page);
			return;
		}
		page.used = 0;
		page.uploaded = 0;
		freePageBytes += page.buffer.size;
		freePages.push(page);
	}

	function reserveUpload(size:Int,alignment:Int):{page:UploadPage,offset:Int} {
		var page = pages.length == 0 ? null : pages[pages.length-1];
		var pos = page == null ? 0 : (page.used+alignment-1)&~(alignment-1);
		if(page == null || pos+size > page.buffer.size) {
			page = freePages.pop();
			if (page != null) freePageBytes -= page.buffer.size;
			if(page == null || page.buffer.size < size) {
				if(page != null) destroyUploadPage(page);
				var capacity = Std.int(Math.max(1024*1024,size));
				page = {buffer:device.createBuffer({size:capacity,usage:(UNIFORM:GPUBufferUsageFlags)|COPY_DST}),staging:haxe.io.Bytes.alloc(capacity),used:0,uploaded:0,id:nextId++,geometry:false};
			}

			pages.push(page); pos = 0;
		}

		page.used = pos+size;
		return {page:page,offset:pos};
	}

	function uniform(data:hxd.impl.TypedArray.Float32Array,size:Int):{page:UploadPage,offset:Int} {
		var alignment = #if js Std.int(device.limits.minUniformBufferOffsetAlignment) #else device.alignment #end;
		var u = reserveUpload(size,alignment);
		var page = u.page, pos = u.offset;
		// A single batched draw typically uploads just two uniforms. Avoid
		// staging/flush overhead on that path; large frames still coalesce
		// their remaining uploads. Slices are disjoint, and the initial
		// direct writes precede all staged writes in this submission.
		if (uniformWrites++ < 2) {
			device.queue.writeBuffer(page.buffer,pos,#if js new js.lib.Float32Array(data.buffer,data.byteOffset,size>>2) #elseif hl @:privateAccess new haxe.io.Bytes(hl.Bytes.getArray(data.toData()),size) #else shaderBytes(data,size) #end);
			page.uploaded = page.used;
			return u;
		}
		#if js
		page.staging.blit(pos,haxe.io.Bytes.ofData(data.buffer),data.byteOffset,size);
		#elseif hl
		(@:privateAccess page.staging.b).blit(pos,hl.Bytes.getArray(data.toData()),0,size);
		#else
		page.staging.blit(pos,shaderBytes(data,size),0,size);
		#end
		return u;
	}

	// Every recorded draw refers to a distinct aligned slice. Coalesce the
	// staged writes before *each* submission, including a mid-frame readback.
	// A page stays alive until all commands that reference it have completed.
	function flushUploadPages() {
		flushPageList(pages);
		if(geometryPages.length != 0) flushPageList(geometryPages);
	}

	function flushPageList(list:Array<UploadPage>) {
		for (page in list) {
			var offset = page.uploaded;
			var size = page.used - offset;
			if (size == 0) continue;
			#if js
			device.queue.writeBuffer(page.buffer,offset,new js.lib.Uint8Array(page.staging.getData(),offset,size));
			#else
			device.queue.writeBufferRange(page.buffer,offset,page.staging,offset,size);
			#end
			page.uploaded = page.used;
		}
	}

	function sampler(t:h3d.mat.Texture):SamplerEntry {
		// Texture's startingMip is a four-bit field; the enum values fit
		// in two bits each. Encode the whole sampler state without strings.
		var depth = t.isDepth();
		var key = t.wrap.getIndex() | (t.filter.getIndex() << 2) | (t.mipMap.getIndex() << 4) | (t.startingMip << 6) | (depth ? 1 << 10 : 0);
		var data:WebGPUTextureData = t.t;
		if(data.samplerKey == key && data.samplerBinding != null) return data.samplerBinding;
		var s = samplers.get(key);
		if(s == null) {
			var mode:GPUAddressMode = switch(t.wrap) {case Clamp:Clamp_to_edge;case Repeat:Repeat;case Mirror:Mirror_repeat;};
			var filter:GPUFilterMode = t.filter == Nearest || depth ? Nearest : Linear;
			var handle=device.createSampler({addressModeU:mode,addressModeV:mode,addressModeW:mode,magFilter:filter,minFilter:filter,mipmapFilter:t.mipMap == Linear && !depth ? Linear : Nearest,lodMinClamp:t.startingMip});
			var id=nextId++;
			s={sampler:handle,id:id,binding:{resource:handle,key:id,texture:null}};
			samplers.set(key,s);
		}
		data.samplerKey = key;
		data.samplerBinding = s;
		return s;
	}

	// Entries are immutable: depth variants shallow-copy the resource array.
	inline function setResource(stage:Stage,binding:Int,key:Int,resource:GPUBindingResource,?texture:h3d.mat.Texture) {
		var old = stage.resources[binding];
		if (old == null || old.key != key) {
			stage.resources[binding] = {resource:resource,key:key,texture:texture};
			stage.resourcesDirty = true;
		}
	}

	// Texture.realloc can issue arbitrary rendering commands. Save the original
	// program's uploaded binding state and the caller's scratch shader buffers
	// only on this rare path, not for each ordinary draw.
	function ensureShaderTextures(buffers:h3d.shader.Buffers) {
		var original = current;
		var shader = original.shader;
		var needs = false;
		for(i in 0...shader.vertex.texturesCount) {
			var t = buffers.vertex.tex[i];
			if(t != null && t.t == null && !t.isDisposed()) {needs = true; break;}
		}
		if(!needs && shader.fragment != null) for(i in 0...shader.fragment.texturesCount) {
			var t = buffers.fragment.tex[i];
			if(t != null && t.t == null && !t.isDisposed()) {needs = true; break;}
		}
		if(!needs) return;

		var originalPass = pass;
		var originalZone = zone;
		var originalDepthBias = depthBias, originalSlopeBias = slopeBias;
		var vr = original.vertex.resources.copy(), vo = original.vertex.offsets.copy();
		var fr = original.fragment == null ? null : original.fragment.resources.copy();
		var fo = original.fragment == null ? null : original.fragment.offsets.copy();
		#if (hl && heaps_webgpu_immediates)
		var immediate = original.immediateData == null ? null : original.immediateData.sub(0,original.immediateData.length);
		#end
		var vb = copyShaderBuffers(buffers.vertex);
		var fb = copyShaderBuffers(buffers.fragment);
		for(i in 0...shader.vertex.texturesCount) {
			var t = vb.tex[i];
			if(t != null && !t.isDisposed()) t.checkAlloc();
		}
		if(shader.fragment != null) for(i in 0...shader.fragment.texturesCount) {
			var t = fb.tex[i];
			if(t != null && !t.isDisposed()) t.checkAlloc();
		}
		buffers.vertex = vb;
		buffers.fragment = fb;
		current = original;
		pass = originalPass;
		depthBias = originalDepthBias;
		slopeBias = originalSlopeBias;
		@:privateAccess h3d.Engine.getCurrent().flushTarget();
		zone = originalZone;
		original.vertex.resources = vr;
		original.vertex.offsets = vo;
		original.vertex.resourcesDirty = true;
		if(original.fragment != null) {
			original.fragment.resources = fr;
			original.fragment.offsets = fo;
			original.fragment.resourcesDirty = true;
		}
		#if (hl && heaps_webgpu_immediates)
		if(immediate != null) original.immediateData = immediate;
		#end
	}

	static function copyShaderBuffers(source:h3d.shader.Buffers.ShaderBuffers):h3d.shader.Buffers.ShaderBuffers {
		var out = new h3d.shader.Buffers.ShaderBuffers();
		out.globals = new hxd.impl.TypedArray.Float32Array(source.globals.length);
		out.params = new hxd.impl.TypedArray.Float32Array(source.params.length);
		for(i in 0...source.globals.length) out.globals[i] = source.globals[i];
		for(i in 0...source.params.length) out.params[i] = source.params[i];
		out.tex = source.tex.copy();
		if(source.buffers != null) out.buffers = source.buffers.copy();
		if(source.texHandles != null) out.texHandles = source.texHandles.copy();
		if(source.bufHandles != null) out.bufHandles = source.bufHandles.copy();
		return out;
	}

	override function uploadShaderBuffers(buffers:h3d.shader.Buffers,which:h3d.shader.Buffers.BufferKind) {
		if(current == null) return;
		if(which == Textures) {
			ensureShaderTextures(buffers);
			var sh = current.shader;
			// Normal color-only draws need neither temporary arrays nor a string key.
			var vd = depthSignature(buffers.vertex,sh.vertex.texturesCount);
			var fd = sh.fragment == null ? null : depthSignature(buffers.fragment,sh.fragment.texturesCount);
			var variant = vd != null || fd != null ? (vd == null ? "" : vd.join(",")) + "|" + (fd == null ? "" : fd.join(",")) : "";
			if(variant != current.variant) {
				var key = sh.id + ":" + variant;
				var next = variant == "" ? programs.get(sh.id) : variants.get(key);
				if(next == null) {next = compile(sh,vd,fd,variant);variants.set(key,next);}
				next.vertex.resourcesDirty = true;
				next.vertex.resources = current.vertex.resources.copy();
				next.vertex.offsets = current.vertex.offsets.copy();
				if(next.fragment != null) {
					next.fragment.resourcesDirty = true;
					next.fragment.resources = current.fragment.resources.copy();
					next.fragment.offsets = current.fragment.offsets.copy();
				}

				#if (hl && heaps_webgpu_immediates)
				if(next.immediateData != null) next.immediateData.blit(0,current.immediateData,0,next.immediateData.length);
				#end
				current = next;
			}
		}

		fill(current.vertex,buffers.vertex,which);
		if(current.fragment != null) fill(current.fragment,buffers.fragment,which);
	}

	function fill(stage:Stage,buffers:h3d.shader.Buffers.ShaderBuffers,which:h3d.shader.Buffers.BufferKind) {
		switch(which) {
			case Globals | Params:
				#if (hl && heaps_webgpu_immediates)
				var range = which == Params ? stage.immediateParams : null;
				if(range != null) {
					var input = buffers.params;
					(@:privateAccess current.immediateData.b).blit(range.offset,hl.Bytes.getArray(input.toData()),0,range.size);
				}
				#end
				var data = which == Globals ? buffers.globals : buffers.params;
				for(b in (which == Globals ? stage.globals : stage.params)) {
					var u = uniform(data,b.size);
					setResource(stage,b.binding,u.page.id,({buffer:u.page.buffer,size:b.size}:GPUBufferBinding));
					stage.offsets[b.binding] = u.offset;
				}
			case Textures:
				for(i=>b in stage.textures) {
					var tex = buffers.tex[i];
					if(tex == null || tex.isDisposed()) {
						tex = switch(b.type) {
							case TSampler(TCube,false): h3d.mat.Texture.defaultCubeTexture();
							case TSampler(T3D,false): h3d.mat.Texture3D.default3DTexture();
							case TSampler(_,true): h3d.mat.TextureArray.defaultArrayTexture();
							default: h3d.mat.Texture.fromColor(h3d.mat.Defaults.loadingTextureColor);
						};
					}
					tex.checkAlloc();
					if(tex.t == null) throw "WebGPU: disposed shader texture";
					tex.lastFrame = hxd.Timer.frameCount;
					var d:WebGPUTextureData = tex.t;
					var s = sampler(tex);
					if(stage.resources[b.binding] != d.binding) {
						stage.resources[b.binding] = d.binding;
						stage.resourcesDirty = true;
					}
					if(stage.resources[b.binding+1] != s.binding) {
						stage.resources[b.binding+1] = s.binding;
						stage.resourcesDirty = true;
					}
				}
			case Buffers:
				for(i=>binding in stage.buffers) {
					var buf = buffers.buffers[i];
					var d:WebGPUBufferData = buf.vbuf;
					setResource(stage,binding,d.id,({buffer:d.buf}:GPUBufferBinding));
				}
		}
	}

	static function depthSignature(buffers:h3d.shader.Buffers.ShaderBuffers,count:Int):Array<Bool> {
		var signature:Array<Bool> = null;
		for(i in 0...count) {
			var tex = buffers.tex[i];
			var depth = tex != null && tex.isDepth();
			if(depth && signature == null) signature = [for(_ in 0...count) false];
			if(signature != null) signature[i] = depth;
		}
		return signature;
	}

	// A cached group retains the referenced native resources. Remove entries
	// when their logical texture/buffer/page is disposed, not just when the
	// stage reaches its arbitrary cache limit.
	function evictGroup(entry:StageGroup) {
		var stage = entry.stage;
		var bucket = stage.groups.get(entry.hash);
		if(bucket == null || !bucket.remove(entry)) return;
		if(bucket.length == 0) stage.groups.remove(entry.hash);
		stage.groupCount--;
		for(id in entry.keys) if(id != 0) {
			var refs = resourceGroups.get(id);
			if(refs != null) {
				refs.remove(entry);
				if(refs.length == 0) resourceGroups.remove(id);
			}
		}
		if(stage.lastGroup == entry.group) {
			stage.lastGroup = null;
			stage.resourcesDirty = true;
		}
		for(i in 0...boundGroups.length) if(boundGroups[i] == entry.group) boundGroups[i] = null;
		// Native command buffers retain their dependencies; defer explicit
		// close until the logical frame has completed.
		#if !js
		retire(entry.group);
		#end
	}

	function clearStageGroups(stage:Stage) {
		var entries = [for(bucket in stage.groups) for(entry in bucket) entry];
		for(entry in entries) evictGroup(entry);
	}

	function invalidateResource(id:Int) {
		var refs = resourceGroups.get(id);
		if(refs != null) while(refs.length > 0) {
			var entry = refs[refs.length-1];
			invalidateStageResource(entry.stage,id);
			evictGroup(entry);
		}
		if(current != null) {
			invalidateStageResource(current.vertex,id);
			if(current.fragment != null) invalidateStageResource(current.fragment,id);
		}
	}

	inline function invalidateStageResource(stage:Stage,id:Int) {
		for(i in 0...stage.resources.length) {
			var r = stage.resources[i];
			if(r != null && r.key == id) {stage.resources[i] = null;stage.resourcesDirty = true;}
		}
	}

	function destroyUploadPage(page:UploadPage) {
		invalidateResource(page.id);
		page.buffer.destroy();
	}

	function bind(stage:Stage,group:Int,?compute:GPUComputePassEncoder) {
		if(stage.resources.length == 0) return;
		var same = stage.lastGroup != null && !stage.resourcesDirty;
		if(stage.lastUseFrame != hxd.Timer.frameCount) {
			stage.lastUseFrame = hxd.Timer.frameCount;
			for(r in stage.resources) if(r != null && r.texture != null) r.texture.lastFrame = hxd.Timer.frameCount;
		}
		var g = stage.lastGroup;
		if(!same) {
			var keys = stage.lastKeys;
			keys.resize(stage.resources.length);
			var hash = 0;
			for(i => r in stage.resources) {
				var id = r == null ? 0 : r.key;
				keys[i] = id;
				hash = (hash * 31 + id) | 0;
			}
			var bucket = stage.groups.get(hash);
			g = null;
			if (bucket != null) {
				for (entry in bucket) {
					if (entry.keys.length != keys.length) continue;
					var equal = true;
					for (i in 0...keys.length)
						if (entry.keys[i] != keys[i]) {equal = false; break;}
					if (equal) {g = entry.group; break;}
				}
			}
			if(g == null) {
				var entries = [for(i=>r in stage.resources) if(r != null) {binding:i,resource:r.resource}];
				g = device.createBindGroup({layout:stage.layout,entries:entries});
				// Full keys are compared inside each hash bucket. Clearing
				// the bounded cache cannot invalidate submitted commands.
				if(stage.groupCount >= 512) {
					clearStageGroups(stage);
					bucket = null;
				}
				if (bucket == null) {bucket = []; stage.groups.set(hash,bucket);}
				var entry:StageGroup = {keys:keys.copy(),group:g,stage:stage,hash:hash};
				bucket.push(entry);
				stage.groupCount++;
				// Record dependencies only on a cache miss, not per draw.
				for(id in entry.keys) if(id != 0) {
					var refs = resourceGroups.get(id);
					if(refs == null) {refs = []; resourceGroups.set(id,refs);}
					if(refs.indexOf(entry) < 0) refs.push(entry);
				}
			}
			stage.lastGroup = g;
			stage.resourcesDirty = false;
		}

		var offsets = compute == null ? boundOffsets[group] : stage.dynamicOffsets;
		var count = stage.dynamicBindings.length;
		if(compute == null && boundGroups[group] == g && offsets.length == count) {
			var unchanged = true;
			for(i in 0...count)
				if(offsets[i] != stage.offsets[stage.dynamicBindings[i]]) {unchanged = false; break;}
			if(unchanged) return;
		}

		offsets.resize(count);
		for(i in 0...count) offsets[i] = stage.offsets[stage.dynamicBindings[i]];
		if(compute == null) {
			renderPass.setBindGroup(group,g,offsets);
			boundGroups[group] = g;
		} else compute.setBindGroup(group,g,offsets);
	}

	var singleBuffer:Array<h3d.Buffer> = [null];
	var lastSingleData:WebGPUBufferData;
	var lastSingleFormat:BufferFormat;
	var lastSingleBufferFormat:BufferFormat;
	override function selectBuffer(buffer:h3d.Buffer) {
		var d:WebGPUBufferData = buffer.vbuf;
		if(lastSingleData == d && lastSingleFormat == current.format) return;
		// A different allocation of the same single-buffer layout only changes
		// the vertex resources, not the shader-to-attribute mapping.
		if(lastSingleBufferFormat == buffer.format && lastSingleFormat == current.format) {
			for(s in streams) {s.buffer=d.buf;s.data=d;}
			lastSingleData=d;
			return;
		}
		singleBuffer[0] = buffer;
		selectMultiBuffers(null,singleBuffer);
		lastSingleData=d;
		lastSingleFormat=current.format;
		lastSingleBufferFormat=buffer.format;
		singleBuffer[0] = null;
	}

	override function selectMultiBuffers(format:hxd.BufferFormat.MultiFormat,buffers:Array<h3d.Buffer>) {
		lastSingleData = null;
		lastSingleBufferFormat = null;
		var map = format == null ? buffers[0].format.resolveMapping(current.format) : format.resolveMapping(current.format);
		// the mapping is cached by BufferFormat; buffer allocations may still change
		if(streamMapping == map && streamFormat == current.format) {
			var same = true;
			for(s in streams)
				if(s.stride != buffers[s.bufferIndex].format.strideBytes) {same = false; break;}
			if(same) {
				for(s in streams) {
					var d:WebGPUBufferData = buffers[s.bufferIndex].vbuf;
					s.buffer = d.buf;
					s.data = d;
				}
				return;
			}
		}

		streams = [];
		var byBuffer:Map<Int,VertexStream> = [];
		for(i => m in map) {
			var b = buffers[m.bufferIndex];
			var d:WebGPUBufferData = b.vbuf;
			var input = @:privateAccess current.format.inputs[i];
			var fmt = switch([input.type,m.precision]) {
				case [DFloat,F32]:"float32";
				case [DVec2,F32]:"float32x2";
				case [DVec3,F32]:"float32x3";
				case [DVec4,F32]:"float32x4";
				case [DBytes4,_]:"uint8x4";
				case [DVec2,F16]:"float16x2";
				case [DVec4,F16]:"float16x4";
				case [DVec4,U8]:"unorm8x4";
				case [DVec4,S8]:"snorm8x4";
				default:throw "WebGPU: unsupported vertex format " + input.type + " " + m.precision;
			};

			var stream = byBuffer.get(m.bufferIndex);
			if(stream == null) {
				stream = {bufferIndex:m.bufferIndex,buffer:d.buf,data:d,stride:b.format.strideBytes,attributes:[]};
				byBuffer.set(m.bufferIndex,stream);streams.push(stream);
			}

			stream.attributes.push({shaderLocation:i,offset:m.offset,format:cast fmt});
		}
		streamMapping = map;
		streamFormat = current.format;
		streamLayout = [for(s in streams) s.stride+":"+[for(a in s.attributes) '${a.shaderLocation}:${a.offset}:${a.format}'].join(",")].join(";");
	}

	static var STENCIL:Array<GPUStencilOperation> = [Keep,Zero,Replace,Increment_clamp,Increment_wrap,Decrement_clamp,Decrement_wrap,Invert];
	static var CMP:Array<GPUCompareFunction> = [Always,Never,Equal,Not_equal,Greater,Greater_equal,Less,Less_equal];
	static var OP:Array<GPUBlendOperation> = [Add,Subtract,Reverse_subtract,Min,Max];
	static var BLEND:Array<GPUBlendFactor> = [One,Zero,Src_alpha,Src,Dst_alpha,Dst,One_minus_src_alpha,One_minus_src,One_minus_dst_alpha,One_minus_dst,Constant,Constant,One_minus_constant,One_minus_constant,Src_alpha_saturated];

	static inline function attachmentMask(packed:Int,index:Int):Int {
		var mask = (packed >>> (index*4)) & 15;
		return index == 0 || mask != 0 ? mask : packed & 15;
	}

	function pipeline():GPURenderPipeline {
		var stencil = pass.stencil;
		var bits = @:privateAccess pass.bits;
		// reference is dynamic render-pass state, not pipeline state
		var stencilMasks = stencil == null ? -1 : stencil.readMask | (stencil.writeMask << 8);
		var stencilOps = stencil == null ? 0 : @:privateAccess stencil.opBits;
		var state = pipelineState;
		if(state != null && state.program == current && state.bits == bits && state.colorMask == pass.colorMask
			&& state.stencilMasks == stencilMasks && state.stencilOps == stencilOps
			&& state.depthBias == depthBias && state.slopeBias == slopeBias && state.depthReadOnly == depthReadOnly
			&& state.colorFormats == colorFormats && state.depthFormat == depthFormat && state.streamLayout == streamLayout)
			return lastPipeline;

		var keyParts:Array<Dynamic> = [bits,pass.colorMask,stencilMasks,stencilOps,depthBias,slopeBias,depthReadOnly,colorFormats.join(","),depthFormat,streamLayout];
		var key = keyParts.join("|");
		var p = current.pipelines.get(key);
		if(p == null) {
			var layouts:Array<GPUVertexBufferLayout> = [for(s in streams) {arrayStride:s.stride,attributes:s.attributes}];
			var targets:Array<GPUColorTargetState> = [for(i=>f in colorFormats) {format:f,writeMask:attachmentMask(pass.colorMask,i),blend:pass.blendSrc == One && pass.blendDst == Zero && pass.blendAlphaSrc == One && pass.blendAlphaDst == Zero && pass.blendOp == Add && pass.blendAlphaOp == Add ? #if js js.Lib.undefined #else null #end : {color:{operation:OP[pass.blendOp.getIndex()],srcFactor:BLEND[pass.blendSrc.getIndex()],dstFactor:BLEND[pass.blendDst.getIndex()]},alpha:{operation:OP[pass.blendAlphaOp.getIndex()],srcFactor:BLEND[pass.blendAlphaSrc.getIndex()],dstFactor:BLEND[pass.blendAlphaDst.getIndex()]}}}];
			var desc:GPURenderPipelineDescriptor = {layout:current.layout,vertex:{module:current.vertex.module,entryPoint:"main",buffers:layouts},fragment:{module:current.fragment.module,entryPoint:"main",targets:targets},primitive:{topology:Triangle_list,frontFace:CW,cullMode:switch(pass.culling){case Back:Back;case Front:Front;default:None;}}};
			if(depthFormat != null) {
				desc.depthStencil = {format:depthFormat,depthWriteEnabled:pass.depthWrite && !depthReadOnly,depthCompare:CMP[pass.depthTest.getIndex()],depthBias:Std.int(depthBias),depthBiasSlopeScale:slopeBias};
				if(stencil != null && (depthFormat == Depth24plus_stencil8 || depthFormat == Depth32float_stencil8)) {
					desc.depthStencil.stencilReadMask = stencil.readMask;
					desc.depthStencil.stencilWriteMask = depthReadOnly ? 0 : stencil.writeMask;
					desc.depthStencil.stencilFront = {compare:CMP[stencil.frontTest.getIndex()],failOp:STENCIL[stencil.frontSTfail.getIndex()],depthFailOp:STENCIL[stencil.frontDPfail.getIndex()],passOp:STENCIL[stencil.frontPass.getIndex()]};
					desc.depthStencil.stencilBack = {compare:CMP[stencil.backTest.getIndex()],failOp:STENCIL[stencil.backSTfail.getIndex()],depthFailOp:STENCIL[stencil.backDPfail.getIndex()],passOp:STENCIL[stencil.backPass.getIndex()]};
				}
			}

			p = device.createRenderPipeline(desc);
			current.pipelines.set(key,p);
		}
		pipelineState = {
			program:current, bits:bits, colorMask:pass.colorMask, stencilMasks:stencilMasks, stencilOps:stencilOps,
			depthBias:depthBias, slopeBias:slopeBias, depthReadOnly:depthReadOnly,
			colorFormats:colorFormats, depthFormat:depthFormat, streamLayout:streamLayout
		};
		lastPipeline = p;

		return p;
	}

	override function computeDispatch(x=1,y=1,z=1,barrier=true) {
		if(current == null || current.compute == null)throw "WebGPU: no compute shader selected";

		var active = encoder != null;
		if(active) finishPass(); else encoder = newEncoder();

		var cp = encoder.beginComputePass();
		cp.setPipeline(current.compute);
		bind(current.vertex,0,cp);
		cp.dispatchWorkgroups(x,y,z);
		cp.end();
		if(!active)submit();
	}

	override function memoryBarrier() finishPass();

	override function copyBuffer(from:h3d.Buffer,to:h3d.Buffer,fromVertex=0,toVertex=0,vertexCount=-1):Bool {
		if(from.format.strideBytes != to.format.strideBytes) return false;
		if(vertexCount < 0) {if(from.vertices != to.vertices)return false;vertexCount=from.vertices;}
		var stride=from.format.strideBytes;
		if(((fromVertex*stride|toVertex*stride|vertexCount*stride)&3)!=0)return false;

		if(fromVertex < 0 || toVertex < 0 || vertexCount < 0
			|| fromVertex > from.vertices - vertexCount || toVertex > to.vertices - vertexCount) return false;
		if(vertexCount == 0 || (from == to && fromVertex == toVertex)) return true;
		// WebGPU forbids copying a buffer to itself, even non-overlapping ranges.
		if(from == to) return false;
		var a:WebGPUBufferData=from.vbuf;var b:WebGPUBufferData=to.vbuf;
		if(a.transient != null || b.transient != null) return false;
		// The shadow is authoritative for 16-bit index writes that need 4-byte alignment.
		// Do not accept copies from a source whose contents we cannot track.
		if(b.shadow != null && a.shadow == null) return false;
		var active=encoder!=null;
		if(active)finishPass();else encoder=newEncoder();
		a.encoderUse = b.encoderUse = encoderEpoch;
		encoder.copyBufferToBuffer(a.buf,fromVertex*stride,b.buf,toVertex*stride,vertexCount*stride);
		if(b.shadow != null) b.shadow.blit(toVertex*stride,a.shadow,fromVertex*stride,vertexCount*stride);
		if(!active)submit();

		return true;
	}

	function bufferReadback(b:h3d.Buffer,startVertex:Int,vertexCount:Int):{staging:GPU_Buffer,offset:Int,size:Int} {
		var d:WebGPUBufferData=b.vbuf;
		if(d.transient != null) throw "WebGPU: transient geometry cannot be read back";
		var offset=startVertex*b.format.strideBytes;
		var size=vertexCount*b.format.strideBytes;
		var aligned=offset&~3;
		var length=((offset+size+3)&~3)-aligned;
		var staging=device.createBuffer({size:length,usage:(MAP_READ:GPUBufferUsageFlags)|COPY_DST});
		var active=encoder!=null;
		if(active)finishPass();else encoder=newEncoder();
		encoder.copyBufferToBuffer(d.buf,aligned,staging,0,length);
		submitEncoder();
		encoder=active?newEncoder():null;

		return {staging:staging,offset:offset-aligned,size:size};
	}

    override function copyTexture(from:h3d.mat.Texture,to:h3d.mat.Texture):Bool {
        if (from == to) return true;
        if (from.isDepth() || to.isDepth() || from.flags.has(Is3D) || to.flags.has(Is3D)
            || from.format != to.format || from.width != to.width || from.height != to.height
            || from.layerCount != to.layerCount || from.mipLevels != to.mipLevels) return false;
        from.checkAlloc();
        to.checkAlloc();
        var active = encoder != null;
        if (active) finishPass(); else encoder = newEncoder();
        for (mip in 0...from.mipLevels) {
            var w = hxd.Math.imax(1,from.width >> mip), h = hxd.Math.imax(1,from.height >> mip);
            #if js
            encoder.copyTextureToTexture({texture:from.t.tex,mipLevel:mip},{texture:to.t.tex,mipLevel:mip},{width:w,height:h,depthOrArrayLayers:from.layerCount});
            #else
            encoder.copyTextureToTexture(from.t.tex,to.t.tex,w,h,from.layerCount,mip);
            #end
        }
        to.flags.set(WasCleared);
        if (!active) submit();
        return true;
    }

	override function readBufferBytes(b:h3d.Buffer,startVertex:Int,vertexCount:Int,buf:haxe.io.Bytes,bufPos:Int) {
		#if !js
		var r=bufferReadback(b,startVertex,vertexCount);
		var bytes=haxe.io.Bytes.alloc(r.staging.size);
		if(!device.readBuffer(r.staging,bytes)){r.staging.destroy();throw "WebGPU buffer readback failed";}
		buf.blit(bufPos,bytes,r.offset,r.size);r.staging.destroy();
		#else
		throw "WebGPU browser buffer readback is asynchronous";
		#end
	}

	override function readBufferBytesAsync(b:h3d.Buffer,startVertex:Int,vertexCount:Int,buf:haxe.io.Bytes,bufPos:Int,callback:Void->Void) {
		#if js
		var r=bufferReadback(b,startVertex,vertexCount);
		r.staging.mapAsync(READ).then(_ -> {
			var bytes=haxe.io.Bytes.ofData(r.staging.getMappedRange());
			buf.blit(bufPos,bytes,r.offset,r.size);
			r.staging.unmap();r.staging.destroy();callback();
		},err -> { r.staging.destroy(); throw err; });
		#else
		readBufferBytes(b,startVertex,vertexCount,buf,bufPos);callback();
		#end
	}

	#if js
	public function capturePixelsAsync(tex:h3d.mat.Texture,layer:Int,mipLevel:Int,callback:hxd.Pixels->Void,?region:h2d.col.IBounds) {
		if(tex.isDepth() || mipLevel < 0 || mipLevel >= tex.mipLevels || layer < 0 || layer >= tex.layerCount)
			throw "WebGPU: invalid color texture readback";

		var d:WebGPUTextureData=tex.t;
		var w=Std.int(Math.max(1,tex.width>>mipLevel)), h=Std.int(Math.max(1,tex.height>>mipLevel));
		var x=0,y=0;
		if(region!=null) {
			x=Std.int(Math.max(0,region.xMin));y=Std.int(Math.max(0,region.yMin));
			w=Std.int(Math.min(w,region.xMax))-x;h=Std.int(Math.min(h,region.yMax))-y;
			if(w<=0||h<=0)throw "WebGPU: empty readback region";
		}

		var format=tex.format;
		var stride=hxd.Pixels.calcStride(w,format), row=(stride+255)&~255;
		var staging=device.createBuffer({size:row*h,usage:(MAP_READ:GPUBufferUsageFlags)|COPY_DST});
		var active=encoder!=null;
		if(active)finishPass();else encoder=newEncoder();
		encoder.copyTextureToBuffer({texture:d.tex,mipLevel:mipLevel,origin:{x:x,y:y,z:layer}},{buffer:staging,bytesPerRow:row,rowsPerImage:h},{width:w,height:h,depthOrArrayLayers:1});
		submitEncoder();
		encoder=active?newEncoder():null;
		staging.mapAsync(READ).then(_ -> {
			var bytes=haxe.io.Bytes.ofData(staging.getMappedRange());
			var p=hxd.Pixels.alloc(w,h,format);
			for(i in 0...h)p.bytes.blit(i*stride,bytes,i*row,stride);
			staging.unmap();staging.destroy();
			callback(p);
		},err -> {staging.destroy();throw err;});
	}
	#end

	#if !js
	function readTexture(tex:GPUTexture,w:Int,h:Int,format:hxd.PixelFormat,mip=0,layer=0,x=0,y=0):hxd.Pixels {
		var stride = hxd.Pixels.calcStride(w,format);
		var row = (stride+255)&~255;
		var staging = device.createBuffer({size:row*h,usage:(MAP_READ:GPUBufferUsageFlags)|COPY_DST});
		var active = encoder != null;
		if(active) finishPass(); else encoder = newEncoder();
		encoder.copyTextureToBuffer(tex,staging,w,h,row,mip,layer,x,y);
		submitEncoder();
		encoder = active ? newEncoder() : null;

		var data = haxe.io.Bytes.alloc(row*h);
		if(!device.readBuffer(staging,data)) {staging.destroy();throw "WebGPU readback failed";}
		staging.destroy();

		var pixels = hxd.Pixels.alloc(w,h,format);
		for(y in 0...h) pixels.bytes.blit(y*stride,data,y*row,stride);

		return pixels;
	}

	override function capturePixels(tex:h3d.mat.Texture,layer:Int,mipLevel:Int,?region:h2d.col.IBounds):hxd.Pixels {
		if(tex.isDepth() || mipLevel < 0 || mipLevel >= tex.mipLevels || layer < 0 || layer >= tex.layerCount)
			throw "WebGPU: invalid color texture readback";

		var d:WebGPUTextureData = tex.t;
		var w = Std.int(Math.max(1,tex.width >> mipLevel));
		var h = Std.int(Math.max(1,tex.height >> mipLevel));
		var x=0,y=0;
		if(region != null) {
			x=Std.int(Math.max(0,region.xMin));y=Std.int(Math.max(0,region.yMin));
			w=Std.int(Math.min(w,region.xMax))-x;h=Std.int(Math.min(h,region.yMax))-y;
			if(w <= 0 || h <= 0)throw "WebGPU: empty readback region";
		}

		return readTexture(d.tex,w,h,tex.format,mipLevel,layer,x,y);
	}

	override function captureRenderBuffer(pixels:hxd.Pixels) {
		if(screen == null) throw "WebGPU: no acquired render buffer";

		var p = readTexture(screen,screenWidth,screenHeight,surface.format == Bgra8unorm ? BGRA : RGBA);
		p.convert(pixels.format);
		pixels.bytes.blit(pixels.offset,p.bytes,p.offset,p.bytes.length-p.offset);
		p.dispose();
	}
	#end

	function prepareDraw(ibuf:h3d.Buffer):Bool {
		if(pass.culling == Both || zone[2] == 0 || zone[3] == 0) return false;
		if(pass.wireframe) throw "WebGPU: wireframe is not supported";
		startPass();
		var p = pipeline();
		if(boundPipeline != p) {
			renderPass.setPipeline(p);
			boundPipeline = p;
		}
		if(pass.stencil != null && boundStencil != pass.stencil.reference) {
			renderPass.setStencilReference(pass.stencil.reference);
			boundStencil = pass.stencil.reference;
		}
		if(boundZone == null || boundZone[0] != zone[0] || boundZone[1] != zone[1] || boundZone[2] != zone[2] || boundZone[3] != zone[3]) {
			renderPass.setScissorRect(zone[0],zone[1],zone[2],zone[3]);
			boundZone = zone;
		}
		#if (hl && heaps_webgpu_immediates)
		if(current.immediateData != null) renderPass.setImmediates(current.immediateData);
		#end
		bind(current.vertex,0);
		bind(current.fragment,1);
		for(i=>s in streams) {
			s.data.encoderUse = encoderEpoch;
			#if (hl && heaps_webgpu_transient_geometry)
			var slice=s.data.transient;
			if(slice != null && (!slice.uploaded || slice.frame != frameEpoch || !frameOpen))
				throw "WebGPU: transient geometry was not uploaded or is out of frame";
			#end
			if(boundVertices[i] != s.data) {
				#if (hl && heaps_webgpu_transient_geometry)
				if(slice != null) renderPass.setVertexBufferRange(i,s.buffer,slice.offset,slice.size);
				else
				#end
				renderPass.setVertexBuffer(i,s.buffer);
				boundVertices[i] = s.data;
			}
		}

		var d:WebGPUBufferData = ibuf.vbuf;
		d.encoderUse = encoderEpoch;
		var indexFormat:GPUIndexFormat = ibuf.format.strideBytes == 2 ? Uint16 : Uint32;
		if(boundIndex != d.buf || boundIndexFormat != indexFormat) {
			renderPass.setIndexBuffer(d.buf,indexFormat);
			boundIndex = d.buf;
			boundIndexFormat = indexFormat;
		}
        return true;
    }

    override function draw(ibuf:h3d.Buffer,startIndex:Int,ntriangles:Int) {
        if (!prepareDraw(ibuf)) return;
        renderPass.drawIndexed(ntriangles*3,1,startIndex,0,0);
    }

    // CPU-authored indirect commands use ordinary indexed instancing.
    // GPU-generated indirect counts are deliberately not advertised.
    override function allocInstanceBuffer(b:InstanceBuffer, bytes:haxe.io.Bytes) {
        b.cpuData = [for(i in 0...b.commandCount*5) bytes.getInt32(i*4)];
    }

    override function uploadInstanceBufferBytes(b:InstanceBuffer,startVertex:Int,vertexCount:Int,buf:haxe.io.Bytes,bufPos:Int) {
        if (b.cpuData == null) b.cpuData = [];
        for (i in 0...vertexCount*5) b.cpuData[startVertex*5+i] = buf.getInt32(bufPos+i*4);
    }

    override function disposeInstanceBuffer(b:InstanceBuffer) {
        b.cpuData = null;
        b.data = null;
    }

    override function drawInstanced(ibuf:h3d.Buffer, commands:InstanceBuffer) {
        if (!prepareDraw(ibuf)) return;
        if (commands.indexCount > 0) {
            renderPass.drawIndexed(commands.indexCount,commands.commandCount,commands.startIndex,0,0);
        } else if (commands.cpuData != null) {
            var data = commands.cpuData;
            for (i in 0...commands.commandCount) {
                var p = (commands.offset + i)*5;
                renderPass.drawIndexed(data[p],data[p+1],data[p+2],data[p+3],data[p+4]);
            }
        } else throw "WebGPU: GPU-generated indirect draws are not supported";
    }
}
#end
