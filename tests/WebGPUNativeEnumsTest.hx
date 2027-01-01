import hxd.platform.webgpu.NativeEnums;

/** Fast-path enum lookup must preserve normalized aliases and errors. */
class WebGPUNativeEnumsTest {
	static function check(group:String, value:Dynamic, expected:Int) {
		var actual = NativeEnums.get(group, value);
		if(actual != expected) throw '$group $value: $actual != $expected';
	}

	static function reject(group:String,value:Dynamic) {
		var rejected = false;
		try NativeEnums.get(group,value) catch(e:Dynamic) rejected = true;
		if(!rejected) throw 'Unexpected valid enum: $group $value';
	}

	static function main() {
		check("LoadOp","load",1);
		check("LoadOp","CLEAR",2);
		check("StoreOp","discard",2);
		check("IndexFormat","uint16",1);
		check("IndexFormat","Uint_32",2);
		check("TextureFormat","rgba8unorm-srgb",0x17);
		check("TextureFormat","RGBA8Unorm_sRGB",0x17);
		check("TextureAspect","depth-only",3);
		check("LoadOp",null,0);
		reject("NotAGroup","load");
		reject("LoadOp","invalid");
		Sys.println("WEBGPU-NATIVE-ENUMS-PASS");
	}
}
