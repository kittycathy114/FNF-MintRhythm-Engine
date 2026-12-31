import spine.BinaryInput;
import spine.SkeletonBinary;
import spine.SkeletonData;
import spine.Skin;
import spine.Sequence;
import spine.attachments.AttachmentLoader;
import spine.attachments.BoundingBoxAttachment;
import spine.attachments.ClippingAttachment;
import spine.attachments.MeshAttachment;
import spine.attachments.PathAttachment;
import spine.attachments.PointAttachment;
import spine.attachments.RegionAttachment;
import spine.attachments.AtlasAttachmentLoader;
import spine.atlas.TextureAtlas;
import spine.atlas.TextureAtlasPage;
import spine.atlas.TextureAtlasRegion;
import spine.atlas.TextureLoader;

class NullAttachmentLoader implements AttachmentLoader {
	public function new() {}

	public function newRegionAttachment(skin:Skin, name:String, path:String, sequence:Sequence):RegionAttachment {
		return null;
	}

	public function newMeshAttachment(skin:Skin, name:String, path:String, sequence:Sequence):MeshAttachment {
		return null;
	}

	public function newBoundingBoxAttachment(skin:Skin, name:String):BoundingBoxAttachment {
		return null;
	}

	public function newPathAttachment(skin:Skin, name:String):PathAttachment {
		return null;
	}

	public function newPointAttachment(skin:Skin, name:String):PointAttachment {
		return null;
	}

	public function newClippingAttachment(skin:Skin, name:String):ClippingAttachment {
		return null;
	}
}

class NoopTextureLoader implements TextureLoader {
	public function new() {}
	public function loadPage(page:TextureAtlasPage, path:String):Void {}
	public function loadRegion(region:TextureAtlasRegion):Void {}
	public function unloadPage(page:TextureAtlasPage):Void {}
}

class CheckSkel {
	static function main() {
		var args = Sys.args();
		if (args.length < 1) {
			Sys.println("usage: CheckSkel <file.skel> [file.atlas]");
			Sys.exit(64);
		}

		var path = args[0];
		var atlasPath = args.length >= 2 ? args[1] : ~/\.skel$/i.replace(path, ".atlas");
		var bytes = sys.io.File.getBytes(path);
		var atlasText = sys.io.File.getContent(atlasPath);
		var atlas = new TextureAtlas(atlasText, new NoopTextureLoader());
		var binary = new SkeletonBinary(new AtlasAttachmentLoader(atlas));
		var data:SkeletonData = binary.readSkeletonData(bytes);
		var consumed = BinaryInput.lastIndex;

		Sys.println('version=${data.version}');
		Sys.println('bytes=${bytes.length} consumed=${consumed} trailing=${bytes.length - consumed}');
		Sys.println('bones=${data.bones.length} slots=${data.slots.length} skins=${data.skins.length} animations=${data.animations.length}');
		Sys.println('ik=${data.ikConstraints.length} transform=${data.transformConstraints.length} path=${data.pathConstraints.length} physics=${data.physicsConstraints.length}');
		var timelineCount = 0;
		for (animation in data.animations) timelineCount += animation.timelines.length;
		Sys.println('timelines=${timelineCount}');
		sys.io.File.saveContent("physics-ranges.json", haxe.Json.stringify(BinaryInput.ranges));

		if (consumed != bytes.length) Sys.exit(2);
	}
}
