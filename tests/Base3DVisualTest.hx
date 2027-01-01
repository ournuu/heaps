/** A deterministic frame of the actual upstream Base3D sample.
    Run both platform backends with the same assets and compare pixel bytes. */
class Base3DVisualTest extends Base3D {
    override function update(dt:Float) {
        // Force identical animation time and camera pose.
        super.update(0.45);
    }
    override function render(e:h3d.Engine) {
        super.render(e);
        var pixels = hxd.Pixels.alloc(e.width,e.height,RGBA);
        e.driver.captureRenderBuffer(pixels);
        var path = Sys.getEnv("HEAPS_VISUAL_CAPTURE");
        if(path == null) throw "HEAPS_VISUAL_CAPTURE must be set";
        sys.io.File.saveBytes(path,pixels.toPNG());
        pixels.dispose();
        Sys.println('BASE3D-CAPTURE-PASS ${e.width}x${e.height}, draw calls=${e.drawCalls}');
        Sys.exit(0);
    }
    static function main() {
        #if go
        hxd.System.createWindow = () -> new hxd.platform.webgpu.GoWindow("Base3D visual test",640,480,true);
        #else
        hxd.System.createWindow = () -> new hxd.Window("Base3D visual test",640,480,{hidden:true});
        #end
        hxd.platform.Graphics.configure(_ -> new h3d.impl.WebGPUDriver(true), hxd.platform.Graphics.defaultProfile());
        hxd.Res.initEmbed();
        new Base3DVisualTest();
    }
}
