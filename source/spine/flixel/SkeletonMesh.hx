/******************************************************************************
 * Spine Runtimes License Agreement
 * Last updated April 5, 2025. Replaces all prior versions.
 *
 * Copyright (c) 2013-2025, Esoteric Software LLC
 *
 * Integration of the Spine Runtimes into software or otherwise creating
 * derivative works of the Spine Runtimes is permitted under the terms and
 * conditions of Section 2 of the Spine Editor License Agreement:
 * http://esotericsoftware.com/spine-editor-license
 *
 * Otherwise, it is permitted to integrate the Spine Runtimes into software
 * or otherwise create derivative works of the Spine Runtimes (collectively,
 * "Products"), provided that each user of the Products must obtain their own
 * Spine Editor license and redistribution of the Products in any form must
 * include this license and copyright notice.
 *
 * THE SPINE RUNTIMES ARE PROVIDED BY ESOTERIC SOFTWARE LLC "AS IS" AND ANY
 * EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED
 * WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE
 * DISCLAIMED. IN NO EVENT SHALL ESOTERIC SOFTWARE LLC BE LIABLE FOR ANY
 * DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES
 * (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES,
 * BUSINESS INTERRUPTION, OR LOSS OF USE, DATA, OR PROFITS) HOWEVER CAUSED AND
 * ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT
 * (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF
 * THE SPINE RUNTIMES, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
 *****************************************************************************/

package spine.flixel;

import flixel.FlxStrip;
import openfl.Vector;

/**
 * Project in-tree override of spine-haxe's SkeletonMesh.
 *
 * Spine attachment UVs and triangle indices are immutable after creation, yet
 * the stock SkeletonSprite.renderMeshes() rebuilds `Vector.ofArray(...)` for both
 * on EVERY attachment EVERY frame. With several 150+ attachment skeletons on
 * screen that produces thousands of short-lived vectors per frame and heavy GC
 * pauses. Caching the vectors per attachment eliminates those allocations
 * without changing draw order, culling, or visual output.
 */
class SkeletonMesh extends FlxStrip
{
	var cachedUvsSource:Array<Float> = null;
	var cachedIndicesSource:Array<Int> = null;
	var cachedUvs:Vector<Float> = null;
	var cachedIndices:Vector<Int> = null;

	/** Creates an uninitialized SkeletonMesh. */
	public function new()
	{
		super();
	}

	/** Reuse the Vector copies for static attachment UVs / triangle indices. */
	public function setStaticGeometry(uvs:Array<Float>, indices:Array<Int>):Void
	{
		if (uvs != cachedUvsSource)
		{
			cachedUvsSource = uvs;
			cachedUvs = (uvs != null) ? Vector.ofArray(uvs) : null;
		}
		if (indices != cachedIndicesSource)
		{
			cachedIndicesSource = indices;
			cachedIndices = (indices != null) ? Vector.ofArray(indices) : null;
		}
		uvtData = cachedUvs;
		this.indices = cachedIndices;
	}

	/** Only touch FlxSprite color/alpha setters (and colorTransform) when changed. */
	public function applyTint(tint:Int, a:Float):Void
	{
		if (color != tint) color = tint;
		if (alpha != a) alpha = a;
	}
}
