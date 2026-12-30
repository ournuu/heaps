import hxd.platform.Graphics;
import hxd.platform.Memory;

/** Exercises the portable core on Eval, without SDL, WebGL or any native runtime. */
class PlatformCoreTest {
	static function check(ok:Bool, label:String) {
		if( !ok ) throw "Platform core: " + label;
	}

	static function main() {
		var source = new hxd.FloatBuffer();
		source.push(2.5);
		source.push(-7.0);
		var destination = new hxd.FloatBuffer(4);
		Memory.blitFloats(destination,1,source,0,2);
		check(destination[1] == 2.5 && destination[2] == -7.0,"float buffer copy");
		var bytes = Memory.floatsToBytes(source);
		check(bytes.length == 8 && bytes.getFloat(4) == -7.0,"float byte conversion");
		var view = Memory.floatsFromBytes(bytes,2);
		check(view[0] == 2.5 && view[1] == -7.0,"float byte decoding");

		var pixels = hxd.Pixels.alloc(2,2,RGBA);
		pixels.clear(0xFF123456);
		check(pixels.getPixel(1,1) == 0xFF123456,"pixel fill");
		pixels.clear(0x00112233, 0xFF000000);
		check(pixels.getPixel(0,0) == 0xFF112233,"masked pixel fill");
		pixels.dispose();

		var profile = Graphics.defaultProfile();
		Graphics.configure(_ -> new h3d.impl.NullDriver(),profile);
		var engine = @:privateAccess new h3d.Engine();
		engine.init();
		check(engine.ready && engine.driverName() == "NullDriver","injected backend initialization");
		var scene = new h2d.Scene();
		new h2d.Bitmap(h2d.Tile.fromColor(0x123456,16,16),scene);
		check(engine.render(scene),"headless frame");
		check(engine.drawCalls > 0,"headless draw submitted");
		trace('Platform core passed (draw calls: ${engine.drawCalls})');
	}
}
