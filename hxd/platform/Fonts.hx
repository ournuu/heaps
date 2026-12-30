package hxd.platform;

@:access(hxd.res.FontBuilder)
@:access(h2d.Font)
@:access(h2d.Tile)
class Fonts {
	public static function buildResource(path:String, size:Int, options:hxd.res.FontBuilder.FontBuildOptions) : h2d.Font {
		#if js
		var name = "R_" + ~/[^A-Za-z0-9_]/g.replace(path, "_");
		return hxd.res.FontBuilder.getFont(name,size,options);
		#else
		throw "Not implemented for this platform";
		#end
	}

	#if js
	public static function build(builder:hxd.res.FontBuilder) : h2d.Font {
		var font = builder.font, options = builder.options, innerTex = builder.innerTex;
		var bmp = js.Browser.document.createCanvasElement();
		var ctx = bmp.getContext2d();
		ctx.font = '${font.size}px ${font.name}';
		ctx.textAlign = 'left';
		// bottom textBaseline is the baseline with least difference between browsers
		ctx.textBaseline = 'bottom'; // important!

		font.lineHeight = 0;
		var surf = 0;
		var sizes = [];
		// get approx height of font including descent
		var h = getFontHeight(font, 'MgO0pj');
		// arbritrary safety margin used to ensure that char doesn't get scrambled, probably due to messed up text metrics
		var xMarg = 10;
		for( i in 0...options.chars.length ) {
			var textChar = options.chars.charAt(i);
			var w = Math.ceil(ctx.measureText(textChar).width) + 1;
			if( w == 1 ) continue;
			surf += (w + 1 + xMarg) * (h + 1);
			if( h > font.lineHeight )
				font.lineHeight = h;
			sizes[i] = { w:w, h:h };
		}
		var side = Math.ceil( Math.sqrt(surf) );
		var width = 1;
		while( side > width )
			width <<= 1;
		var height = width;
		while( width * height >> 1 > surf )
			height >>= 1;

		if( innerTex != null ) {
			width = innerTex.width;
			height = innerTex.height;
		}

		var all, done;
		do {
			done = true;
			// this will reset the content and stats
			bmp.width = width;
			bmp.height = height;
			ctx.font = '${font.size}px ${font.name}';
			ctx.textAlign = 'left';
			ctx.textBaseline = 'bottom'; // important!
			ctx.fillStyle = 'red';
			font.glyphs = new Map();
			all = [];
			var x = 0, y = 0, lineH = 0;
			for( i in 0...options.chars.length ) {
				var size = sizes[i];
				if( size == null ) continue;
				var w = size.w + xMarg;
				var h = size.h;
				if( h > lineH ) lineH = h;
				// Whatever the first character is it will always have x and y value 0
				if( x + w > width || i == 0) {
					x = 0;
					y += lineH + 1;
				}
				// no space, resize
				if( y + h > height ) {
					done = false;
					height <<= 1;
					break;
				}
				ctx.fillStyle = 'black';
				ctx.globalAlpha = 0.0;
				ctx.fillRect(x, y, w, h);
				ctx.globalAlpha = 1.0;
				ctx.fillStyle = 'white';
				ctx.fillText(options.chars.charAt(i), x, y);
				// Since we're using bottom textBaseline we need to subtract the height from the y position
				var t = new h2d.Tile(innerTex, x, y-h, w - 1, h - 1);
				all.push(t);
				font.glyphs.set(options.chars.charCodeAt(i), new h2d.Font.FontChar(t,w - (1 + xMarg)));
				// next element
				x += w + 1;
			}
		} while ( !done );

		var rbmp = hxd.BitmapData.fromNative(ctx);
		if( innerTex == null ) {
			innerTex = builder.innerTex = h3d.mat.Texture.fromBitmap( rbmp );
			font.tile = h2d.Tile.fromTexture(innerTex);
			for( t in all )
				t.setTexture(innerTex);
			innerTex.realloc = builder.build;
		} else {
			innerTex.uploadBitmap(rbmp);
		}
		return font;
	}

	static function getFontHeight(font:h2d.Font, chars:String) {
		var body = js.Browser.document.body;
		var dummy = js.Browser.document.createElement('div');
		var dummyText = js.Browser.document.createTextNode(chars);
		dummy.appendChild(dummyText);
		dummy.style.fontSize = font.size + 'px';
		dummy.style.fontFamily = font.name;
		body.appendChild(dummy);
		var result = dummy.offsetHeight;
		body.removeChild(dummy);
		return result;
	}

	#else
	public static function build(builder:hxd.res.FontBuilder) : h2d.Font {
		throw "Font building not supported on this platform";
	}
	#end
}
