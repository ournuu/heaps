package hxd.platform;

/** Target-specific application/runtime integration. */
class Runtime {
	public static inline var defaultTimerSmoothing : Float = #if hl 0. #else 0.95 #end;

	public static function beginFrame() {
		#if (usesys && !macro)
		haxe.System.beginFrame();
		#end
	}

	/** Pump native window events during a synchronous loading screen. */
	public static function pollEvents() {
		#if macro
		#elseif (go && heaps_go_webgpu)
        hxd.platform.webgpu.GoRuntime.pollEvents();
        #elseif usesys
		haxe.System.emitEvents(@:privateAccess hxd.Window.inst.event);
		#elseif hldx
		dx.Loop.processEvents(@:privateAccess hxd.Window.inst.onEvent);
		#elseif hlsdl
		sdl.Sdl.processEvents(@:privateAccess hxd.Window.inst.onEvent);
		#end
	}

	public static inline function print(msg:String) {
		#if sys Sys.println(msg); #else trace(msg); #end
	}

	public static inline function printNative(msg:String) {
		#if sys Sys.println(msg); #end
	}

	public static inline function debugLight(msg:String) {
		#if hl Sys.println(msg); #end
	}

	public static inline function reportShaderError(msg:String, file:String, line:Int) {
		#if sys
		Sys.println(file+":"+line+": "+msg);
		#else
		haxe.Log.trace(msg,{ methodName: null, className: null, fileName: file, lineNumber: line });
		#end
	}

	public static inline function ownStaticShader(cl:Dynamic) : hxsl.SharedShader {
		#if js
		return js.lib.Object.prototype.hasOwnProperty.call(cl, "_SHADER") ? cl._SHADER : null;
		#else
		return cl._SHADER;
		#end
	}

	public static inline function compact<T>(mem:T) : T {
		#if (hl && heaps_compact_mem)
		return hl.Api.compact(mem, null, 0, null);
		#else
		return mem;
		#end
	}
}
