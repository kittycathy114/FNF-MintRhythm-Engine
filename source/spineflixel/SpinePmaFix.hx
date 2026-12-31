package spineflixel;

import openfl.display.BitmapData;
import openfl.utils.ByteArray;

/**
 * Converts a premultiplied-alpha atlas page into straight (un-premultiplied)
 * RGBA so it can be rendered with OpenFL/Flixel's BlendMode.NORMAL.
 *
 * SpineTexture.toFlixelBlending() ignores TextureAtlasPage.pma and always maps
 * BlendMode.normal to BlendMode.NORMAL (SRC_ALPHA, ONE_MINUS_SRC_ALPHA).
 * Feeding a premultiplied texture into that blend mode multiplies RGB by alpha
 * a second time, producing dark outlines around every skeletal attachment.
 *
 * Includes a conservative detector: if the bitmap is already straight alpha
 * (or Lime already un-premultiplied it on decode), nothing is modified.
 */
class SpinePmaFix
{
	public static function unpremultiplyIfNeeded(bmp:BitmapData):Void
	{
		// Never let a platform-specific pixel access failure break character loading;
		// worst case the page keeps its premultiplied data (dark edges only).
		try
		{
			unpremultiplyImpl(bmp);
		}
		catch (e:Dynamic)
		{
			trace('SpinePmaFix skipped (pixel access unavailable): ' + Std.string(e));
		}
	}

	static function unpremultiplyImpl(bmp:BitmapData):Void
	{
		if (bmp == null || !bmp.readable)
			return;
		var bytes:ByteArray = bmp.getPixels(bmp.rect);
		if (bytes == null)
			return;
		var len:Int = Std.int(bytes.length);
		if (len < 16)
			return;

		// Sample semi-transparent pixels: premultiplied data has max(R,G,B) <= A.
		var total:Int = 0;
		var pmaHits:Int = 0;
		var sampleStep:Int = Std.int(len / 4 / 20000);
		if (sampleStep < 1) sampleStep = 1;
		var byteStep:Int = sampleStep * 4;
		var i:Int = 0;
		while (i + 3 < len)
		{
			var a:Int = bytes[i];
			if (a > 8 && a < 248)
			{
				total++;
				var r:Int = bytes[i + 1];
				var g:Int = bytes[i + 2];
				var b:Int = bytes[i + 3];
				var mx:Int = r > g ? (r > b ? r : b) : (g > b ? g : b);
				if (mx <= a + 2)
					pmaHits++;
			}
			i += byteStep;
		}
		if (total < 32 || (pmaHits / total) < 0.85)
			return;

		// ARGB32 byte order from BitmapData.getPixels: [A, R, G, B]
		var pixelCount:Int = Std.int(len / 4);
		for (p in 0...pixelCount)
		{
			var off:Int = p * 4;
			var alpha:Int = bytes[off];
			if (alpha == 0)
			{
				bytes[off + 1] = 0;
				bytes[off + 2] = 0;
				bytes[off + 3] = 0;
			}
			else if (alpha < 255)
			{
				var half:Int = alpha >> 1;
				bytes[off + 1] = clamp255(Std.int((bytes[off + 1] * 255 + half) / alpha));
				bytes[off + 2] = clamp255(Std.int((bytes[off + 2] * 255 + half) / alpha));
				bytes[off + 3] = clamp255(Std.int((bytes[off + 3] * 255 + half) / alpha));
			}
		}
		bytes.position = 0;
		bmp.setPixels(bmp.rect, bytes);
	}

	static inline function clamp255(v:Int):Int
	{
		return v > 255 ? 255 : (v < 0 ? 0 : v);
	}
}
