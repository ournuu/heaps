package hxd.platform.webgpu;

#if (go && heaps_go_webgpu && !macro)
import hxd.Window.DisplayMode;
import hxd.Event;
import hxd.Key as K;

/** SDL3 host for the native Go renderer. Window ownership stays here. */
class GoWindow extends hxd.Window {
    public final handle:go.Pointer<GoBridge.GoWindowHandle>;
    var w:Int;
    var h:Int;
    var caption:String;
    var closed = false;
    var mx:Float = 0;
    var my:Float = 0;
    var focused = true;
    var held = new Map<Int,Bool>();
    var mode:DisplayMode = Windowed;

    public function new(title:String, width:Int, height:Int, hidden = false) {
        super();
        caption = title;
        handle = GoBridge.openWindow(title,width,height,hidden);
        refreshSize(false);
    }
    function refreshSize(notify:Bool) {
        var size = GoBridge.windowSize(handle);
        if(size[0] <= 0 || size[1] <= 0) return;
        var changed = w != size[0] || h != size[1];
        w = size[0]; h = size[1];
        if(changed && notify) onResize(null);
    }
    static function keyCode(key:Int,scan:Int):Int {
        if(key >= 97 && key <= 122) return K.A + key - 97;
        if(key >= 48 && key <= 57) return key;
        if(scan >= 58 && scan <= 69) return K.F1 + scan - 58;
        if(scan >= 104 && scan <= 115) return K.F13 + scan - 104;
        if(scan >= 89 && scan <= 97) return K.NUMPAD_1 + scan - 89;
        final special = switch(scan) {
            case 40: K.ENTER; case 41: K.ESCAPE; case 42: K.BACKSPACE; case 43: K.TAB; case 44: K.SPACE;
            case 57: K.CAPS_LOCK; case 72: K.PAUSE_BREAK; case 71: K.SCROLL_LOCK;
            case 73: K.INSERT; case 74: K.HOME; case 75: K.PGUP; case 76: K.DELETE;
            case 77: K.END; case 78: K.PGDOWN; case 79: K.RIGHT; case 80: K.LEFT; case 81: K.DOWN; case 82: K.UP;
            case 83: K.NUM_LOCK; case 84: K.NUMPAD_DIV; case 85: K.NUMPAD_MULT; case 86: K.NUMPAD_SUB;
            case 87: K.NUMPAD_ADD; case 88: K.NUMPAD_ENTER; case 98: K.NUMPAD_0; case 99: K.NUMPAD_DOT;
            case 224: K.LCTRL; case 225: K.LSHIFT; case 226: K.LALT; case 227: K.LEFT_WINDOW_KEY;
            case 228: K.RCTRL; case 229: K.RSHIFT; case 230: K.RALT; case 231: K.RIGHT_WINDOW_KEY;
            default: -1;
        };
        if(special >= 0) return special;
        return switch(key) {
            case 39: K.QWERTY_QUOTE; case 44: K.QWERTY_COMMA; case 45: K.QWERTY_MINUS;
            case 46: K.QWERTY_PERIOD; case 47: K.QWERTY_SLASH; case 59: K.QWERTY_SEMICOLON;
            case 61: K.QWERTY_EQUALS; case 91: K.QWERTY_BRACKET_LEFT;
            case 92: K.QWERTY_BACKSLASH; case 93: K.QWERTY_BRACKET_RIGHT; case 96: K.QWERTY_TILDE;
            default: scan >= 4 && scan <= 29 ? K.A + scan - 4 : -1;
        };
    }
    function emitKey(code:Int,down:Bool) {
        if(code < 0) return;
        if(down) held.set(code,true); else held.remove(code);
        var e = new Event(down ? EKeyDown : EKeyUp,mx,my);
        e.keyCode = code;
        event(e);
        if((code & (K.LOC_LEFT | K.LOC_RIGHT)) != 0) {
            var base = code & 255;
            var either = held.exists(base | K.LOC_LEFT) || held.exists(base | K.LOC_RIGHT);
            if(down || !either) {
                var generic = new Event(down ? EKeyDown : EKeyUp,mx,my);
                generic.keyCode = base;
                event(generic);
            }
        }
    }
    public function poll():Bool {
        if(closed) return false;
        while(true) {
            var ev = GoBridge.nextWindowEvent(handle);
            if(ev == null) break;
            switch(ev.kind) {
                case 0x100 | 0x210: if(onClose()) return false;
                case 0x206 | 0x207 | 0x208: refreshSize(true);
                case 0x20E: focused = true; event(new Event(EFocus,mx,my));
                case 0x20F:
                    focused = false;
                    for(k in [for(k in held.keys()) k]) emitKey(k,false);
                    event(new Event(EFocusLost,mx,my));
                case 0x20C: event(new Event(EOver,mx,my));
                case 0x20D: event(new Event(EOut,mx,my));
                case 0x300 | 0x301: emitKey(keyCode(ev.key,ev.scan),ev.kind==0x300);
                case 0x400:
                    mx=ev.x;my=ev.y;event(new Event(EMove,mx,my));
                case 0x401 | 0x402:
                    mx=ev.x;my=ev.y;
                    var e=new Event(ev.kind==0x401 ? EPush : ERelease,mx,my);
                    e.button=switch(ev.button) {case 1:0;case 2:2;case 3:1;default:ev.button-1;};
                    event(e);
                case 0x403:
                    mx=ev.x;my=ev.y;
                    var e=new Event(EWheel,mx,my);
                    e.wheelDelta=ev.wheel;event(e);
                default:
            }
        }
        return true;
    }

    public function close() {
        if(closed) return;
        closed = true;
        GoBridge.closeWindow(handle);
    }
    override function get_mouseX():Int return Std.int(mx);
    override function get_mouseY():Int return Std.int(my);
    override function get_isFocused():Bool return focused;
    override function get_width():Int return w;
    override function get_height():Int return h;
    override function get_title():String return caption;
    override function set_title(v:String):String {
        GoBridge.windowTitle(handle,v);
        return caption = v;
    }
    override public function resize(width:Int,height:Int) {
        GoBridge.windowResize(handle,width,height);
        refreshSize(true);
    }
    override function get_vsync():Bool {
        var engine=h3d.Engine.getCurrent();
        var d=engine == null ? null : Std.downcast(engine.driver,h3d.impl.WebGPUDriver);
        return d == null || d.vsync;
    }
    override function set_vsync(v:Bool):Bool {
        var engine=h3d.Engine.getCurrent();
        var d=engine == null ? null : Std.downcast(engine.driver,h3d.impl.WebGPUDriver);
        return d == null ? true : d.setVsync(v);
    }
    override function get_displayMode():DisplayMode return mode;
    override function set_displayMode(value:DisplayMode):DisplayMode {
        if(value == Fullscreen) throw "Go window: exclusive fullscreen not implemented yet";
        if(value != mode && !GoBridge.windowFullscreen(handle,value==Borderless)) throw "SDL fullscreen transition failed";
        return mode = value;
    }
}
#end
