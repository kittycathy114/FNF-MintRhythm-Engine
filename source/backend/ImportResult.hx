package backend;

/** 导入结果 */
class ImportResult
{
	public function new() {}
	public var success:Bool = false;
	public var errorMsg:String = '';
	public var loadedSections:Array<String> = [];
	public var skippedSections:Array<String> = [];
	public var appliedFieldCount:Int = 0;
	public var typeMismatchCount:Int = 0; // 因类型不匹配而跳过的字段数
	public var needsRestart:Bool = false; // 是否包含需重启游戏才生效的独立存档
	public var parsedObj:Dynamic = null; // 单次解码结果，供 applyImport 复用
	public var appliedPrefsCount:Int = 0; // prefs 分区实际写入字段数
	public var skippedPrefsCount:Int = 0; // prefs 分区因字段不存在/类型不符跳过的字段数
}
