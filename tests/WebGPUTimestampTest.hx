/** Real GPU timestamp queries: async readback, multiple query pages,
 *  one range crossing a partial submission, generation-safe reuse. */
class WebGPUTimestampTest extends hxd.App {
    var range:h3d.impl.Driver.Query;
    var stamps:Array<h3d.impl.Driver.Query> = [];
    var deleted:h3d.impl.Driver.Query;
    var target:h3d.mat.Texture;
    var uploadTex:h3d.mat.Texture;
    var pixels:hxd.Pixels;
    var iteration=0;
    override function init() {
        var d=engine.driver;
        if(!d.hasFeature(TimestampQueries)) {
            Sys.println("TIMESTAMP-UNAVAILABLE");
            Sys.exit(77);
        }
        if(d.hasFeature(Queries) || d.allocQuery(Samples)!=null) throw "Occlusion support must not be advertised";
        range=d.allocQuery(TimeElapsed);
        for(i in 0...140) stamps.push(d.allocQuery(TimeStamp));
        deleted=d.allocQuery(TimeStamp);
        var tile=h2d.Tile.fromColor(0xB43519,16,16);
        var batch=new h2d.SpriteBatch(tile,s2d);
        for(i in 0...1000) {var e=batch.alloc(tile);e.x=i%64*16;e.y=Std.int(i/64)*16;}
        target=new h3d.mat.Texture(1024,256,[Target]);
        uploadTex=new h3d.mat.Texture(4,4);
        pixels=hxd.Pixels.alloc(4,4,RGBA);
        pixels.clear(0xFF112233);
    }
    override public function render(e:h3d.Engine) {
        var d=e.driver;
        if(iteration==0 || iteration==2) {
            d.beginQuery(range);
            e.pushTarget(target);
            e.clear(0xFF102030);
            s2d.render(e);
            for(i in 0...70) d.endQuery(stamps[i]);
            e.popTarget();
            uploadTex.uploadPixels(pixels); // submits part of the range
            e.pushTarget(target);
            s2d.render(e);
            for(i in 70...140) d.endQuery(stamps[i]);
            d.endQuery(stamps[139]); // same object reused before old result arrives
            e.popTarget();
            d.endQuery(range);
            if(iteration==0) { d.endQuery(deleted);d.deleteQuery(deleted); }
            iteration++;
        } else if(d.queryResultAvailable(stamps[139]) && d.queryResultAvailable(range)) {
            var elapsed=d.queryResult(range);
            if(!Math.isFinite(elapsed) || elapsed<=0) throw 'Invalid GPU elapsed time $elapsed';
            var prev=-1.0;
            for(q in stamps) {
                if(!d.queryResultAvailable(q)) throw "Earlier page not available";
                var ts=d.queryResult(q);
                if(!Math.isFinite(ts) || ts<prev) throw 'Invalid timestamp $ts previous $prev';
                prev=ts;
            }
            Sys.println('GPU-TIMESTAMPS-PASS iteration=$iteration count=${stamps.length} elapsedNs=$elapsed first=${d.queryResult(stamps[0])} last=$prev');
            if(iteration==3) {
                for(q in stamps) d.deleteQuery(q);
                d.deleteQuery(range);
                Sys.exit(0);
            }
            iteration++;
        }
    }
    static function main() {
        #if go
        hxd.System.createWindow=()->new hxd.platform.webgpu.GoWindow("GPU timestamp tests",128,128,true);
        #else
        hxd.System.createWindow=()->new hxd.Window("GPU timestamp tests",128,128,{hidden:true});
        #end
        hxd.platform.Graphics.configure(_->new h3d.impl.WebGPUDriver(true),hxd.platform.Graphics.defaultProfile());
        new WebGPUTimestampTest();
    }
}