// Adapted from Bael under MIT; see native/webgpu/licenses/Bael-MIT.
package hxd.platform.webgpu;

#if (hl || (go && heaps_go_webgpu))
import hxd.platform.webgpu.WebGpuApi;
import haxe.io.Bytes;
#if hl
import hl.NativeArray;
typedef NativeWindow = sdl.Window;

typedef NativeHandle = hl.Abstract<"heaps_webgpu_handle">;

private class Native {
	@:hlNative("heaps_webgpu", "open") public static function open(window:sdl.Window.WinPtr, software:Bool):NativeHandle {
		return cast null;
	}

	#if heaps_webgpu_timestamps
	@:hlNative("heaps_webgpu", "open_profile") public static function open_profile(window:sdl.Window.WinPtr,software:Bool):NativeHandle return null;
	@:hlNative("heaps_webgpu", "timestamp_caps") public static function timestamp_caps(h:NativeHandle):Int return 0;
	@:hlNative("heaps_webgpu", "timestamp_page") public static function timestamp_page(h:NativeHandle,capacity:Int):NativeHandle return null;
	@:hlNative("heaps_webgpu", "timestamp_write") public static function timestamp_write(cmd:NativeHandle,page:NativeHandle,slot:Int,inPass:Bool):Void {}
	@:hlNative("heaps_webgpu", "timestamp_resolve") public static function timestamp_resolve(page:NativeHandle,enc:NativeHandle,count:Int):Void {}
	@:hlNative("heaps_webgpu", "timestamp_map") public static function timestamp_map(page:NativeHandle):Void {}
	@:hlNative("heaps_webgpu", "timestamp_status") public static function timestamp_status(page:NativeHandle):Int return 0;
	@:hlNative("heaps_webgpu", "timestamp_read") public static function timestamp_read(page:NativeHandle,data:hl.Bytes,count:Int):Bool return false;
	@:hlNative("heaps_webgpu", "timestamp_events") public static function timestamp_events(h:NativeHandle,wait:Bool):Void {}
	#end
	@:hlNative("heaps_webgpu", "close") public static function close(h:NativeHandle):Void {}

	@:hlNative("heaps_webgpu", "format") public static function format(h:NativeHandle):Int {
		return cast null;
	}

	@:hlNative("heaps_webgpu", "alignment") public static function alignment(h:NativeHandle):Int {
		return cast null;
	}

	#if heaps_webgpu_immediates
	@:hlNative("heaps_webgpu", "immediate_limit") public static function immediate_limit(h:NativeHandle):Int return 0;
	@:hlNative("heaps_webgpu", "immediate_pipeline_layout") public static function immediate_pipeline_layout(h:NativeHandle, arr:NativeArray<NativeHandle>, size:Int):NativeHandle return null;
	@:hlNative("heaps_webgpu", "set_immediates") public static function set_immediates(h:NativeHandle, bytes:hl.Bytes, size:Int):Void {}
	#end
	@:hlNative("heaps_webgpu", "backend") public static function backend(h:NativeHandle):Int return 0;

	@:hlNative("heaps_webgpu", "rg11b10_renderable") public static function rg11b10_renderable(h:NativeHandle):Bool return false;

	@:hlNative("heaps_webgpu", "software") public static function software(h:NativeHandle):Bool {
		return cast null;
	}

	@:hlNative("heaps_webgpu", "configure") public static function configure(h:NativeHandle, width:Int, height:Int, vsync:Bool):Bool return true;

	@:hlNative("heaps_webgpu", "acquire") public static function acquire(h:NativeHandle):NativeHandle {
		return cast null;
	}

	@:hlNative("heaps_webgpu", "present") public static function present(h:NativeHandle):Void {}

	#if heaps_webgpu_submission_tracking
	@:hlNative("heaps_webgpu", "poll_submissions") public static function poll_submissions(h:NativeHandle,wait:Bool):Void {}
	@:hlNative("heaps_webgpu", "track_submission") public static function track_submission(h:NativeHandle):NativeHandle return null;
	@:hlNative("heaps_webgpu", "submission_status") public static function submission_status(h:NativeHandle):Int return 0;
	#end
	@:hlNative("heaps_webgpu", "poll") public static function poll(h:NativeHandle, wait:Bool):Bool {
		return cast null;
	}

	@:hlNative("heaps_webgpu", "buffer") public static function buffer(h:NativeHandle, size:Int, usage:Int, mapped:Bool):NativeHandle {
		return cast null;
	}

	@:hlNative("heaps_webgpu", "write_buffer") public static function write_buffer(h:NativeHandle, b:NativeHandle, offset:Int, bytes:hl.Bytes, size:Int):Void {}

	#if heaps_webgpu_upload_range
	@:hlNative("heaps_webgpu", "write_buffer_range") public static function write_buffer_range(h:NativeHandle, b:NativeHandle, offset:Int, bytes:hl.Bytes, source:Int, size:Int):Void {}
	#end
	@:hlNative("heaps_webgpu", "mapped_write") public static function mapped_write(h:NativeHandle, bytes:hl.Bytes, size:Int):Void {}

	@:hlNative("heaps_webgpu", "texture") public static function texture(h:NativeHandle, format:Int, dim:Int, usage:Int, w:Int, he:Int, layers:Int, mips:Int):NativeHandle {
		return cast null;
	}

	@:hlNative("heaps_webgpu", "view") public static function view(h:NativeHandle, dim:Int, aspect:Int, mip:Int, mips:Int, layer:Int, layers:Int):NativeHandle {
		return cast null;
	}

	@:hlNative("heaps_webgpu", "write_texture") public static function write_texture(h:NativeHandle, t:NativeHandle, bytes:hl.Bytes, size:Int, mip:Int, x:Int, y:Int, z:Int, row:Int, rows:Int, width:Int, height:Int, layers:Int):Void {}

	@:hlNative("heaps_webgpu", "shader") public static function shader(h:NativeHandle, code:hl.Bytes, size:Int):NativeHandle {
		return cast null;
	}

	@:hlNative("heaps_webgpu", "sampler") public static function sampler(h:NativeHandle, u:Int, v:Int, w:Int, mag:Int, min:Int, mip:Int, lod:Single):NativeHandle {
		return cast null;
	}

	@:hlNative("heaps_webgpu", "group_layout") public static function group_layout(h:NativeHandle, data:NativeArray<Int>):NativeHandle {
		return cast null;
	}

	@:hlNative("heaps_webgpu", "pipeline_layout") public static function pipeline_layout(h:NativeHandle, arr:NativeArray<NativeHandle>):NativeHandle {
		return cast null;
	}

	@:hlNative("heaps_webgpu", "group") public static function group(h:NativeHandle, layout:NativeHandle, arr:NativeArray<NativeHandle>, data:NativeArray<Int>):NativeHandle {
		return cast null;
	}

	@:hlNative("heaps_webgpu", "render_pipeline") public static function render_pipeline(h:NativeHandle, layout:NativeHandle, vs:NativeHandle, fs:NativeHandle, vertices:NativeArray<Int>, colors:NativeArray<Int>, settings:NativeArray<Int>,
			slope:Single):NativeHandle {
		return cast null;
	}

	@:hlNative("heaps_webgpu", "encoder") public static function encoder(h:NativeHandle):NativeHandle {
		return cast null;
	}

	@:hlNative("heaps_webgpu", "render_pass") public static function render_pass(h:NativeHandle, views:NativeArray<NativeHandle>, ops:NativeArray<Int>, vals:NativeArray<Single>, depth:NativeHandle, ds:NativeArray<Int>,
			clearDepth:Single):NativeHandle {
		return cast null;
	}

	@:hlNative("heaps_webgpu", "set_pipeline") public static function set_pipeline(h:NativeHandle, p:NativeHandle):Void {}

	@:hlNative("heaps_webgpu", "set_group") public static function set_group(h:NativeHandle, slot:Int, g:NativeHandle, offsets:NativeArray<Int>):Void {}

	@:hlNative("heaps_webgpu", "vertex") public static function vertex(h:NativeHandle, slot:Int, b:NativeHandle):Void {}

	#if heaps_webgpu_transient_geometry
	@:hlNative("heaps_webgpu","vertex_range") public static function vertex_range(h:NativeHandle,slot:Int,b:NativeHandle,offset:Int,size:Int):Void {}
	#end
	@:hlNative("heaps_webgpu", "index") public static function index(h:NativeHandle, b:NativeHandle, fmt:Int):Void {}

	@:hlNative("heaps_webgpu", "scissor") public static function scissor(h:NativeHandle, x:Int, y:Int, w:Int, he:Int):Void {}

	@:hlNative("heaps_webgpu", "draw") public static function draw(h:NativeHandle, count:Int, instances:Int, start:Int, base:Int, first:Int):Void {}

	@:hlNative("heaps_webgpu", "end_pass") public static function end_pass(h:NativeHandle):Void {}

	@:hlNative("heaps_webgpu", "copy_buffer") public static function copy_buffer(h:NativeHandle, a:NativeHandle, aoff:Int, b:NativeHandle, boff:Int, size:Int):Void {}

	@:hlNative("heaps_webgpu", "finish") public static function finish(dev:NativeHandle, h:NativeHandle):NativeHandle {
		return cast null;
	}

	@:hlNative("heaps_webgpu", "submit") public static function submit(h:NativeHandle, a:NativeArray<NativeHandle>):Void {}

    @:hlNative("heaps_webgpu", "copy_texture") public static function copy_texture(h:NativeHandle, a:NativeHandle, b:NativeHandle, width:Int, height:Int, layers:Int, mip:Int):Void {}
	@:hlNative("heaps_webgpu", "copy_texture_buffer") public static function copy_texture_buffer(h:NativeHandle, t:NativeHandle, b:NativeHandle, width:Int, height:Int, row:Int, mip:Int, layer:Int, x:Int, y:Int):Void {}

	@:hlNative("heaps_webgpu", "read_buffer") public static function read_buffer(h:NativeHandle, b:NativeHandle, bytes:hl.Bytes, size:Int):Bool {
		return false;
	}

	@:hlNative("heaps_webgpu", "stencil_reference") public static function stencil_reference(h:NativeHandle, reference:Int):Void {}

	@:hlNative("heaps_webgpu", "compute_pipeline") public static function compute_pipeline(h:NativeHandle, layout:NativeHandle, shader:NativeHandle):NativeHandle {
		return null;
	}

	@:hlNative("heaps_webgpu", "compute_pass") public static function compute_pass(h:NativeHandle):NativeHandle {
		return null;
	}

	@:hlNative("heaps_webgpu", "compute_set_pipeline") public static function compute_set_pipeline(h:NativeHandle, p:NativeHandle):Void {}

	@:hlNative("heaps_webgpu", "compute_set_group") public static function compute_set_group(h:NativeHandle, slot:Int, g:NativeHandle, offsets:NativeArray<Int>):Void {}

	@:hlNative("heaps_webgpu", "dispatch") public static function dispatch(h:NativeHandle, x:Int, y:Int, z:Int):Void {}

	@:hlNative("heaps_webgpu", "end_compute") public static function end_compute(h:NativeHandle):Void {}
}

#else
import hxd.platform.webgpu.GoBridge as Native;
typedef NativeHandle = go.Pointer<hxd.platform.webgpu.GoBridge.GoHandle>;
typedef NativeWindow = hxd.platform.webgpu.GoWindow;
#end

@:allow(hxd.platform.webgpu)
class Handle {
	public final raw:NativeHandle;

	public function new(raw)
		this.raw = raw;

	public function destroy()
		Native.close(raw);
}

class Buffer extends Handle {
	public final size:Int;

	public function new(raw, size) {
		super(raw);
		this.size = size;
	}

	public function writeMapped(data:Bytes)
		Native.mapped_write(raw, rawBytes(data) #if hl, data.length #end);
}

class Texture extends Handle {
	public function createView(?d:GPUTextureViewDescriptor):GPUTextureView {
		if (d == null)
			d = {};

		return new Handle(Native.view(raw, NativeEnums.get("TextureViewDimension", d.dimension), NativeEnums.get("TextureAspect", d.aspect), d.baseMipLevel ?? 0, d.mipLevelCount ?? -1, d.baseArrayLayer ?? 0, d.arrayLayerCount ?? -1));
	}
}

// HashLink Bytes.getData() constructs a fresh BytesData wrapper. Native calls
// only borrow the payload synchronously, so use the same underlying bytes.
private inline function rawBytes(bytes:Bytes) {
	return #if hl @:privateAccess bytes.b #else bytes.getData() #end;
}
private function ints(a:Array<Int>):#if hl NativeArray<Int> #else go.Slice<Int> #end {
    #if hl
	var out = new NativeArray<Int>(a.length);
	for (i in 0...a.length)
		out[i] = a[i];

	return out;
    #else
    return a;
    #end
}

private function handles(a:Array<NativeHandle>):#if hl NativeArray<NativeHandle> #else go.Slice<NativeHandle> #end {
    #if hl
	var out = new NativeArray<NativeHandle>(a.length);
	for (i in 0...a.length)
		out[i] = a[i];

	return out;
    #else
    return a;
    #end
}

private function floats(a:Array<Single>):#if hl NativeArray<Single> #else go.Slice<Single> #end {
    #if hl
	var out = new NativeArray<Single>(a.length);
	for (i in 0...a.length)
		out[i] = a[i];

	return out;
    #else
    return a;
    #end
}

#if (hl && heaps_webgpu_submission_tracking)
class Submission extends Handle {
	public function status():Int return Native.submission_status(raw);
}
#end
#if (hl && heaps_webgpu_timestamps)
class TimestampPage extends Handle {
	public function write(command:Handle,index:Int,inPass:Bool) Native.timestamp_write(command.raw,raw,index,inPass);
	public function resolve(encoder:Encoder,count:Int) Native.timestamp_resolve(raw,encoder.raw,count);
	public function map() Native.timestamp_map(raw);
	public function status():Int return Native.timestamp_status(raw);
	public function read(output:Bytes,count:Int):Bool return Native.timestamp_read(raw,rawBytes(output),count);
}
#end
class Device extends Handle {
	#if (hl && heaps_webgpu_timestamps)
	public final timestampCaps:Int;
	public function timestampPage(capacity:Int):TimestampPage return new TimestampPage(Native.timestamp_page(raw,capacity));
	public function timestampEvents(wait:Bool) Native.timestamp_events(raw,wait);
	#end
	#if (hl && heaps_webgpu_submission_tracking)
	public function pollSubmissions(wait:Bool) Native.poll_submissions(raw,wait);
	public function trackSubmission():Submission return new Submission(Native.track_submission(raw));
	#end
	public final queue:Queue;
	public final alignment:Int;
	#if (hl && heaps_webgpu_immediates)
	public final immediateLimit:Int;
	#end
	public final software:Bool;
	public final rg11b10Renderable:Bool;
	public final backend:String;
	public final format:GPUTextureFormat;
	public var headless(default, null):Bool;

	var window:NativeWindow;
	var headlessTexture:Texture;

	public function new(raw) {
		super(raw);
		queue = new Queue(this);
		alignment = Native.alignment(raw);
		#if (hl && heaps_webgpu_timestamps)
		timestampCaps = Native.timestamp_caps(raw);
		#end
		#if (hl && heaps_webgpu_immediates)
		immediateLimit = Native.immediate_limit(raw);
		#end
		software = Native.software(raw);
		rg11b10Renderable = Native.rg11b10_renderable(raw);
		backend = switch(Native.backend(raw)) { case 3: "D3D11"; case 4: "D3D12"; case 5: "Metal"; case 6: "Vulkan"; case 7: "OpenGL"; case 8: "OpenGLES"; default: "unknown"; };
		format = cast NativeEnums.textureFormatName(Native.format(raw));
	}

	public static function open(?window:NativeWindow, software = false):Device {
		#if (hl && heaps_webgpu_timestamps)
		var d = new Device(Native.open_profile(window == null ? null : @:privateAccess window.win,software));
		#else
		var d = new Device(Native.open(window == null ? null : #if hl @:privateAccess window.win #else window.handle #end, software));
		#end
		d.window = window;
		d.headless = window == null;

		return d;
	}

	public function configure(width:Int, height:Int, vsync = true):Bool {
		if (headless) {
			if (headlessTexture != null)
				headlessTexture.destroy();
			headlessTexture = createTexture({size: {width: width, height: height}, format: format, usage: (RENDER_ATTACHMENT : GPUTextureUsageFlags) | COPY_SRC});
			return false;
		} else
			return Native.configure(raw, width, height, vsync);
	}

	public function acquire():Null<Texture> {
		if (headless)
			return headlessTexture;
		var t = Native.acquire(raw);
		return t == null ? null : new Texture(t);
	}

	public function present() {
		if (!headless)
			Native.present(raw);
	}

	override function destroy() {
		if (headlessTexture != null) {
			headlessTexture.destroy();
			headlessTexture = null;
		}
		super.destroy();
		window = null;
	}

	public function poll(wait = false):Bool
		return Native.poll(raw, wait);

	public function readBuffer(buffer:Buffer, bytes:Bytes):Bool
		return Native.read_buffer(raw, buffer.raw, rawBytes(bytes) #if hl, bytes.length #end);

	public function createBuffer(d:GPUBufferDescriptor):Buffer
		return new Buffer(Native.buffer(raw, d.size, d.usage.toInt(), d.mappedAtCreation == true), d.size);

	public function createTexture(d:GPUTextureDescriptor):Texture {
		var size:#if hl Dynamic #else GPUExtent3D #end = cast d.size;

		return new Texture(Native.texture(raw, NativeEnums.get("TextureFormat", d.format), NativeEnums.get("TextureDimension", d.dimension ?? D2), d.usage.toInt(), size.width, size.height ?? 1, size.depthOrArrayLayers ?? 1, d.mipLevelCount ?? 1));
	}

	public function createShaderModule(d:GPUShaderModuleDescriptor):Handle {
		var bytes = Bytes.ofString(d.code);

		return new Handle(Native.shader(raw, rawBytes(bytes) #if hl, bytes.length #end));
	}

	public function createSampler(?d:GPUSamplerDescriptor):Handle {
		if (d == null)
			d = {};

		return new Handle(Native.sampler(raw, NativeEnums.get("AddressMode", d.addressModeU ?? Clamp_to_edge), NativeEnums.get("AddressMode", d.addressModeV ?? Clamp_to_edge), NativeEnums.get("AddressMode", d.addressModeW ?? Clamp_to_edge),
			NativeEnums.get("FilterMode", d.magFilter ?? Nearest), NativeEnums.get("FilterMode", d.minFilter ?? Nearest), NativeEnums.get("MipmapFilterMode", d.mipmapFilter ?? Nearest), d.lodMinClamp ?? 0));
	}

	public function createBindGroupLayout(d:GPUBindGroupLayoutDescriptor):Handle {
		var data:Array<Int> = [];
		for (e in d.entries) {
			var a = [e.binding, e.visibility.toInt()];
			if (e.buffer != null)
				a = a.concat([
					0,
					NativeEnums.get("BufferBindingType", e.buffer.type ?? Uniform),
					e.buffer.hasDynamicOffset == true ? 1 : 0,
					e.buffer.minBindingSize ?? 0,
					0
				]);
			else if (e.texture != null)
				a = a.concat([
					1,
					NativeEnums.get("TextureSampleType", e.texture.sampleType ?? Float),
					NativeEnums.get("TextureViewDimension", e.texture.viewDimension ?? D2),
					0,
					0
				]);
			else if (e.sampler != null)
				a = a.concat([2, NativeEnums.get("SamplerBindingType", e.sampler.type ?? Filtering), 0, 0, 0]);
			else
				throw "Unsupported WebGPU bind group layout";
			data = data.concat(a);
		}

		return new Handle(Native.group_layout(raw, ints(data)));
	}

	public function createPipelineLayout(d:GPUPipelineLayoutDescriptor):Handle
		return new Handle(Native.pipeline_layout(raw, handles([for (l in d.bindGroupLayouts) l.raw])));

	#if (hl && heaps_webgpu_immediates)
	public function createImmediatePipelineLayout(d:GPUPipelineLayoutDescriptor, size:Int):Handle
		return new Handle(Native.immediate_pipeline_layout(raw, handles([for(l in d.bindGroupLayouts) l.raw]),size));
	#end

	public function createBindGroup(d:GPUBindGroupDescriptor):Handle {
		var refs:Array<NativeHandle> = [];
		var data:Array<Int> = [];
		for (e in d.entries) {
			var resource:Dynamic = e.resource;
			if (Std.isOfType(resource, Handle)) {
				refs.push(cast(resource, Handle).raw);
				data = data.concat([e.binding, 0, -1]);
			} else {
				var b:GPUBufferBinding = cast resource;
				refs.push(b.buffer.raw);
				data = data.concat([e.binding, b.offset ?? 0, b.size ?? -1]);
			}
		}

		return new Handle(Native.group(raw, d.layout.raw, handles(refs), ints(data)));
	}

	public function createRenderPipeline(d:GPURenderPipelineDescriptor):Handle {
		var v:Array<Int> = [];
		for (i => b in d.vertex.buffers)
			for (a in b.attributes)
				v = v.concat([
					i,
					a.shaderLocation,
					a.offset,
					NativeEnums.get("VertexFormat", a.format),
					b.arrayStride
				]);

		var colors:Array<Int> = [];
		for (c in d.fragment.targets) {
			var blend = c.blend;
			if (blend == null) {
				colors = colors.concat([NativeEnums.get("TextureFormat", c.format), c.writeMask ?? 15, 0, 0, 0, 0, 0, 0]);
				continue;
			}
			colors = colors.concat([
				NativeEnums.get("TextureFormat", c.format),
				c.writeMask ?? 15,
				NativeEnums.get("BlendOperation", blend.color.operation ?? Add),
				NativeEnums.get("BlendFactor", blend.color.srcFactor ?? One),
				NativeEnums.get("BlendFactor", blend.color.dstFactor ?? Zero),
				NativeEnums.get("BlendOperation", blend.alpha.operation ?? Add),
				NativeEnums.get("BlendFactor", blend.alpha.srcFactor ?? One),
				NativeEnums.get("BlendFactor", blend.alpha.dstFactor ?? Zero)
			]);
		}

		var ds = d.depthStencil;
		var settings = [
			NativeEnums.get("PrimitiveTopology", d.primitive.topology ?? Triangle_list),
			NativeEnums.get("FrontFace", d.primitive.frontFace ?? CCW),
			NativeEnums.get("CullMode", d.primitive.cullMode ?? None),
			ds == null ? 0 : NativeEnums.get("TextureFormat", ds.format),
			ds != null && ds.depthWriteEnabled ? 1 : 0,
			ds == null ? 0 : NativeEnums.get("CompareFunction", ds.depthCompare),
			ds == null ? 0 : Std.int(ds.depthBias ?? 0)
		];
		var front = ds == null ? null : ds.stencilFront;
		var back = ds == null ? null : ds.stencilBack;
		settings = settings.concat([
			ds == null ? 0 : ds.stencilReadMask ?? 255,
			ds == null ? 0 : ds.stencilWriteMask ?? 255
		]);
		for (st in [front, back]) {
			settings = settings.concat([
				NativeEnums.get("CompareFunction", st == null ? Always : st.compare ?? Always),
				NativeEnums.get("StencilOperation", st == null ? Keep : st.failOp ?? Keep),
				NativeEnums.get("StencilOperation", st == null ? Keep : st.depthFailOp ?? Keep),
				NativeEnums.get("StencilOperation", st == null ? Keep : st.passOp ?? Keep)
			]);
		}

		return new Handle(Native.render_pipeline(raw, cast(d.layout, Handle).raw, d.vertex.module.raw, d.fragment.module.raw, ints(v), ints(colors), ints(settings), ds == null ? 0 : ds.depthBiasSlopeScale ?? 0));
	}

	public function createComputePipeline(d:GPUComputePipelineDescriptor):Handle
		return new Handle(Native.compute_pipeline(raw, cast(d.layout, Handle).raw, d.compute.module.raw));

	public function createCommandEncoder():Encoder
		return new Encoder(this, Native.encoder(raw));
}

class Queue {
	final device:Device;

	public function new(device)
		this.device = device;

	public function writeBuffer(b:Buffer, offset:Int, bytes:Bytes)
		Native.write_buffer(device.raw, b.raw, offset, rawBytes(bytes) #if hl, bytes.length #end);

	public function writeBufferRange(b:Buffer, offset:Int, bytes:Bytes, src:Int, size:Int) {
		#if (hl && heaps_webgpu_upload_range)
		Native.write_buffer_range(device.raw,b.raw,offset,rawBytes(bytes),src,size);
		#else
		writeBuffer(b,offset,bytes.sub(src,size));
		#end
	}

	public function writeTexture(d:GPUImageCopyTexture, bytes:Bytes, layout:GPUImageDataLayout, extent:GPUExtent3D) {
		var dest:#if hl Dynamic #else GPUOrigin3D #end = d.origin;
		var size:#if hl Dynamic #else GPUExtent3D #end = extent;
		var offset = layout.offset ?? 0;
		var data = bytes.sub(offset, bytes.length - offset);
		Native.write_texture(device.raw, d.texture.raw, rawBytes(data) #if hl, data.length #end, d.mipLevel ?? 0, dest == null ? 0 : dest.x ?? 0, dest == null ? 0 : dest.y ?? 0, dest == null ? 0 : dest.z ?? 0, layout.bytesPerRow,
			layout.rowsPerImage ?? size.height, size.width, size.height ?? 1, size.depthOrArrayLayers ?? 1);
	}

	public function submit(list:Array<GPUCommandBuffer>)
		Native.submit(device.raw, handles([for (b in list) b.raw]));
}

class Encoder extends Handle {
	final device:Device;

	public function new(device, raw) {
		super(raw);
		this.device = device;
	}

	public function beginComputePass():ComputePass
		return new ComputePass(Native.compute_pass(raw));

	public function beginRenderPass(d:GPURenderPassDescriptor):RenderPass {
		var views:Array<NativeHandle> = [];
		var ops:Array<Int> = [];
		var vals:Array<Single> = [];
		for (a in d.colorAttachments) {
			views.push(a.view.raw);
			ops.push(NativeEnums.get("LoadOp", a.loadOp));
			ops.push(NativeEnums.get("StoreOp", a.storeOp));

			var c = a.clearValue;
			vals = vals.concat(c == null ? [0, 0, 0, 0] : [c.r, c.g, c.b, c.a]);
		}

		var ds = d.depthStencilAttachment;
		var dops = ds == null ? [0, 0, 0, 0, 0, 0, 0] : [
			NativeEnums.get("LoadOp", ds.depthLoadOp),
			NativeEnums.get("StoreOp", ds.depthStoreOp),
			ds.depthReadOnly == true ? 1 : 0,
			NativeEnums.get("LoadOp", ds.stencilLoadOp),
			NativeEnums.get("StoreOp", ds.stencilStoreOp),
			ds.stencilReadOnly == true ? 1 : 0,
			ds.stencilClearValue ?? 0
		];

		return new RenderPass(Native.render_pass(raw, handles(views), ints(ops), floats(vals), ds == null ? null : ds.view.raw, ints(dops), ds == null ? 1 : ds.depthClearValue ?? 1));
	}

	public function copyBufferToBuffer(a:Buffer, aoff:Int, b:Buffer, boff:Int, size:Int)
		Native.copy_buffer(raw, a.raw, aoff, b.raw, boff, size);

    public function copyTextureToTexture(a:Texture,b:Texture,w:Int,h:Int,layers:Int,mip:Int)
        Native.copy_texture(raw,a.raw,b.raw,w,h,layers,mip);

	public function copyTextureToBuffer(texture:Texture, buffer:Buffer, width:Int, height:Int, row:Int, mip = 0, layer = 0, x = 0, y = 0)
		Native.copy_texture_buffer(raw, texture.raw, buffer.raw, width, height, row, mip, layer, x, y);

	public function finish():Handle
		return new Handle(Native.finish(device.raw, raw));
}

class RenderPass extends Handle {
	#if (hl && heaps_webgpu_immediates)
	public function setImmediates(data:Bytes)
		Native.set_immediates(raw,rawBytes(data),data.length);
	#end
	public function setPipeline(p:Handle)
		Native.set_pipeline(raw, p.raw);

	#if hl
	// Consumed synchronously by the native encoder; no GPU lifetime dependency.
	var offsetArrays:Array<NativeArray<Int>> = [];
	public function setBindGroup(slot:Int, g:Handle, offsets:Array<Int>) {
		var n = offsets.length;
		var scratch = offsetArrays[n];
		if(scratch == null) {scratch = new NativeArray<Int>(n);offsetArrays[n] = scratch;}
		for(i in 0...n) scratch[i] = offsets[i];
		Native.set_group(raw,slot,g.raw,scratch);
	}
	#else
	public function setBindGroup(slot:Int, g:Handle, offsets:Array<Int>)
		Native.set_group(raw, slot, g.raw, ints(offsets));
	#end

	public function setVertexBuffer(slot:Int, b:Buffer)
		Native.vertex(raw, slot, b.raw);

	#if (hl && heaps_webgpu_transient_geometry)
	public function setVertexBufferRange(slot:Int,b:Buffer,offset:Int,size:Int)
		Native.vertex_range(raw,slot,b.raw,offset,size);
	#end

	public function setIndexBuffer(b:Buffer, fmt:GPUIndexFormat)
		Native.index(raw, b.raw, NativeEnums.get("IndexFormat", fmt));

	public function setStencilReference(reference:Int)
		Native.stencil_reference(raw, reference);

	public function setScissorRect(x:Int, y:Int, w:Int, h:Int)
		Native.scissor(raw, x, y, w, h);

	public function drawIndexed(count:Int, instances:Int, start:Int, base:Int, first:Int)
		Native.draw(raw, count, instances, start, base, first);

	public function end()
		Native.end_pass(raw);
}

class ComputePass extends Handle {
	public function setPipeline(p:Handle)
		Native.compute_set_pipeline(raw, p.raw);

	public function setBindGroup(slot:Int, g:Handle, offsets:Array<Int>)
		Native.compute_set_group(raw, slot, g.raw, ints(offsets));

	public function dispatchWorkgroups(x:Int, y:Int, z:Int)
		Native.dispatch(raw, x, y, z);

	public function end()
		Native.end_compute(raw);
}
#end
