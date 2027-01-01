/** Real GPU readback: textured 2D geometry over a known background. */
class WebGPUReadbackTest extends hxd.App {
    override function init() {
        engine.backgroundColor = 0xFF102030;
        var pixels = hxd.Pixels.alloc(2, 2, RGBA);
        pixels.clear(0xFFB43519);
        var texture = new h3d.mat.Texture(2, 2);
        texture.uploadPixels(pixels);
        // An encoded clear must be submitted before a subsequent queue upload.
        var target = new h3d.mat.Texture(2, 2, [Target], RGBA);
        engine.driver.setRenderTarget(target);
        engine.driver.clear(new h3d.Vector4(0, 0, 0, 0));
        engine.driver.setRenderTarget(null);
        target.uploadPixels(pixels);
        var roundtrip = target.capturePixels();
        if (roundtrip.bytes.toHex() != pixels.bytes.toHex())
            throw "Texture upload was reordered before a pending GPU clear";
        roundtrip.dispose();
        target.dispose();
        // A round trip must preserve the encoded GPU color, independent of UNORM rounding.
        var formats:Array<hxd.PixelFormat> = [RGBA, BGRA, SRGB_ALPHA, R8, RG8, R16F, RG16F, RGBA16F, R32F, RG32F, RGBA32F, RGB10A2, RG11B10UF];
        var checked = 0;
        for (format in formats) {
            if (!engine.driver.isSupportedFormat(format)) continue;
            var tex = new h3d.mat.Texture(2, 2, [Target], format);
            engine.driver.setRenderTarget(tex);
            engine.driver.clear(new h3d.Vector4(1, 0.5, 0.25, 0.125));
            engine.driver.setRenderTarget(null);
            var expected = tex.capturePixels();
            engine.driver.setRenderTarget(tex);
            engine.driver.clear(new h3d.Vector4(0, 0, 0, 0));
            engine.driver.setRenderTarget(null);
            tex.uploadPixels(expected);
            var actual = tex.capturePixels();
            if (actual.bytes.toHex() != expected.bytes.toHex())
                throw 'GPU format round trip failed: $format';
            expected.dispose();
            actual.dispose();
            tex.dispose();
            checked++;
        }
        Sys.println('WEBGPU-FORMAT-PASS: $checked formats');
        pixels.dispose();
        var copied = new h3d.mat.Texture(2, 2);
        if (!engine.driver.copyTexture(texture,copied)) throw "GPU texture copy failed";
        var tile = h2d.Tile.fromTexture(copied);
        var bmp = new h2d.Bitmap(tile, s2d);
        bmp.x = bmp.y = 8;
        bmp.scaleX = bmp.scaleY = 16;
    }

    override function render(e:h3d.Engine) {
        super.render(e);
        var p = hxd.Pixels.alloc(e.width, e.height, RGBA);
        e.driver.captureRenderBuffer(p);
        var a = p.getPixel(16,16), b = p.getPixel(2,2);
        p.dispose();
        if (a != 0xFFB43519 || b != 0xFF102030)
            throw 'Unexpected GPU pixels: drawn=${StringTools.hex(a,8)} background=${StringTools.hex(b,8)}';
        Sys.println('WEBGPU-PIXEL-PASS: ${StringTools.hex(a,8)} / ${StringTools.hex(b,8)}');
        Sys.exit(0);
    }

    static function main() {
        #if go
        hxd.System.createWindow = () -> new hxd.platform.webgpu.GoWindow("WebGPU tests",128,128,true);
        #else
        hxd.System.createWindow = () -> new hxd.Window("WebGPU tests",128,128,{hidden:true});
        #end
        hxd.platform.Graphics.configure(_ -> new h3d.impl.WebGPUDriver(true), hxd.platform.Graphics.defaultProfile());
        new WebGPUReadbackTest();
    }
}
