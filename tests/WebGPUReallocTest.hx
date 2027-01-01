class WebGPUReallocTest extends hxd.App {
    var tex:h3d.mat.Texture;
    var target:h3d.mat.Texture;
    var calls=0;
    override function init() {
        tex=new h3d.mat.Texture(32,32,[Target,NoAlloc]);
        tex.realloc=()-> {
            calls++;
            var fx=new h3d.pass.ScreenFx(new h3d.shader.GenTexture());
            fx.shader.mode=0;
            fx.shader.color.setColor(0xFFB43519);
            engine.pushTarget(tex);
            fx.render();
            engine.popTarget();
        };
        target=new h3d.mat.Texture(128,128,[Target]);
        target.depthBuffer=h3d.mat.Texture.getDefaultDepth();
        var bitmap = new h2d.Bitmap(h2d.Tile.fromTexture(tex),s2d);
        bitmap.x=8;bitmap.y=8;
    }
    override public function render(e:h3d.Engine) {
        e.pushTarget(target);
        e.clear(0xFF102030,1,0);
        s2d.render(e);
        e.popTarget();
        var pixels=target.capturePixels();
        var actual=pixels.getPixel(24,24), bg=pixels.getPixel(1,1);
        pixels.dispose();
        if(calls!=1 || actual!=0xFFB43519 || bg!=0xFF102030) {
            Sys.println('REALLOC-FAIL calls=$calls pixel=${StringTools.hex(actual,8)} bg=${StringTools.hex(bg,8)}');
            Sys.exit(2);
        }
        Sys.println("REALLOC-PASS");
        Sys.exit(0);
    }
    static function main() {
        #if go
        hxd.System.createWindow=()->new hxd.platform.webgpu.GoWindow("Texture realloc",128,128,true);
        #else
        hxd.System.createWindow=()->new hxd.Window("Texture realloc",128,128,{hidden:true});
        #end
        hxd.platform.Graphics.configure(_->new h3d.impl.WebGPUDriver(true),hxd.platform.Graphics.defaultProfile());
        new WebGPUReallocTest();
    }
}