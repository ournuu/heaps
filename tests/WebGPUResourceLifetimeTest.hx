/** Disposed shader textures should release their cached bind groups, while
    already-encoded rendering must preserve their pixels. */
class WebGPUResourceLifetimeTest extends hxd.App {
    var target:h3d.mat.Texture;
    var sprites:Array<h2d.Bitmap>=[];
    var textures:Array<h3d.mat.Texture>=[];
    var frame=0;
    override function init() {
        target=new h3d.mat.Texture(128,128,[Target]);
        var pixels=hxd.Pixels.alloc(8,8,RGBA);
        pixels.clear(0xFFB43519);
        for(i in 0...80) {
            var t=new h3d.mat.Texture(8,8);
            t.uploadPixels(pixels);
            textures.push(t);
            var b=new h2d.Bitmap(h2d.Tile.fromTexture(t),s2d);
            b.x=(i%10)*8+8;
            b.y=Std.int(i/10)*8+8;
            sprites.push(b);
        }
        pixels.dispose();
    }
    function groups():Int {
        var driver:h3d.impl.WebGPUDriver=cast engine.driver;
        var count=0;
        @:privateAccess for(p in driver.programs) {
            count+=p.vertex.groupCount;
            if(p.fragment!=null) count+=p.fragment.groupCount;
        }
        @:privateAccess for(p in driver.variants) {
            count+=p.vertex.groupCount;
            if(p.fragment!=null) count+=p.fragment.groupCount;
        }
        return count;
    }
    override public function render(e:h3d.Engine) {
        e.pushTarget(target);
        e.clear(0xFF102030);
        s2d.render(e);
        e.popTarget();
        var before=groups();
        for(b in sprites) b.remove();
        for(t in textures) t.dispose();
        sprites.resize(0);textures.resize(0);
        var after=groups();
        // Resources must remain live for encoded commands even after release.
        var pixels=target.capturePixels();
        var hit=pixels.getPixel(11,11),bg=pixels.getPixel(1,1);
        pixels.dispose();
        if(hit!=0xFFB43519 || bg!=0xFF102030)
            throw 'Lost encoded pixels: ${StringTools.hex(hit,8)} / ${StringTools.hex(bg,8)}';
        Sys.println('BINDGROUPS before=$before after=$after');
        if(before<80 || after>5) Sys.exit(2);
        Sys.println("RESOURCE-LIFETIME-PASS");
        Sys.exit(0);
    }
    static function main() {
        #if go
        hxd.System.createWindow=()->new hxd.platform.webgpu.GoWindow("Resource lifetime",128,128,true);
        #else
        hxd.System.createWindow=()->new hxd.Window("Resource lifetime",128,128,{hidden:true});
        #end
        hxd.platform.Graphics.configure(_->new h3d.impl.WebGPUDriver(true),hxd.platform.Graphics.defaultProfile());
        new WebGPUResourceLifetimeTest();
    }
}