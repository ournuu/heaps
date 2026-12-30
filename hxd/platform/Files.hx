package hxd.platform;

/** Operations on the host file system; unavailable on a browser-only target. */
class Files {
	public static function invalidateLocalCache() {
		#if (sys || nodejs)
		var fs = Std.downcast(hxd.res.Loader.currentInstance.fs, hxd.fs.LocalFileSystem);
		if( fs != null ) fs.clearCache();
		#end
	}

	public static function localResourceDirectory(entry:hxd.fs.FileEntry) : String {
		#if (sys || nodejs)
		var local = Std.downcast(entry, hxd.fs.LocalFileSystem.LocalEntry);
		if( local != null && @:privateAccess local.file.lastIndexOf("/") > 0 )
			return @:privateAccess local.file.substr(0, local.file.lastIndexOf("/"));
		#end
		return "";
	}

	public static function saveProperties(file:String, data:Dynamic, remove:Bool, kind:String) {
		#if ((sys || nodejs) && !usesys)
		var fs = Std.downcast(hxd.res.Loader.currentInstance.fs, hxd.fs.LocalFileSystem);
		if( fs != null && !haxe.io.Path.isAbsolute(file) ) file = fs.baseDir + file;
		if( remove )
			try sys.FileSystem.deleteFile(file) catch( e:Dynamic ) {}
		else
			sys.io.File.saveContent(file, haxe.Json.stringify(data, "\t"));
		#else
		throw "Can't save " + kind + " props database " + file;
		#end
	}

	public static function dumpText(path:String, text:String) {
		#if (sys || nodejs)
		sys.io.File.saveContent(path, text);
		#else
		trace(text);
		#end
	}

	#if shader_debug_dump
	public static function openShaderDump(shaderId:Int) : {writeString:String->Void, close:Void->Void} {
		#if (js && !sys && !hxnodejs)
		if( shaderId == 0 ) js.Syntax.code("window.shaders_debug_dump = [];");
		js.Syntax.code("window.shaders_debug_dump[{0}] = '';", shaderId);
		return {
			writeString: (str:String) -> { js.Syntax.code("window.shaders_debug_dump[{0}] += {1}", shaderId, str); },
			close: () -> {}
		};
		#else
		if( shaderId == 0 ) {
			try sys.FileSystem.createDirectory("shaders") catch( e:Dynamic ) {};
			#if !keep_old_shader_dumps
			for( f in sys.FileSystem.readDirectory("shaders") )
				if( StringTools.endsWith(f, "_dump.c") )
					try sys.FileSystem.deleteFile("shaders/"+f) catch( e:Dynamic ) {};
			#end
		}
		var out = sys.io.File.write("shaders/"+shaderId+"_dump.c");
		return { writeString: (str:String) -> out.writeString(str), close: out.close };
		#end
	}
	#end
}
