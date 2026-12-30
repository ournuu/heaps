package hxd.platform;

import haxe.io.Bytes;
import hxd.FloatBuffer;
import hxd.impl.TypedArray.Float32Array;

/** Native views chosen here so the engine does not depend on raw target APIs. */
typedef FloatAccess = #if hl hl.BytesAccess<hl.F32> #else Float32Array #end;
typedef FloatBufferAccess = #if hl hl.BytesAccess<hxd.impl.Float32> #else FloatBuffer #end;

class Memory {
	public static inline function floatAccess(buf:FloatBuffer) : FloatBufferAccess {
		#if hl
		return hl.Bytes.getArray(buf.getNative());
		#else
		return buf;
		#end
	}

	public static inline function shaderAccess(data:Float32Array) : FloatAccess {
		#if hl
		return (hl.Bytes.getArray((cast data : Array<Single>)) : hl.BytesAccess<hl.F32>);
		#else
		return data;
		#end
	}

	public static function floatsFromBytes(data:Bytes, count:Int) : FloatAccess {
		#if hl
		return data;
		#elseif js
		return new Float32Array(@:privateAccess data.b.buffer);
		#else
		var v = new Float32Array(count);
		for( i in 0...count ) v[i] = data.getFloat(i << 2);
		return v;
		#end
	}

	public static function floatsToBytes(buf:FloatBuffer) : Bytes {
		#if hl
		return @:privateAccess new Bytes(hl.Bytes.getArray(buf.getNative()), buf.length * 4);
		#else
		var bytes = Bytes.alloc(buf.length * 4);
		for( i in 0...buf.length ) bytes.setFloat(i << 2, buf[i]);
		return bytes;
		#end
	}

	public static inline function blitFloats(dst:FloatBuffer, dstPos:Int, src:FloatBuffer, srcPos:Int, count:Int) {
		#if hl
		var d = hl.Bytes.getArray(dst.getNative());
		var s = hl.Bytes.getArray(src.getNative());
		d.blit(dstPos << 2, s, srcPos << 2, count << 2);
		#else
		for( i in 0...count ) dst[dstPos+i] = src[srcPos+i];
		#end
	}

	public static inline function writeIntBits(out:FloatAccess, pos:Int, value:Int) {
		#if js
		var view = new hxd.impl.TypedArray.Uint32Array(out.buffer);
		view[pos] = value;
		#else
		out[pos] = haxe.io.FPHelper.i32ToFloat(value);
		#end
	}

	public static inline function appendString(buffer:StringBuf, s:String) {
		#if hl
		@:privateAccess buffer.__add(s.bytes, 0, s.length << 1);
		#else
		buffer.add(s);
		#end
	}

	public static inline function needsId(ids:Array<Int>, index:Int, start:Int) : Bool {
		return ids[index] < start #if js || ids[index] == null #end;
	}
	public static inline function writeI32(bytes:Bytes, offset:Int, value:Int) {
		#if hl
		(bytes:hl.Bytes).setI32(offset,value);
		#else
		bytes.setInt32(offset,value);
		#end
	}

	public static function fillPixels(bytes:Bytes, offset:Int, count:Int, color:Int, mask:Int) {
		var p = offset;
		#if hl
		var bytes = @:privateAccess bytes.b;
		#end
		if( mask == 0 ) {
			for( i in 0...count ) {
				#if hl bytes.setI32(p,color); #else bytes.setInt32(p,color); #end
				p += 4;
			}
		} else {
			for( i in 0...count ) {
				#if hl bytes.setI32(p,color | (bytes.getI32(p) & mask)); #else bytes.setInt32(p,color | (bytes.getInt32(p) & mask)); #end
				p += 4;
			}
		}
	}

	public static inline function floatVector(buf:FloatBuffer) : haxe.ds.Vector<hxd.impl.Float32> {
		#if (hl || js)
		return haxe.ds.Vector.fromData(buf.getNative());
		#else
		var out = new haxe.ds.Vector<hxd.impl.Float32>(buf.length);
		for( i in 0...buf.length ) out[i] = buf[i];
		return out;
		#end
	}

}

private typedef FloatWriteData = #if hl hl.Bytes #elseif js js.lib.Float32Array #else Bytes #end;

abstract FloatWriter(FloatWriteData) {
	public inline function new(bytes:Bytes) {
		this = #if hl bytes #elseif js new js.lib.Float32Array(bytes.getData()) #else bytes #end;
	}
	public inline function set(byteOffset:Int, value:Float) {
		#if hl
		this.setF32(byteOffset,value);
		#elseif js
		this[byteOffset >> 2] = value;
		#else
		this.setFloat(byteOffset,value);
		#end
	}
}
