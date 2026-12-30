package hxd.platform;

#if usesys
typedef SourceHandle = haxe.AudioTypes.SourceHandle;
typedef BufferHandle = haxe.AudioTypes.BufferHandle;
#elseif (js && !useal)
typedef SourceHandle = hxd.snd.webaudio.AudioTypes.SourceHandle;
typedef BufferHandle = hxd.snd.webaudio.AudioTypes.BufferHandle;
#else
typedef SourceHandle = hxd.snd.openal.AudioTypes.SourceHandle;
typedef BufferHandle = hxd.snd.openal.AudioTypes.BufferHandle;
#end

class Audio {
	public static var createDriver : Void -> hxd.snd.Driver = defaultDriver;
	static function defaultDriver() : hxd.snd.Driver {
		#if usesys
		return new haxe.AudioTypes.SoundDriver();
		#elseif (js && !useal)
		return new hxd.snd.webaudio.Driver();
		#else
		return new hxd.snd.openal.Driver();
		#end
	}

	public static var samplingRate : Int -> Int = defaultSamplingRate;
	static function defaultSamplingRate(sourceRate:Int) : Int {
		#if (!usesys && !hlopenal && (!js || useal))
		return hxd.snd.openal.Emulator.NATIVE_FREQ;
		#else
		return sourceRate;
		#end
	}

	public static var sampleFormat : hxd.snd.Data.SampleFormat -> hxd.snd.Data.SampleFormat = defaultSampleFormat;
	static function defaultSampleFormat(format:hxd.snd.Data.SampleFormat) : hxd.snd.Data.SampleFormat {
		return switch( format ) {
		case UI8: UI8;
		case I16: I16;
		case F32: #if js F32 #else I16 #end;
		};
	}
	public static inline var supportsOgg = #if (hl || stb_ogg_sound) true #else false #end;
	public static function decodeOgg(bytes:haxe.io.Bytes, path:String) : hxd.snd.Data {
		#if (hl || stb_ogg_sound)
		return new hxd.snd.OggData(bytes);
		#else
		throw "OGG format requires -lib stb_ogg_sound (for " + path + ")";
		#end
	}

}
