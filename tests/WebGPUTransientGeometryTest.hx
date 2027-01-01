/** Crosses multiple geometry pages and flushes an allocated slice before
    its first upload. Verify exact pixels over multiple frames / lifetimes. */
class WebGPUTransientGeometryTest extends hxd.App {
    var target:h3d.mat.Texture;
    var frame=0;
    override function init() {
        target=new h3d.mat.Texture(128,128,[Target]);
        new TransientGrid(s2d);
    }
    override public function render(e:h3d.Engine) {
        e.pushTarget(target);
        e.clear(0xFF102030);
        s2d.render(e);
        e.popTarget();
        var p=target.capturePixels();
        for(i in [0,1,1024,1025,2047,2048,2303]) {
            var x=(i%64)*2, y=Std.int(i/64)*2;
            var expected=i%2==0?0xFFFF0000:0xFF00FF00;
            var actual=p.getPixel(x,y);
            if(actual!=expected) throw 'Transient pixel $i frame=$frame actual=${StringTools.hex(actual,8)} expected=${StringTools.hex(expected,8)}';
        }
        if(p.getPixel(5,100)!=0xFF102030) throw "Unexpected background";
        p.dispose();
        if(++frame==6) {
            Sys.println("TRANSIENT-GEOMETRY-PASS: 2304 quads x 6 frames, page boundaries and partial submits");
            Sys.exit(0);
        }
    }
    static function main() {
        #if go
        hxd.System.createWindow=()->new hxd.platform.webgpu.GoWindow("Transient geometry",128,128,true);
        #else
        hxd.System.createWindow=()->new hxd.Window("Transient geometry",128,128,{hidden:true});
        #end
        hxd.platform.Graphics.configure(_->new h3d.impl.WebGPUDriver(true),hxd.platform.Graphics.defaultProfile());
        new WebGPUTransientGeometryTest();
    }
}

private class TransientGrid extends h2d.Drawable {
    var tex:h3d.mat.Texture;
    var dummy:h3d.mat.Texture;
    var pixels:hxd.Pixels;
    var vertices:hxd.FloatBuffer;
    public function new(parent) {
        super(parent);
        tex=h2d.Tile.fromColor(0xFFFFFF,2,2).getTexture();
        dummy=new h3d.mat.Texture(4,4);
        pixels=hxd.Pixels.alloc(4,4,RGBA);
        pixels.clear(0xFF123456);
        vertices=new hxd.FloatBuffer(64);
    }
    override function draw(ctx:h2d.RenderContext) {
        if(!ctx.beginDrawObject(this,tex)) return;
        var i=0;
        while(i<2304) {
            #if heaps_webgpu_transient_pool_test
            var quads = i%3==0 && i<2303 && i!=1023 && i!=1024 ? 2 : 1;
            #else
            var quads = 1;
            #end
            for(q in 0...quads) {
                var k=i+q;
                var x=(k%64)*2, y=Std.int(k/64)*2;
                var r=k%2==0?1.:0., g=1.-r;
                for(v in 0...4) {
                    var j=q*32+v*8;
                    var u=(v>>1)&1, w=v&1;
                    vertices[j]=x+u*2;vertices[j+1]=y+w*2;
                    vertices[j+2]=u;vertices[j+3]=w;
                    vertices[j+4]=r;vertices[j+5]=g;vertices[j+6]=0.;vertices[j+7]=1.;
                }
            }
            #if heaps_webgpu_transient_pool_test
            if(i!=1024) ctx.engine.renderTransientQuads(vertices,quads*4);
            else {
            #end
                var b=new h3d.Buffer(quads*4,hxd.BufferFormat.XY_UV_RGBA,[Dynamic,Transient]);
                if(i==1024) dummy.uploadPixels(pixels);
                b.uploadFloats(vertices,0,quads*4);
                ctx.engine.renderQuadBuffer(b);
                b.dispose();
            #if heaps_webgpu_transient_pool_test
            }
            #end
            i+=quads;
        }
    }
}