package hxd.platform;

/** Default local-save storage; hxd.Save retains its override hooks. */
class Storage {
	public static function read(name:String) : String {
		#if sys
		return sys.io.File.getContent(name+".sav");
		#elseif js
		return js.Browser.window.localStorage.getItem(name);
		#else
		throw "Not implemented";
		return null;
		#end
	}

	public static function write(name:String,data:String) : Void {
		#if sys
		sys.io.File.saveContent(name+".sav", data);
		#elseif js
		js.Browser.window.localStorage.setItem(name, data);
		#else
		throw "Not implemented";
		#end
	}

	public static function delete(name:String) : Void {
		#if sys
		try sys.FileSystem.deleteFile(name+".sav") catch( e : Dynamic ) {}
		#elseif js
		try js.Browser.window.localStorage.removeItem(name) catch( e : Dynamic ) {}
		#end
	}
}
