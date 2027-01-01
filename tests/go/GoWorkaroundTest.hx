import hxd.platform.Graphics;

/** Behaviour checks for the temporary hx2go compatibility paths. */
class GoWorkaroundTest {
	static function check(ok:Bool, label:String) {
		if (!ok) throw "Go workaround: " + label;
	}

	static function main() {
		Graphics.configure(_ -> new h3d.impl.NullDriver(), Graphics.defaultProfile());
		var engine = @:privateAccess new h3d.Engine();
		engine.init();

		var scene = new h3d.scene.Scene(false, false);
		var eventScene:hxd.SceneEvents.InteractiveScene = scene;
		check(eventScene.handleEvent(new hxd.Event(EMove), null) == null, "empty scene returns null");

		var shadow = new h3d.pass.DefaultShadowMap();
		shadow.autoShrink = false;
		shadow.mode = None;
		var camera = new h3d.Camera();
		camera.orthoBounds = new h3d.col.Bounds();
		camera.orthoBounds.addPos(-1, -1, -1);
		camera.orthoBounds.addPos(1, 1, 1);
		shadow.calcShadowBounds(camera);
		check(Math.abs(camera.orthoBounds.xSize - 2.02) < 0.0001, "inherited dynamic shadow calculation");
		var called = false;
		shadow.calcShadowBounds = _ -> called = true;
		shadow.calcShadowBounds(camera);
		check(called, "dynamic shadow override");

		var anim = new h3d.anim.Skin("fixture", 0, 0);
		var root = new h3d.anim.skin.Joint();
		root.name = "root";
		root.index = 0;
		var child = new h3d.anim.skin.Joint();
		child.name = "child";
		child.index = 1;
		child.parent = root;
		root.subs.push(child);
		anim.setJoints([root, child], [root]);
		var skin = new h3d.scene.Skin(null, []);
		@:privateAccess skin.skinData = anim;
		var joint = new h3d.scene.Skin.Joint(skin, root);
		var asObject:h3d.scene.Object = joint;
		check(asObject.getObjectByName("missing") == null, "covariant null return");
		var found = asObject.getObjectByName("child");
		check(found != null && found.name == "child", "covariant non-null return");

		var graphics = new h3d.scene.Graphics(skin);
		@:privateAccess skin.jointsGraphics = graphics;
		@:privateAccess skin.onRemove();
		check(graphics.parent == null && (@:privateAccess skin.jointsGraphics) == null, "remove subclass graphics");

		var config = new hxd.fs.FileConfig<Dynamic>("", "props.json", {value: 1});
		var merged = config.loadConfig({value: 1, old: 2}, {value: 3});
		check(Reflect.field(merged, "value") == 3 && Reflect.field(merged, "old") == 2, "dynamic config merge");

		var empty = new format.mp3.Reader(new haxe.io.BytesInput(haxe.io.Bytes.alloc(0)));
		check(empty.seekFrame() == FT_NONE, "MP3 EOF");
		var sync = new format.mp3.Reader(new haxe.io.BytesInput(haxe.io.Bytes.ofHex("ffe0")));
		check(sync.seekFrame() == FT_MP3, "MP3 sync word");

		var flow = new h2d.Flow();
		flow.maxWidth = 5;
		flow.minWidth = 12;
		flow.maxHeight = 4;
		flow.minHeight = 9;
		check((@:privateAccess flow.realMaxWidth) == 12 && (@:privateAccess flow.realMaxHeight) == 9, "Flow mixed numeric bounds");
		flow.debug = true;
		check((@:privateAccess flow.debugGraphics) != null, "Flow debug graphics created");
		flow.debug = false;
		check((@:privateAccess flow.debugGraphics) == null, "Flow debug graphics removed");
		flow.enableInteractive = true;
		check((@:privateAccess flow.interactive) != null, "Flow interactive created");
		flow.enableInteractive = false;
		check((@:privateAccess flow.interactive) == null, "Flow interactive removed");
		flow.backgroundTile = h2d.Tile.fromColor(0x123456);
		check((@:privateAccess flow.background) != null, "Flow background created");
		flow.backgroundTile = null;
		check((@:privateAccess flow.background) == null, "Flow background removed");

		var particle = new h3d.parts.GpuParticles.GpuPart();
		particle.time = 0.5;
		particle.life = 2;
		particle.sx = particle.sy = particle.sz = 0.;
		particle.vy = particle.vz = 0.;
		particle.vx = 2;
		particle.updatePos(3., 0.);
		check(Math.abs(particle.x - 3.) < 0.00001, "particle compound modulo");

		var prim1 = h3d.scene.pbr.SpotLight.spotLightPrim();
		var prim2 = h3d.scene.pbr.SpotLight.spotLightPrim();
		check(prim1 != null && prim1 == prim2, "PBR primitive cache identity");

		trace("Go workaround behaviour passed");
	}
}
