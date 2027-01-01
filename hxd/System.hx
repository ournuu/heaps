package hxd;

enum Platform {
	IOS;
	Android;
	WebGL;
	PC;
	Console;
	FlashPlayer;
}

enum SystemValue {
	IsTouch;
	IsWindowed;
	IsMobile;
}

enum KeyboardLayout {
	QWERTY;
	AZERTY;
	QWERTZ;
	QZERTY;
	Unknown;
}

class System {

	public static var width(get,never) : Int;
	public static var height(get, never) : Int;
	public static var lang(get, never) : String;
	public static var platform(get, never) : Platform;
	public static var screenDPI(get,never) : Float;
	/**
		Sets current cursor and can be replaced by custom function to manually operate displayed cursor.
		When called, it should call `hxd.System.setNativeCursor` and pass desired `hxd.Cursor` to it.
	**/
	public static var setCursor : Cursor -> Void = setNativeCursor;

	/**
		Can be used to temporarly disable infinite loop check
	**/
	public static var allowTimeout(get, set) : Bool;

	/**
		If set before the window creation, the window is shown behind the current foreground window without being activated.
	**/
	public static var BACKGROUND_WINDOW = false;

	/**
		If you have a time consuming calculus that might trigger a timeout, you can either disable timeouts with [allowTimeout] or call timeoutTick() frequently.
	**/
	public static function timeoutTick() : Void {
	}

	static var loopFunc : Void -> Void;

	public static function getCurrentLoop() : Void -> Void {
		return loopFunc;
	}

	public static function setLoop( f : Void -> Void ) : Void {
		loopFunc = f;
	}

	#if (go && heaps_go_webgpu && !macro)
    public static dynamic function createWindow():hxd.platform.webgpu.GoWindow {
        return new hxd.platform.webgpu.GoWindow("Heaps",1024,768,#if heaps_go_headless true #else false #end);
    }
    #end
    public static function start( callb : Void -> Void ) : Void {
        #if (go && heaps_go_webgpu && !macro)
        hxd.platform.webgpu.GoRuntime.start(callb);
        #end
    }

	/**
		Sets currently shown cursor.
		This method is designated to be used by custom `hxd.System.setCursor`.
		Calling it outside of automated Interactive cursor update system leads to undefined behavior, and not advised.
	**/
	public static function setNativeCursor( c : Cursor ) : Void {
	}

	/**
		Tells if the app was started by an AI agent.
	**/
	public static function isAI() : Bool {
		return false;
	}

	public static function getDeviceName() : String {
		return "Unknown";
	}

	public static function getDefaultFrameRate() : Float {
		return 60.;
	}

	public static function getValue( s : SystemValue ) : Bool {
		return #if (go && heaps_go_webgpu) s == IsWindowed #else false #end;
	}

	public static function exit() : Void {
        #if (go && heaps_go_webgpu && !macro)
        hxd.platform.webgpu.GoRuntime.stop();
        Sys.exit(0);
        #end
    }

	public static function openURL( url : String ) : Void {}

	public static function setClipboardText( text : String ) : Bool {
		return false;
	}

	public static function getClipboardText() : String {
		return null;
	}

	public static function getLocale() : String {
		return "en_EN";
	}

	public static function getKeyboardLayout() : KeyboardLayout {
		return Unknown;
	}

	public static dynamic function onKeyboardLayoutChange() : Void {}

	// getters

	static function get_width() : Int return 0;
	static function get_height() : Int return 0;
	static function get_lang() : String return "en";
	static function get_platform() : Platform return PC;
	static function get_screenDPI() : Int return 72;
	static function get_allowTimeout() return false;
	static function set_allowTimeout(b) return false;

}
