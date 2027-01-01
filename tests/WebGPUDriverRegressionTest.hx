class WebGPUDriverRegressionTest extends hxd.App {
    var a:h3d.mat.Texture;
    var b:h3d.mat.Texture;
    var c:h3d.mat.Texture;
    var fx:h3d.pass.ScreenFx<h3d.shader.GenTexture>;
    var mode:String;
    override function init() {
        mode = Sys.args()[0];
        if (mode == "index") {
            var src = new h3d.Indexes(8);
            var dst = new h3d.Indexes(8);
            var si = new hxd.IndexBuffer(), di = new hxd.IndexBuffer();
            for(i in 0...8) { si.push(i+1); di.push(9); }
            src.uploadIndexes(si,0,8); dst.uploadIndexes(di,0,8);
            var sb:h3d.Buffer = src, db:h3d.Buffer = dst;
            if(!engine.driver.copyBuffer(sb,db,2,2,4)) throw "copy failed";
            var replacement=new hxd.IndexBuffer(); replacement.push(7);
            dst.uploadIndexes(replacement,0,1,3);
            var data=haxe.io.Bytes.alloc(16);
            db.readBytes(data,0,8);
            var actual=[for(i in 0...8) data.getUInt16(i*2)];
            if(actual.join(",")!="9,9,3,7,5,6,9,9") throw "Index shadow: "+actual;
            Sys.println("INDEX-SHADOW-PASS "+actual);
            Sys.exit(0);
        }
        a=new h3d.mat.Texture(128,128,[Target]);
        b=new h3d.mat.Texture(128,128,[Target]);
        c=new h3d.mat.Texture(128,128,[Target]);
        a.depthBuffer=h3d.mat.Texture.getDefaultDepth();
        fx=new h3d.pass.ScreenFx(new h3d.shader.GenTexture(),[Value("output.color"),Value("output.color"),Value("output.color")]);
        fx.shader.mode=0;
        fx.shader.color.setColor(0xFFB43519);
        fx.pass.setColorMaski(true,false,false,false,1);
    }
    override public function render(e:h3d.Engine) {
        e.pushTargets([a,b,c]);
        e.clear(0xFF102030,1,0);
        fx.render();
        e.popTarget();
        var values=[];
        for(t in [a,b,c]) {
            var p=t.capturePixels();
            values.push(p.getPixel(64,64));
            p.dispose();
        }
        var expected=[0xFFB43519,0xFFB42030,0xFFB43519];
        if(values.join(",")!=expected.join(",")) {
            Sys.println("MRT-FAIL "+[for(v in values) StringTools.hex(v,8)]);
            Sys.exit(2);
        }
        Sys.println("MRT-MASK-PASS "+[for(v in values) StringTools.hex(v,8)]);
        Sys.exit(0);
    }
    static function main() {
        #if go
        hxd.System.createWindow=()->new hxd.platform.webgpu.GoWindow("Driver regression",128,128,true);
        #else
        hxd.System.createWindow=()->new hxd.Window("Driver regression",128,128,{hidden:true});
        #end
        hxd.platform.Graphics.configure(_->new h3d.impl.WebGPUDriver(true),hxd.platform.Graphics.defaultProfile());
        new WebGPUDriverRegressionTest();
    }
}