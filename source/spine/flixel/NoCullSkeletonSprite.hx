package spine.flixel;

import flixel.FlxCamera;
import flixel.math.FlxPoint;
import flixel.math.FlxRect;
import spine.SkeletonData;
import spine.animation.AnimationStateData;
import spine.flixel.SkeletonMesh;
using flixel.util.FlxColorTransformUtil;

/**
 * A `SkeletonSprite` whose own on-screen bounding box is ignored, so the whole
 * character keeps rendering even when it is panned far off the default camera.
 *
 * In addition, every attachment mesh uses `NoCullSkeletonMesh`, which bypasses
 * Flixel's per-mesh viewport culling. Without this, FlxCamera.drawTriangles ->
 * FlxDrawTrianglesItem.addTriangles culls an entire Region/MeshAttachment as
 * soon as its screen bounds leave the camera, so zooming or dragging a large
 * skeleton makes random parts ("hair", "weapon", "limb") disappear.
 *
 * Used by the Spine Viewer editor, the story player, and Lua-created gameplay
 * sprites (makeSpineSprite in psychlua/SpineFunctions.hx). Plain SkeletonSprite
 * keeps Flixel's default culling.
 */
class NoCullSkeletonSprite extends SkeletonSprite
{
	public function new(skeletonData:SkeletonData, animationStateData:AnimationStateData = null)
	{
		super(skeletonData, animationStateData);
	}

	override public function isOnScreen(?camera:FlxCamera):Bool
	{
		return true;
	}

	override function getFlixelMeshFromRendererAttachment(region:Dynamic)
	{
		if (region.rendererObject == null)
		{
			var skeletonMesh:NoCullSkeletonMesh = new NoCullSkeletonMesh();
			region.rendererObject = skeletonMesh;
			skeletonMesh.exists = false;
			_meshes.push(skeletonMesh);
		}
		return region.rendererObject;
	}
}

/**
 * SkeletonMesh that passes an effectively unbounded cameraBounds to
 * FlxDrawTrianglesItem.addTriangles, so attachments are never culled by
 * Flixel's viewport overlap test at any zoom or screen position.
 */
class NoCullSkeletonMesh extends SkeletonMesh
{
	static var ALL_BOUNDS:FlxRect = new FlxRect(-1000000, -1000000, 2000000, 2000000);
	var _tmpPoint:FlxPoint = FlxPoint.get();

	override public function draw():Void
	{
		if (alpha == 0 || graphic == null || vertices == null)
			return;

		for (camera in getCamerasLegacy())
		{
			if (!camera.visible || !camera.exists)
				continue;

			getScreenPosition(_tmpPoint, camera).subtractPoint(offset);
			#if !flash
			var isColored:Bool = (colors != null && colors.length != 0);
			var hasColorOffsets:Bool = (colorTransform != null && colorTransform.hasRGBAOffsets());
			isColored = isColored || (colorTransform != null && colorTransform.hasRGBMultipliers());
			var drawItem = camera.startTrianglesBatch(graphic, antialiasing, isColored, blend, hasColorOffsets, shader);
			drawItem.addTriangles(vertices, indices, uvtData, colors, _tmpPoint, ALL_BOUNDS, colorTransform);
			#else
			camera.drawTriangles(graphic, vertices, indices, uvtData, colors, _tmpPoint, blend, repeat, antialiasing);
			#end
		}
	}
}
