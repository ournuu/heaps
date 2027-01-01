/** Uploads and readbacks interleaved within a frame, then repeated across
    frames to exercise reuse of the staging pages and bind groups. */
class WebGPUUploadOrderingTest extends hxd.App {
    var tex:h3d.mat.Texture;
    var element:h2d.SpriteBatch.BatchElement;
    var frame=0;
    var uploadTex:h3d.mat.Texture;
    var uploadPixels:hxd.Pixels;
    override function init() {
        var tile=h2d.Tile.fromColor(0xB43519,16,16);
        var batch=new h2d.SpriteBatch(tile,s2d);
        element=batch.alloc(tile);
        tex=new h3d.mat.Texture(128,128,[Target]);
        tex.depthBuffer=h3d.mat.Texture.getDefaultDepth();
        uploadTex=new h3d.mat.Texture(4,4);
        uploadPixels=hxd.Pixels.alloc(4,4,RGBA);
    }
    override public function render(e:h3d.Engine) {
        for(i in 0...3) {
            var x=8+i*32+(frame%4)*2;
            element.x=x;
            element.y=16;
            e.pushTarget(tex);
            e.clear(0xFF102030,1,0);
            s2d.render(e);
            e.popTarget();
            // A queue texture upload also submits the current encoder.
            // Earlier uniform storage remains live until the logical frame ends.
            uploadPixels.clear(0xFF010203+i);
            uploadTex.uploadPixels(uploadPixels);
            // The readback submits the current encoder, while later draws
            // in the same frame can allocate more slices of the same page.
            var p=tex.capturePixels();
            var hit=p.getPixel(x+3,19), bg=p.getPixel(2,2);
            if(hit!=0xFFB43519 || bg!=0xFF102030)
                throw 'Upload order frame=$frame pass=$i hit=${StringTools.hex(hit,8)} bg=${StringTools.hex(bg,8)}';
            if(i>0 && p.getPixel(x-32+3,19)!=0xFF102030)
                throw 'Stale vertex data frame=$frame pass=$i';
            p.dispose();
        }
        if(++frame==12) {
            Sys.println("WEBGPU-UPLOAD-ORDER-PASS: 36 interleaved draw/readbacks");
            Sys.exit(0);
        }
    }
    static function main() {
        #if go
        hxd.System.createWindow=()->new hxd.platform.webgpu.GoWindow("Upload order",128,128,true);
        #else
        hxd.System.createWindow=()->new hxd.Window("Upload order",128,128,{hidden:true});
        #end
        hxd.platform.Graphics.configure(_->new h3d.impl.WebGPUDriver(true),hxd.platform.Graphics.defaultProfile());
        new WebGPUUploadOrderingTest();
    }
}
