package hxd.platform.webgpu;

#if (go && heaps_go_webgpu && !macro)
import go.Pointer;
import go.Slice;
import go.Byte;

@:go.Type({name:"Handle", instanceName:"bridge.Handle", imports:["heaps.local/bridge"]})
extern class GoHandle {}

@:go.Type({name:"Window", instanceName:"bridge.Window", imports:["heaps.local/bridge"]})
extern class GoWindowHandle {}

@:go.Type({name:"WindowEvent", instanceName:"bridge.WindowEvent", imports:["heaps.local/bridge"]})
extern class GoWindowEvent {
    @:native("Kind") var kind:Int;
    @:native("Key") var key:Int;
    @:native("Scan") var scan:Int;
    @:native("Button") var button:Int;
    @:native("X") var x:Float;
    @:native("Y") var y:Float;
    @:native("Wheel") var wheel:Float;
}

@:go.Type({name:"bridge", instanceName:"bridge.bridge", imports:["heaps.local/bridge"]})
extern class GoBridge {
    @:native("Open") public static function open(window:Pointer<GoWindowHandle>, software:Bool):Pointer<GoHandle>;
    @:native("Close") public static function close(h:Pointer<GoHandle>):Void;
    @:native("Format") public static function format(h:Pointer<GoHandle>):Int;
    @:native("Alignment") public static function alignment(h:Pointer<GoHandle>):Int;
    @:native("Backend") public static function backend(h:Pointer<GoHandle>):Int;
    @:native("Rg11b10Renderable") public static function rg11b10_renderable(h:Pointer<GoHandle>):Bool;
    @:native("Software") public static function software(h:Pointer<GoHandle>):Bool;
    @:native("Configure") public static function configure(h:Pointer<GoHandle>, width:Int, height:Int, vsync:Bool):Bool;
    @:native("Acquire") public static function acquire(h:Pointer<GoHandle>):Pointer<GoHandle>;
    @:native("Present") public static function present(h:Pointer<GoHandle>):Void;
    @:native("Poll") public static function poll(h:Pointer<GoHandle>, wait:Bool):Bool;
    @:native("Buffer") public static function buffer(h:Pointer<GoHandle>, size:Int, usage:Int, mapped:Bool):Pointer<GoHandle>;
    @:native("WriteBuffer") public static function write_buffer(h:Pointer<GoHandle>, b:Pointer<GoHandle>, offset:Int, bytes:Slice<Byte>):Void;
    @:native("MappedWrite") public static function mapped_write(h:Pointer<GoHandle>, bytes:Slice<Byte>):Void;
    @:native("Texture") public static function texture(h:Pointer<GoHandle>, format:Int, dim:Int, usage:Int, w:Int, he:Int, layers:Int, mips:Int):Pointer<GoHandle>;
    @:native("View") public static function view(h:Pointer<GoHandle>, dim:Int, aspect:Int, mip:Int, mips:Int, layer:Int, layers:Int):Pointer<GoHandle>;
    @:native("WriteTexture") public static function write_texture(h:Pointer<GoHandle>, t:Pointer<GoHandle>, bytes:Slice<Byte>, mip:Int, x:Int, y:Int, z:Int, row:Int, rows:Int, width:Int, height:Int, layers:Int):Void;
    @:native("Shader") public static function shader(h:Pointer<GoHandle>, code:Slice<Byte>):Pointer<GoHandle>;
    @:native("Sampler") public static function sampler(h:Pointer<GoHandle>, u:Int, v:Int, w:Int, mag:Int, min:Int, mip:Int, lod:Single):Pointer<GoHandle>;
    @:native("GroupLayout") public static function group_layout(h:Pointer<GoHandle>, data:Slice<Int>):Pointer<GoHandle>;
    @:native("PipelineLayout") public static function pipeline_layout(h:Pointer<GoHandle>, arr:Slice<Pointer<GoHandle>>):Pointer<GoHandle>;
    @:native("Group") public static function group(h:Pointer<GoHandle>, layout:Pointer<GoHandle>, arr:Slice<Pointer<GoHandle>>, data:Slice<Int>):Pointer<GoHandle>;
    @:native("RenderPipeline") public static function render_pipeline(h:Pointer<GoHandle>, layout:Pointer<GoHandle>, vs:Pointer<GoHandle>, fs:Pointer<GoHandle>, vertices:Slice<Int>, colors:Slice<Int>, settings:Slice<Int>, slope:Single):Pointer<GoHandle>;
    @:native("Encoder") public static function encoder(h:Pointer<GoHandle>):Pointer<GoHandle>;
    @:native("RenderPass") public static function render_pass(h:Pointer<GoHandle>, views:Slice<Pointer<GoHandle>>, ops:Slice<Int>, vals:Slice<Single>, depth:Pointer<GoHandle>, ds:Slice<Int>, clearDepth:Single):Pointer<GoHandle>;
    @:native("SetPipeline") public static function set_pipeline(h:Pointer<GoHandle>, p:Pointer<GoHandle>):Void;
    @:native("SetGroup") public static function set_group(h:Pointer<GoHandle>, slot:Int, g:Pointer<GoHandle>, offsets:Slice<Int>):Void;
    @:native("Vertex") public static function vertex(h:Pointer<GoHandle>, slot:Int, b:Pointer<GoHandle>):Void;
    @:native("Index") public static function index(h:Pointer<GoHandle>, b:Pointer<GoHandle>, fmt:Int):Void;
    @:native("Scissor") public static function scissor(h:Pointer<GoHandle>, x:Int, y:Int, w:Int, he:Int):Void;
    @:native("Draw") public static function draw(h:Pointer<GoHandle>, count:Int, instances:Int, start:Int, base:Int, first:Int):Void;
    @:native("EndPass") public static function end_pass(h:Pointer<GoHandle>):Void;
    @:native("CopyBuffer") public static function copy_buffer(h:Pointer<GoHandle>, a:Pointer<GoHandle>, aoff:Int, b:Pointer<GoHandle>, boff:Int, size:Int):Void;
    @:native("Finish") public static function finish(dev:Pointer<GoHandle>, h:Pointer<GoHandle>):Pointer<GoHandle>;
    @:native("Submit") public static function submit(h:Pointer<GoHandle>, a:Slice<Pointer<GoHandle>>):Void;
    @:native("CopyTexture") public static function copy_texture(h:Pointer<GoHandle>, a:Pointer<GoHandle>, b:Pointer<GoHandle>, width:Int, height:Int, layers:Int, mip:Int):Void;
    @:native("CopyTextureBuffer") public static function copy_texture_buffer(h:Pointer<GoHandle>, t:Pointer<GoHandle>, b:Pointer<GoHandle>, width:Int, height:Int, row:Int, mip:Int, layer:Int, x:Int, y:Int):Void;
    @:native("ReadBuffer") public static function read_buffer(h:Pointer<GoHandle>, b:Pointer<GoHandle>, bytes:Slice<Byte>):Bool;
    @:native("StencilReference") public static function stencil_reference(h:Pointer<GoHandle>, reference:Int):Void;
    @:native("ComputePipeline") public static function compute_pipeline(h:Pointer<GoHandle>, layout:Pointer<GoHandle>, shader:Pointer<GoHandle>):Pointer<GoHandle>;
    @:native("ComputePass") public static function compute_pass(h:Pointer<GoHandle>):Pointer<GoHandle>;
    @:native("ComputeSetPipeline") public static function compute_set_pipeline(h:Pointer<GoHandle>, p:Pointer<GoHandle>):Void;
    @:native("ComputeSetGroup") public static function compute_set_group(h:Pointer<GoHandle>, slot:Int, g:Pointer<GoHandle>, offsets:Slice<Int>):Void;
    @:native("Dispatch") public static function dispatch(h:Pointer<GoHandle>, x:Int, y:Int, z:Int):Void;
    @:native("EndCompute") public static function end_compute(h:Pointer<GoHandle>):Void;
    @:native("OpenWindow") public static function openWindow(title:String, width:Int, height:Int, hidden:Bool):Pointer<GoWindowHandle>;
    @:native("CloseWindow") public static function closeWindow(window:Pointer<GoWindowHandle>):Void;
    @:native("WindowSize") public static function windowSize(window:Pointer<GoWindowHandle>):Slice<Int>;
    @:native("WindowResize") public static function windowResize(window:Pointer<GoWindowHandle>, width:Int, height:Int):Void;
    @:native("WindowTitle") public static function windowTitle(window:Pointer<GoWindowHandle>, title:String):Void;
    @:native("NextWindowEvent") public static function nextWindowEvent(window:Pointer<GoWindowHandle>):Pointer<GoWindowEvent>;
    @:native("WindowFullscreen") public static function windowFullscreen(window:Pointer<GoWindowHandle>,enabled:Bool):Bool;
    @:native("WindowPoll") public static function windowPoll(window:Pointer<GoWindowHandle>):Int;
}
#end
