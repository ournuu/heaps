package hxd.platform;

import hxd.Pixels;

/** Raster decoding capabilities and native implementations. */
class Images {
	public static inline var compressedAtlasPixels = #if hl true #else false #end;
	public static inline var jpegNeedsBitmap = #if hl false #else true #end;
	public static inline var supportsDxtDecode = #if (hl && hl_ver >= "1.10") true #else false #end;

	public static function decodeDxt(bytes:haxe.io.Bytes, offset:Int, width:Int, height:Int, version:Int) : haxe.io.Bytes {
		#if (hl && hl_ver >= "1.10")
		if( (width|height)&3 != 0 ) throw "Texture size should be 4x4 multiple";
		var out = haxe.io.Bytes.alloc(width * height * 4);
		if( !std.format.hl.Native.decodeDXT((bytes:hl.Bytes).offset(offset), out, width, height, version) ) throw "Failed to decode DDS";
		return out;
		#else
		throw "Compressed image decoding is not supported on this platform";
		#end
	}

	public static function decodePng(bytes:haxe.io.Bytes, inf:hxd.res.Image.ImageInfo, fmt:hxd.PixelFormat, path:String) : hxd.Pixels {
		var pixels:hxd.Pixels;
		var defaultFormat = fmt == null;
		#if hl
		if (fmt == null)
			fmt = inf.pixelFormat;
		pixels = decodePNG(bytes, inf.width, inf.height, fmt);
		if (pixels == null)
			throw "Failed to decode PNG " + path;
		#else
		var png = new format.png.Reader(new haxe.io.BytesInput(bytes));
		png.checkCRC = false;
		pixels = Pixels.alloc(inf.width, inf.height, inf.pixelFormat);
		var pdata = png.read();
		switch (inf.pixelFormat) {
			case BGRA:
				format.png.Tools.extract32(pdata, pixels.bytes, false);
			case R16U, RG16U, RGB16U, RGBA16U:
				format.png.Tools.extract(pdata, pixels.bytes, inf.pixelFormat == RGBA16U && format.png.Tools.getHeader(pdata)
					.color.match(ColTrue(false)));
			default:
				throw "No support to decode " + inf.pixelFormat + " on this platform (" + path + ")";
		}
		#end
		#if hl
		if( defaultFormat ) pixels.convert(fmt);
		#end
		return pixels;
	}

	public static function decodeJpg(bytes:haxe.io.Bytes, inf:hxd.res.Image.ImageInfo, fmt:hxd.PixelFormat, path:String) : hxd.Pixels {
		var pixels:hxd.Pixels;
		var defaultFormat = fmt == null;
		#if hl
		if (fmt == null)
			fmt = inf.pixelFormat;
		pixels = decodeJPG(bytes, inf.width, inf.height, fmt);
		if (pixels == null)
			throw "Failed to decode JPG " + path;
		#else
		if (inf.pixelFormat != BGRA)
			throw "No support to decode " + inf.pixelFormat + " on this platform (" + path + ")";
		var p = try hxd.res.NanoJpeg.decode(bytes) catch (e:Dynamic) throw "Failed to decode JPG " + path + " (" + e + ")";
		pixels = new Pixels(p.width, p.height, p.pixels, BGRA);
		#end
		#if hl
		if( defaultFormat ) pixels.convert(fmt);
		#end
		return pixels;
	}

	#if hl
	static function decodeJPG(src:haxe.io.Bytes, width:Int, height:Int, requestedFmt:hxd.PixelFormat) {
		var outFmt = requestedFmt;
		var ifmt:format.hl.Native.PixelFormat = switch (requestedFmt) {
			case RGBA: RGBA;
			case BGRA: BGRA;
			case ARGB: ARGB;
			default:
				outFmt = BGRA;
				BGRA;
		};
		var dst = haxe.io.Bytes.alloc(width * height * 4);
		if (!format.hl.Native.decodeJPG(src.getData(), src.length, dst.getData(), width, height, width * 4, ifmt, 0))
			return null;
		var pix = new hxd.Pixels(width, height, dst, outFmt);
		return pix;
	}

	static function decodePNG(src:haxe.io.Bytes, width:Int, height:Int, requestedFmt:hxd.PixelFormat) {
		var outFmt = requestedFmt;
		var ifmt:format.hl.Native.PixelFormat = switch (requestedFmt) {
			case RGBA: RGBA;
			case BGRA: BGRA;
			case ARGB: ARGB;
			case R16U: cast 12;
			case RGB16U: cast 13;
			case RGBA16U: cast 14;
			case RG16U: cast 15;
			default:
				outFmt = BGRA;
				BGRA;
		};
		var stride = 4; // row_stride is the step, in png_byte or png_uint_16 units	as appropriate, between adjacent rows
		var pxsize = 4;
		switch (outFmt) {
			case R16U:
				stride = 1;
				pxsize = 2;
			case RG16U:
				stride = 2;
				pxsize = 4;
			case RGB16U:
				stride = 3;
				pxsize = 6;
			case RGBA16U:
				stride = 4;
				pxsize = 8;
			default:
		}
		var dst = haxe.io.Bytes.alloc(width * height * pxsize);
		if (!format.hl.Native.decodePNG(src.getData(), src.length, dst.getData(), width, height, width * stride, ifmt, 0))
			return null;
		var pix = new hxd.Pixels(width, height, dst, outFmt);
		return pix;
	}
	#end

}
