package hxd.platform.webgpu;

#if (hl && hlsdl)
@:access(sdl.Window)
class SdlWindow {
    @:hlNative("heaps_webgpu", "window_create")
    static function windowCreate(width:Int, height:Int, fixed:Bool, hidden:Bool):sdl.Window.WinPtr return null;

    public static function create(title:String, width:Int, height:Int, fixed:Bool, hidden:Bool):sdl.Window {
        var w = Type.createEmptyInstance(sdl.Window);
        w.win = windowCreate(width, height, fixed, hidden);
        if (w.win == null) throw "Could not create WebGPU window";
        w.title = title;
        w.visible = !hidden;
        sdl.Window.windows.push(w);
        return w;
    }
}
#end
