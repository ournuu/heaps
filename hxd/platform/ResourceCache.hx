package hxd.platform;

#if js
// ObjectMap can't key strings in ES5 : native Map compares strings by value
abstract ResourceCache(js.lib.Map<{},Dynamic>) {
	public inline function new() this = new js.lib.Map();
	public inline function get( k : {} ) : Dynamic return this.get(k);
	public inline function set( k : {}, v : Dynamic ) this.set(k, v);
	public inline function exists( k : {} ) return this.has(k);
	public inline function remove( k : {} ) return this.delete(k);
	public inline function iterator() return this.iterator();
}
#else
typedef ResourceCache = Map<{},Dynamic>;
#end
