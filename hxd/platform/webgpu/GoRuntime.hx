package hxd.platform.webgpu;

#if (go && heaps_go_webgpu && !macro)
/** Native frame scheduling on the Haxe main event loop (SDL/Metal thread). */
class GoRuntime {
    static var timer:haxe.Timer;
    static var window:GoWindow;
    static var stopping = false;
    #if heaps_go_smoke
    static var frameCount = 0;
    static var smokeFrames = Std.parseInt(Sys.getEnv("HEAPS_GO_SMOKE_FRAMES"));
    #end

    public static function start(init:Void->Void) {
        if(window != null) throw "Go runtime already started";
        stopping = false;
        window = hxd.System.createWindow();
        @:privateAccess hxd.Window.inst = window;
        if(!window.poll()) { stop(); return; }
        init();
        timer = new haxe.Timer(1);
        timer.run = frame;
    }

    public static function pollEvents() {
        if(window != null && !window.poll()) { stop(); Sys.exit(0); }
    }

    static function frame() {
        if(stopping) return;
        try {
            pollEvents();
            if(stopping) return;
            var loop = hxd.System.getCurrentLoop();
            var e = h3d.Engine.getCurrent();
            if(loop != null && e != null && e.ready && e.driver.isFrameReady()) {
                loop();
                #if heaps_go_smoke
                if(smokeFrames != null && smokeFrames > 0 && e.drawCalls > 0) {
                    frameCount++;
                    if(frameCount == smokeFrames) {
                        var p = hxd.Pixels.alloc(e.width,e.height,RGBA);
                        e.driver.captureRenderBuffer(p);
                        var first = p.getPixel(0,0);
                        var different = false;
                        for(y in 0...p.height) {
                            for(x in 0...p.width) if(p.getPixel(x,y) != first) { different=true; break; }
                            if(different) break;
                        }
                        p.dispose();
                        if(!different) throw "Go graphics smoke: uniform framebuffer";
                        e.driver.present();
                        Sys.println('HEAPS-GO-PRESENT-PASS frames=$frameCount drawCalls=${e.drawCalls} driver=${e.driver.getDriverName(true)}');
                        stop();
                        Sys.exit(0);
                        return;
                    }
                }
                #end
                e.driver.present();
            }
        } catch(e:Dynamic) {
            stop();
            throw e;
        }
    }
    public static function stop() {
        if(stopping) return;
        stopping = true;
        if(timer != null) { timer.stop();timer=null; }
        hxd.System.setLoop(null);
        hxd.Key.dispose();
        var e = h3d.Engine.getCurrent();
        if(e != null) e.dispose();
        if(window != null) {window.close();window=null;}
    }
}
#end
