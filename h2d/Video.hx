package h2d;

#if hlvideo
typedef FrameState = hxd.platform.VideoBackend.FrameState;
typedef Frame = hxd.platform.VideoBackend.Frame;
typedef FrameCache = hxd.platform.VideoBackend.FrameCache;
#end

/** A drawable backed by the platform's video playback implementation. */
class Video extends Drawable {
	var backend : hxd.platform.VideoBackend;
	var tile : h2d.Tile;
	var currentTexture : h3d.mat.Texture;

	public var videoWidth(get, never) : Int;
	public var videoHeight(get, never) : Int;
	public var playing(get, set) : Bool;
	public var time(get, never) : Float;
	public var loop(get, set) : Bool;

	public function new(?parent) {
		super(parent);
		smooth = true;
		backend = new hxd.platform.VideoBackend();
		backend.onError = msg -> onError(msg);
		backend.onEnd = () -> onEnd();
	}

	public dynamic function onError(msg:String) {}
	public dynamic function onEnd() {}

	inline function get_videoWidth() return backend.videoWidth;
	inline function get_videoHeight() return backend.videoHeight;
	inline function get_playing() return backend.playing;
	inline function set_playing(v:Bool) return backend.playing = v;
	public inline function get_time() return backend.time;
	public inline function get_loop() return backend.loop;
	public inline function set_loop(v:Bool) return backend.loop = v;

	public function dispose() {
		backend.dispose();
		refreshTile();
	}

	public function loadFile(path:String, ?onReady:Void->Void) {
		backend.loadFile(path, onReady);
		refreshTile();
	}

	public function loadResource(res:hxd.res.Resource, ?onReady:Void->Void) {
		backend.loadResource(res, onReady);
		refreshTile();
	}

	function refreshTile() {
		if( currentTexture == backend.texture ) return;
		currentTexture = backend.texture;
		tile = currentTexture == null ? null : h2d.Tile.fromTexture(currentTexture);
	}

	override function draw(ctx:RenderContext) {
		refreshTile();
		if( tile != null ) ctx.drawTile(this, tile);
	}

	override function sync(ctx:RenderContext) {
		backend.update();
		refreshTile();
	}

	override function getBoundsRec(relativeTo:Object, out:h2d.col.Bounds, forSize:Bool) {
		super.getBoundsRec(relativeTo, out, forSize);
		refreshTile();
		if( tile != null ) addBounds(relativeTo,out,tile.dx,tile.dy,tile.width,tile.height);
	}
}
