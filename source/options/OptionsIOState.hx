package options;

import backend.ClientPrefs;
import backend.ExportConfig;
import backend.ImportResult;
import backend.Language;
import backend.Paths;
import backend.MusicBeatState;
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.text.FlxText;
import flixel.util.FlxTimer;
import lime.system.Clipboard;
import sys.FileSystem;
import sys.io.File;
import states.editors.content.FileDialogHandler;
import flash.net.FileFilter;
import haxe.ui.Toolkit;
import haxe.ui.core.Screen;
import haxe.ui.core.Component;
import haxe.ui.components.Button;
import haxe.ui.components.CheckBox;
import haxe.ui.components.Label;
import haxe.ui.components.TextArea;
import haxe.ui.containers.Box;
import haxe.ui.containers.HBox;
import haxe.ui.containers.VBox;
import haxe.ui.containers.ScrollView;
import haxe.ui.constants.ScrollMode;
import haxe.ui.events.MouseEvent as UIMouseEvent;
import haxe.ui.events.UIEvent;
import haxe.ui.focus.FocusManager;

/**
 * 设置备份与恢复界面（HaxeUI 版）。
 * 布局、裁剪与滚动交由 HaxeUI，Flixel 仅负责底层背景与标题。
 */
class OptionsIOState extends MusicBeatState
{
	static inline var C_BG:Int = 0xFF12141A;
	static inline var C_TEXT:Int = 0xFFF2F5FA;
	static inline var C_MUTED:Int = 0xFFAAB3C2;
	static inline var C_ACCENT:Int = 0xFFD8B25C;
	static inline var C_SUCCESS:Int = 0xFF52AD70;
	static inline var C_DANGER:Int = 0xFFC25C5C;
	static inline var PREVIEW_MAX_CHARS:Int = 4000;
	static inline var MAX_AUTO_SNAPSHOTS:Int = 5;

	var exportConfig:ExportConfig = new ExportConfig();
	var exportResultText:String = '';
	var exportFormatIdx:Int = 0;
	var importRawText:String = '';
	var importPreview:ImportResult = null;
	var importParsedObj:Dynamic = null;
	var importSectionsEnabled:Map<String, Bool> = [];
	var gameClipboard:String = '';
	var curTab:String = 'export';

	var ui:Array<Component> = [];
	var dialogUi:Array<Component> = [];
	var dialogSeq:Int = 0; // 每次 pushDialog 自增，用于判断回调是否已打开新弹窗
	var hintText:FlxText;
	var shellRoot:Box;
	var exportPage:Box;
	var importPage:Box;
	var formatButtons:Array<Button> = [];
	var exportTabBtn:Button;
	var importTabBtn:Button;
	var exportArea:TextArea;
	var importArea:TextArea;
	var parseResultLabel:Label;
	var importSectionBox:VBox;
	var importConfirmBtn:Button;
	var importCancelBtn:Button;
	var _fileDlg:FileDialogHandler;

	static var SECTION_KEYS:Array<String> = ['prefs', 'keyboard', 'gamepad', 'mobile', 'gameplay', 'scores', 'achievements', 'saves'];
	static var SECTION_LABELS:Array<String> = ['io_sec_prefs', 'io_sec_keyboard', 'io_sec_gamepad', 'io_sec_mobile', 'io_sec_gameplay', 'io_sec_scores', 'io_sec_achievements', 'io_sec_saves'];

	public function new()
	{
		super();
	}

	override function create()
	{
		super.create();
		FlxG.mouse.visible = true;
		initToolkit();
		initTheme();
		migrateLegacyBackups();

		var bg:FlxSprite = new FlxSprite().makeGraphic(Std.int(FlxG.width), Std.int(FlxG.height), C_BG);
		add(bg);
		var header:FlxText = new FlxText(60, 10, FlxG.width - 260, Language.get('settings_io_title'), 28);
		header.setFormat(Paths.font(Language.get('game_font')), 28, C_TEXT, LEFT, flixel.text.FlxTextBorderStyle.OUTLINE, flixel.util.FlxColor.BLACK);
		header.borderSize = 2;
		add(header);
		hintText = new FlxText(60, FlxG.height - 26, FlxG.width - 120, Language.get('io_hint'), 16);
		hintText.setFormat(Paths.font(Language.get('game_font')), 16, C_MUTED, LEFT, flixel.text.FlxTextBorderStyle.OUTLINE, flixel.util.FlxColor.BLACK);
		hintText.borderSize = 1;
		add(hintText);

		buildShell();
		buildExportPanel();
		buildImportPanel();
		switchTab('export');
		// 同步完成布局与显示刷新，再一次性显示整页，避免转场帧出现「有底色无文字」
		if (shellRoot != null)
		{
			shellRoot.syncComponentValidation(false);
			shellRoot.hidden = false;
			syncUI();
		}
	}

	override function destroy()
	{
		clearDialog();
		clearUI();
		super.destroy();
	}

	function initToolkit():Void
	{
		if (!Toolkit.initialized)
		{
			Toolkit.autoScale = false;
			Toolkit.init();
		}
		FocusManager.instance.autoFocus = false;
	}

	function initTheme():Void
	{
		var font:String = Paths.font(Language.get('game_font'));
		Toolkit.styleSheet.parse('
			.io-btn { font-name: ${font}; font-size: 18px; background: #2E3645 #2E3645 vertical; color: #F2F5FA; border: 1px solid #4A5468; border-radius: 6px; filter: none; }
			.io-btn .label { color: #F2F5FA; }
			.io-btn:hover { background: #3A4458 #3A4458 vertical; border-color: #6C7891; }
			.io-btn:down { background: #252C38 #252C38 vertical; }
			.io-btn.accent { background: #D8B25C #D8B25C vertical; border-color: #E3C071; }
			.io-btn.accent .label { color: #1A1D24; }
			.io-btn.accent:hover { background: #E4C172 #E4C172 vertical; }
			.io-btn.accent:down { background: #C19D4C #C19D4C vertical; }
			.io-btn.danger { background: #C25C5C #C25C5C vertical; border-color: #D16B6B; }
			.io-btn.danger .label { color: #FFFFFF; }
			.io-btn.danger:hover { background: #D06A6A #D06A6A vertical; }
			.io-btn.danger:down { background: #A94C4C #A94C4C vertical; }
			.io-btn.success { background: #52AD70 #52AD70 vertical; border-color: #62BD80; }
			.io-btn.success .label { color: #FFFFFF; }
			.io-btn.success:hover { background: #61BC7F #61BC7F vertical; }
			.io-btn.success:down { background: #42935E #42935E vertical; }
			.io-tab { font-name: ${font}; font-size: 20px; background: #1A1F29 #1A1F29 vertical; color: #AAB3C2; border: 1px solid #3E4759; border-bottom-size: 1px; border-bottom-color: #3E4759; border-top-left-radius: 6px; border-top-right-radius: 6px; border-bottom-left-radius: 0px; border-bottom-right-radius: 0px; filter: none; }
			.io-tab .label { color: #AAB3C2; }
			.io-tab:hover { background: #252C38 #252C38 vertical; border-color: #4A5468; }
			.io-tab:hover .label { color: #F2F5FA; }
			.io-tab.io-tab-active { background: #202531 #202531 vertical; border-bottom-size: 3px; border-bottom-color: #D8B25C; }
			.io-tab.io-tab-active .label { color: #E3C071; }
			.io-tab-baseline { background-color: #3E4759; }
			.io-panel { background-color: #202531; border: 1px solid #3E4759; border-radius: 6px; }
			.io-panel-head { background-color: #272E3C; border: 1px solid #3E4759; border-radius: 6px; }
			.io-gold-line { background-color: #D8B25C; }
			.io-textarea { font-name: ${font}; font-size: 15px; color: #F2F5FA; background-color: #161B24; border: 1px solid #4A5468; border-radius: 6px; padding: 6px; }
			.io-textarea:active { border-color: #D8B25C; }
			.io-scroll { background-color: #1A1F29; border: 1px solid #3E4759; border-radius: 6px; }
			.io-scroll .scrollview-contents { background-color: none; }
			.io-scroll .scroll { background-color: #141820; border: none; border-radius: 3px; }
			.io-scroll .scroll .button { background-color: #D8B25C; border: none; border-radius: 3px; filter: none; opacity: 0.85; }
			.io-scroll .scroll .button:hover { background-color: #E4C172; opacity: 1; }
			.io-scroll .vertical-scroll { border-left: 1px solid #3E4759; }
			.io-scroll .horizontal-scroll { border-top: 1px solid #3E4759; }
			.io-row { background-color: #252B38; border: 1px solid #3E4759; border-radius: 6px; pointer-events: true; cursor: pointer; }
			.io-row:hover { background-color: #344054; border-color: #D8B25C; }
			.io-row:down { background-color: #3B4A63; border-color: #E3C071; }
			.io-overlay { background-color: #000000; background-opacity: 0.88; }
			.io-checkbox { background-color: #202531; border-color: #4A5468; }
			.io-checkbox:selected { background-color: #52AD70; border-color: #62BD80; }
			.io-label { font-name: ${font}; font-size: 18px; color: #F2F5FA; }
			.io-dialog-title { font-size: 22px; }
			.io-muted { color: #AAB3C2; }
			.io-gold { color: #E3C071; }
			.io-green { color: #6BC488; }
			.io-red { color: #E07A7A; }
		');
	}

	function track(comp:Component):Component
	{
		ui.push(comp);
		Screen.instance.addComponent(comp);
		return comp;
	}

	/** Flixel 后端 FlxInputText 默认 selectionColor 为黑色，在深色输入框里几乎看不见 */
	function styleTextSelection(area:TextArea):Void
	{
		#if (haxeui_flixel && flixel >= "5.9.0")
		try
		{
			var ti = area.getTextInput();
			@:privateAccess var flxInput:flixel.text.FlxInputText = ti.tf;
			flxInput.selectionColor = 0xFF4E79C4; // 明显蓝色选中高亮
			flxInput.selectedTextColor = 0xFFFFFFFF;
			flxInput.caretColor = 0xFFE3C071;
		}
		catch (e:Dynamic) {}
		#end
	}

	/** 强制同步完成全屏 HaxeUI 布局与文字/样式显示，避免任何操作出现跨帧闪烁 */
	function syncUI():Void
	{
		try
		{
			for (c in Screen.instance.rootComponents)
				c.syncComponentValidation(false);
		}
		catch (e:Dynamic) {}
	}

	/** Box 的 DefaultLayout 会把子项重排到 (0,0)；绝对定位的子项必须关闭 includeInLayout */
	function abs(comp:Component):Component
	{
		comp.includeInLayout = false;
		return comp;
	}

	function clearUI():Void
	{
		for (c in ui)
		{
			try Screen.instance.removeComponent(c) catch (e:Dynamic) {}
			try c.destroy() catch (e:Dynamic) {}
		}
		ui = [];
	}

	function clearDialog():Void
	{
		for (c in dialogUi)
		{
			ui.remove(c);
			try Screen.instance.removeComponent(c) catch (e:Dynamic) {}
			try c.destroy() catch (e:Dynamic) {}
		}
		dialogUi = [];
		syncUI(); // 弹窗移除后立即同步刷新底层，避免底层滞后一帧
	}

	function makeButton(text:String, style:String, cb:Void->Void):Button
	{
		var b:Button = new Button();
		b.text = text;
		b.allowFocus = false;
		b.addClass('io-btn');
		if (style != '') b.addClass(style);
		b.registerEvent(UIMouseEvent.CLICK, function(_) cb());
		return b;
	}

	function makeLabel(text:String, cls:String = ''):Label
	{
		var l:Label = new Label();
		l.text = text;
		l.addClass('io-label');
		if (cls != '') l.addClass(cls);
		return l;
	}

	function makeRowPanel():HBox
	{
		var box:HBox = new HBox();
		box.addClass('io-panel');
		box.padding = 0;
		box.horizontalSpacing = 0;
		return box;
	}

	function makePanel(title:String):VBox
	{
		var box:VBox = new VBox();
		box.addClass('io-panel');
		box.padding = 0;
		box.verticalSpacing = 0;
		if (title != null)
		{
			var head:Box = new Box();
			head.addClass('io-panel-head');
			head.height = 30;
			var line:Box = new Box();
			line.addClass('io-gold-line');
			line.height = 3;
			head.addComponent(abs(line));
			var lbl:Label = makeLabel(title, 'io-gold');
			lbl.x = 12; lbl.y = 8;
			head.addComponent(abs(lbl));
			box.addComponent(head);
		}
		return box;
	}

	function buildShell():Void
	{
		// Box 不自动重排子项，绝对坐标才生效；VBox/HBox 只用于内部一行/一列的自动排布
		var root:Box = new Box();
		root.width = FlxG.width;
		root.height = FlxG.height;
		root.hidden = true;
		shellRoot = root;
		track(root);

		var top:HBox = new HBox();
		top.x = 60; top.y = 62;
		top.width = 1160; top.height = 46;
		top.horizontalSpacing = 0; // 选项卡紧贴成一组
		exportTabBtn = makeButton(Language.get('io_export'), 'io-tab', function() switchTab('export'));
		exportTabBtn.width = 160; exportTabBtn.height = 44;
		importTabBtn = makeButton(Language.get('io_import'), 'io-tab', function() switchTab('import'));
		importTabBtn.width = 160; importTabBtn.height = 44;
		var spacer:Box = new Box();
		spacer.percentWidth = 100;
		var exitBtn:Button = makeButton(Language.get('io_exit'), '', backToOptions);
		exitBtn.width = 90; exitBtn.height = 44;
		top.addComponent(exportTabBtn);
		top.addComponent(importTabBtn);
		top.addComponent(spacer);
		top.addComponent(exitBtn);
		root.addComponent(abs(top));

		// 选项卡基线：从标签右缘延伸到退出按钮左侧，形成完整选项卡栏
		var baseline:Box = new Box();
		baseline.addClass('io-tab-baseline');
		baseline.x = 60 + 320; baseline.y = 62 + 44;
		baseline.width = 1160 - 320 - 90 - 16;
		baseline.height = 1;
		root.addComponent(abs(baseline));

		exportPage = new Box();
		exportPage.x = 60; exportPage.y = 120;
		exportPage.width = 1160; exportPage.height = FlxG.height - 150;
		root.addComponent(abs(exportPage));

		importPage = new Box();
		importPage.x = 60; importPage.y = 120;
		importPage.width = 1160; importPage.height = FlxG.height - 150;
		root.addComponent(abs(importPage));
	}

	function makeSectionCard(key:String, labelKey:String, detail:String, checked:Bool, onToggle:Bool->Void):HBox
	{
		var card:HBox = makeRowPanel();
		card.width = 279; card.height = 56;
		card.horizontalSpacing = 10;
		var cb:CheckBox = new CheckBox();
		cb.selected = checked;
		cb.allowFocus = false;
		cb.width = 44; cb.height = 44;
		cb.verticalAlign = 'center';
		cb.addClass('io-checkbox');
		cb.registerEvent(UIEvent.CHANGE, function(_) onToggle(cb.selected));
		card.addComponent(cb);
		var texts:VBox = new VBox();
		texts.verticalAlign = 'center';
		texts.verticalSpacing = 2;
		texts.addComponent(makeLabel(Language.get(labelKey)));
		texts.addComponent(makeLabel(detail, 'io-muted'));
		card.addComponent(texts);
		return card;
	}

	function buildExportPanel():Void
	{
		var secTitle:Label = makeLabel(Language.get('io_export_sections'), 'io-gold');
		secTitle.x = 0; secTitle.y = 0;
		exportPage.addComponent(abs(secTitle));

		var main:HBox = new HBox();
		main.x = 0; main.y = 32;
		main.horizontalSpacing = 20;
		main.width = 1160;
		var left:VBox = new VBox();
		left.width = 570; left.verticalSpacing = 12;
		var right:VBox = new VBox();
		right.width = 570; right.verticalSpacing = 12;

		for (r in 0...Std.int(SECTION_KEYS.length / 2))
		{
			var i:Int = r * 2;
			var key:String = SECTION_KEYS[i];
			var key2:String = SECTION_KEYS[i + 1];
			var row:HBox = new HBox();
			row.horizontalSpacing = 12;
			row.addComponent(makeSectionCard(key, SECTION_LABELS[i], getExportSectionDetail(key), getSectionInclude(key), function(v) setSectionInclude(key, v)));
			row.addComponent(makeSectionCard(key2, SECTION_LABELS[i + 1], getExportSectionDetail(key2), getSectionInclude(key2), function(v) setSectionInclude(key2, v)));
			left.addComponent(row);
		}

		right.addComponent(makeLabel(Language.get('io_export_format'), 'io-gold'));
		var fmtNames:Array<String> = ['io_fmt_json', 'io_fmt_b64', 'io_fmt_zlib'];
		var fmtVals:Array<String> = ['json', 'base64', 'zlib'];
		for (i in 0...3)
		{
			var idx:Int = i;
			var b:Button = makeButton(Language.get(fmtNames[i]), '', function() {
				exportFormatIdx = idx;
				exportConfig.format = fmtVals[idx];
				refreshFormatCards();
			});
			b.width = 570; b.height = 40;
			right.addComponent(b);
			formatButtons.push(b);
		}
		refreshFormatCards();

		var preview:VBox = makePanel(Language.get('io_export_preview'));
		preview.width = 570; preview.height = 120;
		exportArea = new TextArea();
		exportArea.width = 558; exportArea.height = 80;
		exportArea.text = Language.get('io_paste_here');
		exportArea.addClass('io-textarea');
		styleTextSelection(exportArea);
		preview.addComponent(exportArea);
		right.addComponent(preview);

		main.addComponent(left);
		main.addComponent(right);
		exportPage.addComponent(abs(main));

		var bar:HBox = new HBox();
		bar.x = 0; bar.y = FlxG.height - 96 - 120;
		bar.horizontalSpacing = 12;
		bar.width = 1160;
		var actions:Array<{label:String, style:String, cb:Void->Void}> = [
			{label: Language.get('io_generate'), style: 'accent', cb: onGenerate},
			{label: Language.get('io_copy'), style: '', cb: onCopy},
			{label: Language.get('io_save_file'), style: '', cb: onSaveToFile}
		];
		#if desktop
		actions.push({label: Language.get('io_choose_path'), style: '', cb: onChooseSavePath});
		#end
		for (a in actions)
		{
			var b:Button = makeButton(a.label, a.style, a.cb);
			b.percentWidth = 100;
			b.height = 44;
			bar.addComponent(b);
		}
		exportPage.addComponent(abs(bar));
	}

	function refreshFormatCards():Void
	{
		for (i in 0...formatButtons.length)
		{
			formatButtons[i].removeClass('accent');
			if (i == exportFormatIdx) formatButtons[i].addClass('accent');
		}
		syncUI();
	}

	function buildImportPanel():Void
	{
		var card:VBox = makePanel(Language.get('io_paste_here'));
		card.x = 0; card.y = 0;
		card.width = 1160;
		importArea = new TextArea();
		importArea.width = 1140; importArea.height = 62;
		importArea.addClass('io-textarea');
		styleTextSelection(importArea);
		card.addComponent(importArea);
		importPage.addComponent(abs(card));

		var row:HBox = new HBox();
		row.x = 0; row.y = 114;
		row.horizontalSpacing = 10;
		row.width = 1160;
		var acts:Array<{label:String, style:String, cb:Void->Void}> = [
			{label: Language.get('io_paste_btn'), style: 'accent', cb: onPaste},
			{label: Language.get('io_clear'), style: '', cb: onClearImport},
			{label: Language.get('io_parse'), style: 'success', cb: runImportParse},
			{label: Language.get('io_choose_file'), style: '', cb: onChooseImportFile},
			{label: Language.get('io_backup_list'), style: '', cb: showBackupList}
		];
		for (a in acts)
		{
			var b:Button = makeButton(a.label, a.style, a.cb);
			b.percentWidth = 100; b.height = 44;
			row.addComponent(b);
		}
		importPage.addComponent(abs(row));

		parseResultLabel = makeLabel('');
		parseResultLabel.x = 0; parseResultLabel.y = 170;
		parseResultLabel.width = 1160;
		importPage.addComponent(abs(parseResultLabel));

		var scroll:ScrollView = new ScrollView();
		scroll.x = 0; scroll.y = 202;
		scroll.width = 1160; scroll.height = 100;
		scroll.addClass('io-scroll');
		scroll.scrollMode = ScrollMode.INERTIAL;
		importSectionBox = new VBox();
		importSectionBox.width = 1130;
		importSectionBox.verticalSpacing = 6;
		scroll.addComponent(importSectionBox);
		importPage.addComponent(abs(scroll));

		var bar:HBox = new HBox();
		bar.x = 0; bar.y = FlxG.height - 96 - 120;
		bar.horizontalSpacing = 12;
		bar.width = 1160;
		var sp:Box = new Box();
		sp.percentWidth = 100;
		importCancelBtn = makeButton(Language.get('io_cancel'), '', clearImportPreview);
		importCancelBtn.width = 168; importCancelBtn.height = 44;
		importCancelBtn.hidden = true;
		importConfirmBtn = makeButton(Language.get('io_confirm_import'), 'danger', showConfirmDialog);
		importConfirmBtn.width = 200; importConfirmBtn.height = 44;
		importConfirmBtn.hidden = true;
		bar.addComponent(sp);
		bar.addComponent(importCancelBtn);
		bar.addComponent(importConfirmBtn);
		importPage.addComponent(abs(bar));
	}

	function switchTab(tab:String):Void
	{
		clearDialog();
		curTab = tab;
		exportTabBtn.removeClass('io-tab-active');
		importTabBtn.removeClass('io-tab-active');
		if (tab == 'export') exportTabBtn.addClass('io-tab-active');
		else importTabBtn.addClass('io-tab-active');
		exportPage.hidden = (tab != 'export');
		importPage.hidden = (tab != 'import');
		syncUI();
	}

	// ===== 业务数据逻辑（与 Flixel 版一致） =====

	function getSectionInclude(key:String):Bool
	{
		return switch (key)
		{
			case 'prefs': exportConfig.includePrefs;
			case 'keyboard': exportConfig.includeKeyboard;
			case 'gamepad': exportConfig.includeGamepad;
			case 'mobile': exportConfig.includeMobile;
			case 'gameplay': exportConfig.includeGameplay;
			case 'scores': exportConfig.includeScores;
			case 'achievements': exportConfig.includeAchievements;
			case 'saves': exportConfig.includeSaves;
			default: false;
		};
	}

	function setSectionInclude(key:String, include:Bool):Void
	{
		switch (key)
		{
			case 'prefs': exportConfig.includePrefs = include;
			case 'keyboard': exportConfig.includeKeyboard = include;
			case 'gamepad': exportConfig.includeGamepad = include;
			case 'mobile': exportConfig.includeMobile = include;
			case 'gameplay': exportConfig.includeGameplay = include;
			case 'scores': exportConfig.includeScores = include;
			case 'achievements': exportConfig.includeAchievements = include;
			case 'saves': exportConfig.includeSaves = include;
		}
	}

	function getExportSectionDetail(key:String):String
	{
		return switch (key)
		{
			case 'prefs': Std.string(Reflect.fields(ClientPrefs.data).length) + ' ' + Language.get('io_fields');
			case 'keyboard': Std.string(Lambda.count(ClientPrefs.keyBinds)) + ' ' + Language.get('io_binds');
			case 'gamepad': Std.string(Lambda.count(ClientPrefs.gamepadBinds)) + ' ' + Language.get('io_binds');
			case 'mobile': Std.string(Lambda.count(ClientPrefs.mobileBinds)) + ' ' + Language.get('io_binds');
			case 'gameplay': Std.string(Lambda.count(ClientPrefs.data.gameplaySettings)) + ' ' + Language.get('io_settings');
			case 'scores': '3 ' + Language.get('io_fields');
			case 'achievements': '2 ' + Language.get('io_fields');
			case 'saves': Language.get('io_sec_saves');
			default: '';
		};
	}

	function previewExcerpt(text:String):String
	{
		if (text == null) return '';
		if (text.length <= PREVIEW_MAX_CHARS) return text;
		var info:String = StringTools.replace(Language.get('io_preview_excerpt'), '{0}', Std.string(text.length));
		info = StringTools.replace(info, '{1}', Std.string(PREVIEW_MAX_CHARS));
		return text.substr(0, PREVIEW_MAX_CHARS) + '\n... ' + info;
	}

	function onGenerate():Void
	{
		var any = false;
		for (k in SECTION_KEYS) if (getSectionInclude(k)) any = true;
		if (!any) { showHint(Language.get('io_nothing_to_export'), C_MUTED); return; }
		exportConfig.format = ['json', 'base64', 'zlib'][exportFormatIdx];
		exportResultText = ClientPrefs.exportSettings(exportConfig);
		exportArea.text = previewExcerpt(exportResultText);
		exportArea.removeClass('io-muted');
		syncUI();
		showHint(Language.get('io_generated') + ': ' + exportResultText.length + ' ' + Language.get('io_chars'), C_MUTED);
	}

	function onCopy():Void
	{
		if (exportResultText.length == 0) { showHint(Language.get('io_nothing_to_copy'), C_MUTED); return; }
		gameClipboard = exportResultText;
		try { Clipboard.text = exportResultText; showHint(Language.get('io_copied'), C_ACCENT, 1.5); }
		catch (e:Dynamic) { showHint(Language.get('io_copied') + ' (' + Language.get('io_internal_only') + ')', C_ACCENT, 1.5); }
	}

	function ensureDir(dir:String):Void
	{
		if (!FileSystem.exists(dir))
		{
			try { FileSystem.createDirectory(dir); } catch (e:Dynamic) {}
		}
	}

	function _getSaveRootDir():String
	{
		var dir:String = Paths.settingsBackupsPath();
		ensureDir(dir);
		return dir;
	}

	function _getAutoSnapshotDir():String
	{
		var dir:String = Paths.settingsAutoBackupsPath();
		ensureDir(dir);
		return dir;
	}

	function isBackupFileName(lower:String):Bool
	{
		return (lower.startsWith('settings_') || lower.startsWith('auto_restore_'))
			&& (lower.endsWith('.json') || lower.endsWith('.b64') || lower.endsWith('.zlib'));
	}

	/** 一次性把旧根目录的 settings_* / auto_restore_* 迁入子目录，不动谱面 .bkp */
	function migrateLegacyBackups():Void
	{
		var root:String = Paths.backupsRoot();
		var settingsDir:String = _getSaveRootDir();
		var autoDir:String = _getAutoSnapshotDir();
		try
		{
			for (name in FileSystem.readDirectory(root))
			{
				var lower:String = name.toLowerCase();
				if (!isBackupFileName(lower)) continue;
				var targetDir:String = lower.startsWith('auto_restore_') ? autoDir : settingsDir;
				var src:String = root + name;
				var dst:String = targetDir + name;
				if (FileSystem.exists(dst)) continue;
				try { FileSystem.rename(src, dst); }
				catch (e:Dynamic) { FlxG.log.warn('OptionsIOState: migrate backup failed $name: ' + e); }
			}
		}
		catch (e:Dynamic) {}
	}

	/** 扫描设置备份、自动快照与旧根目录（迁移失败兜底），按文件名倒序 */
	function collectBackupFiles():Array<{name:String, full:String}>
	{
		var out:Array<{name:String, full:String}> = [];
		var seen:Map<String, Bool> = new Map();
		for (dir in [_getSaveRootDir(), _getAutoSnapshotDir(), Paths.backupsRoot()])
		{
			try
			{
				for (name in FileSystem.readDirectory(dir))
				{
					var lower:String = name.toLowerCase();
					if (!isBackupFileName(lower) || seen.exists(lower)) continue;
					seen.set(lower, true);
					out.push({name: name, full: dir + name});
				}
			}
			catch (e:Dynamic) {}
		}
		out.sort(function(a, b) return a.name < b.name ? 1 : (a.name > b.name ? -1 : 0));
		return out;
	}

	function _makeTimestampedFileName(fmt:String):String
	{
		var d:Date = Date.now();
		var p = function(n:Int):String return Std.string(n).length == 1 ? '0' + Std.string(n) : Std.string(n);
		var ts:String = d.getFullYear() + '-' + p(d.getMonth() + 1) + '-' + p(d.getDate()) + '_' + p(d.getHours()) + '-' + p(d.getMinutes()) + '-' + p(d.getSeconds());
		var ext:String = (fmt == 'base64') ? 'b64' : (fmt == 'zlib') ? 'zlib' : 'json';
		return 'settings_' + ts + '.' + ext;
	}

	function onSaveToFile():Void
	{
		if (exportResultText.length == 0) { onGenerate(); if (exportResultText.length == 0) return; }
		var fileName:String = _makeTimestampedFileName(exportConfig.format);
		try
		{
			File.saveContent(_getSaveRootDir() + fileName, exportResultText);
			showHint(Language.get('io_saved_to_file') + ': ' + fileName, C_ACCENT, 2.5);
		}
		catch (e:Dynamic) { showHint(Language.get('io_save_failed'), C_DANGER, 2.5); }
	}

	#if desktop
	function onChooseSavePath():Void
	{
		if (exportResultText.length == 0) { onGenerate(); if (exportResultText.length == 0) return; }
		if (_fileDlg == null) _fileDlg = new FileDialogHandler();
		var ext:String = (exportConfig.format == 'base64') ? 'b64' : (exportConfig.format == 'zlib') ? 'zlib' : 'json';
		var defaultName:String = _makeTimestampedFileName(exportConfig.format);
		var filter:Array<FileFilter> = [new FileFilter('Backup Files', '*.' + ext + ';*.json;*.b64;*.zlib'), new FileFilter('All Files', '*.*')];
		_fileDlg.save(defaultName, exportResultText,
			function() { showHint(Language.get('io_saved_to_file') + ': ' + (_fileDlg.path != null ? _fileDlg.path : defaultName), C_ACCENT); },
			function() {},
			function() { showHint(Language.get('io_save_failed'), C_DANGER); }
		);
	}
	#end

	function onChooseImportFile():Void
	{
		if (_fileDlg == null) _fileDlg = new FileDialogHandler();
		var filter:Array<FileFilter> = [new FileFilter('Backup Files', '*.json;*.b64;*.zlib;*.txt'), new FileFilter('All Files', '*.*')];
		_fileDlg.open(null, Language.get('io_choose_file'), filter,
			function()
			{
				try
				{
					importRawText = (_fileDlg.data != null && _fileDlg.data.length > 0) ? _fileDlg.data : File.getContent(_fileDlg.path);
					importArea.text = previewExcerpt(importRawText);
					clearImportPreview();
					showHint(Language.get('io_loaded_from') + ': ' + (_fileDlg.path != null ? _fileDlg.path : '?'), C_MUTED);
				}
				catch (e:Dynamic) { showHint(Language.get('io_load_failed'), C_DANGER); }
			},
			function() {},
			function() { showHint(Language.get('io_load_failed'), C_DANGER); }
		);
	}

	function onPaste():Void
	{
		try
		{
			var t:String = null;
			if (gameClipboard.length > 0) t = gameClipboard;
			else { try { t = Clipboard.text; } catch (_) {} }
			if (t != null && t.length > 0)
			{
				importRawText = t;
				importArea.text = previewExcerpt(t);
				clearImportPreview();
				showHint(Language.get('io_pasted') + ' (' + t.length + ' ' + Language.get('io_chars') + ')', C_MUTED);
			}
			else showHint(Language.get('io_clipboard_empty'), C_MUTED);
		}
		catch (e:Dynamic) { showHint(Language.get('io_clipboard_error'), C_DANGER); }
	}

	function onClearImport():Void
	{
		importRawText = '';
		importArea.text = '';
		clearImportPreview();
		hintText.text = '';
	}

	function sectionDisplayName(s:String):String
	{
		for (i in 0...SECTION_KEYS.length)
			if (SECTION_KEYS[i] == s) return Language.get(SECTION_LABELS[i]);
		return s;
	}

	function getSectionDetailShort(s:String):String
	{
		if (importParsedObj == null) return '';
		var sec:Dynamic = Reflect.field(importParsedObj, s);
		if (sec == null || !ClientPrefs._dynaIsObject(sec)) return '';
		return Std.string(Reflect.fields(sec).length);
	}

	function getSectionDetail(s:String):String
	{
		if (importParsedObj == null) return '';
		var sec:Dynamic = Reflect.field(importParsedObj, s);
		if (sec == null || !ClientPrefs._dynaIsObject(sec)) return '';
		var keys:Array<String> = Reflect.fields(sec);
		switch (s)
		{
			case 'prefs': return keys.length + ' ' + Language.get('io_fields') + ': ' + keys.slice(0, 5).join(', ') + (keys.length > 5 ? ' ...' : '');
			case 'keyboard': case 'gamepad': case 'mobile': return keys.length + ' ' + Language.get('io_binds');
			case 'gameplay': return keys.length + ' ' + Language.get('io_settings') + ': ' + keys.join(', ');
			case 'scores':
				var parts:Array<String> = [];
				for (k in ['weekScores', 'songScores', 'songRating'])
				{
					if (!Reflect.hasField(sec, k)) continue;
					var sub:Dynamic = Reflect.field(sec, k);
					parts.push(k + ': ' + (ClientPrefs._dynaIsObject(sub) ? Reflect.fields(sub).length : 0));
				}
				return parts.join(' | ');
			case 'achievements':
				var unlocked:Int = 0;
				if (Reflect.hasField(sec, 'unlocked') && Std.isOfType(Reflect.field(sec, 'unlocked'), Array))
					unlocked = cast(Reflect.field(sec, 'unlocked'), Array<Dynamic>).length;
				return unlocked + ' ' + Language.get('io_achievements_unlocked');
			case 'saves': return keys.length + ' .sol: ' + keys.slice(0, 3).join(', ') + (keys.length > 3 ? ' ...' : '');
		}
		return '';
	}

	function runImportParse():Void
	{
		// 用户直接编辑文本框时以编辑内容为准；程序载入的截断预览不覆盖完整 importRawText
		if (importArea != null && importArea.text != null && importArea.text != previewExcerpt(importRawText))
		{
			importRawText = importArea.text;
			clearImportPreview();
		}
		if (importRawText.length == 0) { showHint(Language.get('io_nothing_to_parse'), C_MUTED); return; }
		importPreview = ClientPrefs.previewImport(importRawText);
		importParsedObj = importPreview.parsedObj;
		if (!importPreview.success)
		{
			parseResultLabel.text = Language.get('io_parse_failed') + ': ' + importPreview.errorMsg;
			parseResultLabel.addClass('io-red'); parseResultLabel.removeClass('io-green');
			clearImportPreview();
			return;
		}
		var secNames:Array<String> = [];
		for (s in importPreview.loadedSections) secNames.push(sectionDisplayName(s));
		var msg = Language.get('io_parse_ok') + ': ' + secNames.join(', ');
		if (importPreview.appliedFieldCount > 0) msg += ' | ' + importPreview.appliedFieldCount + ' ' + Language.get('io_fields');
		parseResultLabel.text = msg;
		parseResultLabel.addClass('io-green'); parseResultLabel.removeClass('io-red');
		buildImportSectionList();
		importConfirmBtn.hidden = false;
		importCancelBtn.hidden = false;
		syncUI();
	}

	function buildImportSectionList():Void
	{
		importSectionBox.removeAllComponents();
		importSectionsEnabled.clear();
		var row:HBox = null;
		for (i in 0...importPreview.loadedSections.length)
		{
			if (i % 4 == 0) { row = new HBox(); row.horizontalSpacing = 10; importSectionBox.addComponent(row); }
			var s:String = importPreview.loadedSections[i];
			importSectionsEnabled.set(s, true);
			var card:HBox = makeRowPanel();
			card.width = 275; card.height = 42;
			var cb:CheckBox = new CheckBox();
			cb.selected = true; cb.allowFocus = false; cb.width = 32; cb.height = 32;
			cb.verticalAlign = 'center';
			cb.addClass('io-checkbox');
			cb.registerEvent(UIEvent.CHANGE, function(_) importSectionsEnabled.set(s, cb.selected));
			card.addComponent(cb);
			var cnt:String = getSectionDetailShort(s);
			var cardLbl:Label = makeLabel(sectionDisplayName(s) + (cnt.length > 0 ? ' · ' + cnt : ''));
			cardLbl.verticalAlign = 'center';
			card.addComponent(cardLbl);
			row.addComponent(card);
		}
	}

	function clearImportPreview():Void
	{
		importPreview = null;
		importParsedObj = null;
		if (parseResultLabel != null) { parseResultLabel.text = ''; parseResultLabel.removeClass('io-red'); parseResultLabel.removeClass('io-green'); }
		if (importSectionBox != null) importSectionBox.removeAllComponents();
		if (importConfirmBtn != null) importConfirmBtn.hidden = true;
		if (importCancelBtn != null) importCancelBtn.hidden = true;
		importSectionsEnabled.clear();
		syncUI();
	}

	function showHint(msg:String, color:Int, resetSec:Float = 0):Void
	{
		hintText.text = msg;
		hintText.color = color;
		if (resetSec > 0)
			new FlxTimer().start(resetSec, function(_) { hintText.text = Language.get('io_hint'); hintText.color = C_MUTED; });
	}

	// ===== 弹层：HaxeUI overlay 保证底层不可点击 =====

	function pushDialog(width:Float, minHeight:Float, title:String, titleClass:String):VBox
	{
		clearDialog();
		dialogSeq++;
		var overlay:Box = new Box();
		overlay.addClass('io-overlay');
		overlay.x = 0; overlay.y = 0;
		overlay.width = FlxG.width; overlay.height = FlxG.height;
		// 遮罩立即显现，保证切换弹窗时底层不会有一帧「突然亮一下」
		overlay.registerEvent(UIMouseEvent.CLICK, function(_) {});
		track(overlay);
		dialogUi.push(overlay);

		var box:VBox = new VBox();
		box.addClass('io-panel');
		box.padding = 0; box.verticalSpacing = 12;
		// 关键：绝不在空容器上设 min-height/height。HaxeUI 的 enforceSizeConstraints
		// 会立即把 _height 固定为 minHeight，导致 autoHeight 永久失效、正文与按钮溢出框外。
		box.width = width;
		box.x = (FlxG.width - width) / 2;
		box.y = (FlxG.height - minHeight) / 2;
		box.hidden = true; // 布局完成前不绘制，消除高度/位置跳变
		var head:Box = new Box();
		head.addClass('io-panel-head'); head.height = 34;
		var line:Box = new Box();
		line.addClass('io-gold-line'); line.height = 3;
		head.addComponent(abs(line));
		var titleLbl:Label = makeLabel(title, 'io-dialog-title');
		if (titleClass != '') titleLbl.addClass(titleClass);
		titleLbl.x = 16; titleLbl.y = 6;
		head.addComponent(abs(titleLbl));
		box.addComponent(head);
		track(box);
		dialogUi.push(box);
		return box;
	}

	/** 所有子项加入后同步完成布局与显示刷新，再显示弹窗，杜绝跨帧闪烁与跳位 */
	function finalizeDialog(box:VBox, minHeight:Float):Void
	{
		if (dialogUi.indexOf(box) < 0) return;
		box.syncComponentValidation(false);
		var h:Float = box.height;
		// 仅在内容比最矮高度还小时才显式设高；此时 minHeight >= 内容高度，不会造成溢出
		if (h < minHeight) { h = minHeight; box.height = h; }
		box.y = (FlxG.height - h) / 2;
		box.hidden = false;
		syncUI();
	}

	function makeDialogButtons(box:VBox, buttons:Array<{label:String, style:String, cb:Void->Void}>):Void
	{
		var bar:HBox = new HBox();
		bar.horizontalSpacing = 12;
		bar.paddingLeft = 24; bar.paddingRight = 24; bar.paddingBottom = 16;
		var sp:Box = new Box();
		sp.percentWidth = 100;
		bar.addComponent(sp);
		for (b in buttons)
		{
			var btn:Button = makeButton(b.label, b.style, function() {
				// 延后一帧避免在事件内销毁自身；先执行回调让新弹窗原子替换旧弹窗，
				// 消除「先清旧遮罩、后建新遮罩」之间可能露出底层的一帧
				new FlxTimer().start(0.01, function(_) {
					var seq:Int = dialogSeq;
					b.cb();
					if (dialogSeq == seq && dialogUi.length > 0) clearDialog();
				});
			});
			btn.width = 140; btn.height = 44;
			bar.addComponent(btn);
		}
		box.addComponent(bar);
	}

	function showConfirmDialog():Void
	{
		if (importPreview == null) return;
		var toApply:Array<String> = [];
		for (s in importPreview.loadedSections) if (importSectionsEnabled.get(s)) toApply.push(sectionDisplayName(s));
		if (toApply.length == 0) { showHint(Language.get('io_nothing_to_apply'), C_MUTED); return; }
		var body:String = Language.get('io_confirm_warning') + '\n\n' + Language.get('io_confirm_will_apply') + '\n';
		for (s in toApply) body += '  * ' + s + '\n';
		body += '\n' + Language.get('io_confirm_snapshot') + '\n' + Language.get('io_confirm_prompt');

		var dlgH:Float = Math.min(600, Math.max(260, 130 + toApply.length * 26));
		var box:VBox = pushDialog(840, dlgH, Language.get('io_confirm_title'), 'io-red');
		var lbl:Label = makeLabel(body);
		lbl.width = 790; lbl.paddingLeft = 24; lbl.paddingRight = 24;
		box.addComponent(lbl);
		makeDialogButtons(box, [
			{label: Language.get('io_no_cancel'), style: '', cb: function() {}},
			{label: Language.get('io_yes_apply'), style: 'danger', cb: doConfirmImport}
		]);
		finalizeDialog(box, dlgH);
	}

	function writePreRestoreSnapshot():String
	{
		try
		{
			var cfg = new ExportConfig();
			cfg.format = 'zlib';
			var name:String = 'auto_restore_' + _makeTimestampedFileName('zlib').substr('settings_'.length);
			File.saveContent(_getAutoSnapshotDir() + name, ClientPrefs.exportSettings(cfg));
			pruneAutoSnapshots();
			return name;
		}
		catch (e:Dynamic)
		{
			FlxG.log.error('OptionsIOState: Failed to write pre-restore snapshot: ' + e);
			return null;
		}
	}

	/** 自动快照只保留最近 MAX_AUTO_SNAPSHOTS 份，避免反复导入堆积 */
	function pruneAutoSnapshots():Void
	{
		var dir:String = _getAutoSnapshotDir();
		var snaps:Array<String> = [];
		try
		{
			for (name in FileSystem.readDirectory(dir))
				if (name.toLowerCase().startsWith('auto_restore_') && name.toLowerCase().endsWith('.zlib'))
					snaps.push(name);
		}
		catch (e:Dynamic) { return; }
		if (snaps.length <= MAX_AUTO_SNAPSHOTS) return;
		snaps.sort(function(a, b) return a < b ? 1 : (a > b ? -1 : 0));
		for (i in MAX_AUTO_SNAPSHOTS...snaps.length)
		{
			try { FileSystem.deleteFile(dir + snaps[i]); } catch (e:Dynamic) {}
		}
	}

	function showResultDialog(msg:String, isError:Bool):Void
	{
		var lines:Int = msg.split('\n').length;
		var dlgH:Float = Math.min(560, Math.max(180, 110 + lines * 30));
		var box:VBox = pushDialog(720, dlgH, isError ? Language.get('io_import_failed') : Language.get('io_import_ok'), isError ? 'io-red' : 'io-green');
		var lbl:Label = makeLabel(msg);
		lbl.width = 670; lbl.paddingLeft = 24; lbl.paddingRight = 24;
		box.addComponent(lbl);
		makeDialogButtons(box, [
			{label: Language.get('io_done'), style: isError ? '' : 'accent', cb: function() { if (!isError) backToOptions(); }}
		]);
		finalizeDialog(box, dlgH);
	}

	function doConfirmImport():Void
	{
		var toApply:Array<String> = [];
		for (s in importPreview.loadedSections) if (importSectionsEnabled.get(s)) toApply.push(s);
		var snapshot:String = writePreRestoreSnapshot();
		var result = ClientPrefs.applyImport(importRawText, toApply);
		if (result.success)
		{
			var msg:String = '';
			if (result.appliedPrefsCount > 0 || result.skippedPrefsCount > 0)
				msg += Language.get('io_sec_prefs') + ': ' + result.appliedPrefsCount + ' / ' + (result.appliedPrefsCount + result.skippedPrefsCount) + ' ' + Language.get('io_fields');
			if (snapshot != null) msg += (msg.length > 0 ? '\n' : '') + Language.get('io_snapshot_created') + ': ' + snapshot;
			if (result.needsRestart) msg += (msg.length > 0 ? '\n' : '') + Language.get('io_restart_hint');
			showHint(msg, C_SUCCESS);
			try { FlxG.sound.play(Paths.sound('KYE/notice')); } catch (e:Dynamic) {}
			showResultDialog(msg, false);
		}
		else
		{
			var err:String = Language.get('io_import_failed') + ': ' + result.errorMsg;
			showHint(err, C_DANGER);
			showResultDialog(err, true);
		}
	}

	function loadBackupFile(full:String):Void
	{
		try
		{
			importRawText = File.getContent(full);
			importArea.text = previewExcerpt(importRawText);
			clearImportPreview();
			clearDialog();
			runImportParse();
			showHint(Language.get('io_loaded_from') + ': ' + full, C_MUTED);
		}
		catch (e:Dynamic) { showHint(Language.get('io_load_failed'), C_DANGER); }
	}

	function showDeleteConfirmDialog(full:String, name:String):Void
	{
		var body:String = StringTools.replace(Language.get('io_delete_confirm_body'), '{0}', name);
		var box:VBox = pushDialog(640, 230, Language.get('io_delete_confirm_title'), 'io-red');
		var lbl:Label = makeLabel(body);
		lbl.width = 590; lbl.paddingLeft = 24; lbl.paddingRight = 24;
		box.addComponent(lbl);
		makeDialogButtons(box, [
			{label: Language.get('io_no_cancel'), style: '', cb: function() { showBackupList(); }},
			{label: Language.get('io_delete_yes'), style: 'danger', cb: function() {
				var ok:Bool = false;
				try { FileSystem.deleteFile(full); ok = true; } catch (e:Dynamic) { FlxG.log.error('OptionsIOState: delete failed: ' + e); }
				showHint(ok ? Language.get('io_backup_deleted') : Language.get('io_delete_failed'), ok ? C_ACCENT : C_DANGER);
				showBackupList();
			}}
		]);
		finalizeDialog(box, 230);
	}

	function showBackupList():Void
	{
		var files:Array<{name:String, full:String}> = collectBackupFiles();

		var listH:Float = Math.min(460, Math.max(120, files.length * 50 + 20));
		var box:VBox = pushDialog(960, 120, Language.get('io_backup_list_title'), 'io-gold');
		var scroll:ScrollView = new ScrollView();
		scroll.addClass('io-scroll');
		scroll.width = 910; scroll.height = listH; scroll.marginLeft = 24;
		scroll.autoHideScrolls = false;
		scroll.scrollMode = ScrollMode.INERTIAL;
		var list:VBox = new VBox();
		list.width = 860;
		list.verticalSpacing = 6;
		scroll.addComponent(list);

		if (files.length == 0)
		{
			list.addComponent(makeLabel(Language.get('io_no_backups'), 'io-muted'));
		}
		else
		{
			for (entry in files)
			{
				var name:String = entry.name;
				var full:String = entry.full;
				var sizeStr:String = '';
				try { sizeStr = Std.string(Math.round(FileSystem.stat(full).size / 1024)) + ' KB'; } catch (e:Dynamic) {}
				var row:HBox = makeRowPanel();
				row.addClass('io-row');
				row.width = 860; row.height = 44;
				row.paddingLeft = 14; row.paddingRight = 14;
				row.horizontalSpacing = 10;
			var lbl:Label = makeLabel(name + '  (' + sizeStr + ')');
			lbl.percentWidth = 100;
			lbl.verticalAlign = 'center';
			row.addComponent(lbl);
			var del:Button = makeButton(Language.get('io_delete'), 'danger', function() showDeleteConfirmDialog(full, name));
			del.width = 70; del.height = 36;
			del.verticalAlign = 'center';
			// 阻止删除按钮的 CLICK 冒泡到整行，避免点删除同时触发载入备份
			del.registerEvent(UIMouseEvent.CLICK, function(e) e.canceled = true);
			row.addComponent(del);
			// 整行可点：无论点在文字、空白处还是边框内都能载入；由 :hover/:down 提供高光
			row.registerEvent(UIMouseEvent.CLICK, function(_) loadBackupFile(full));
			list.addComponent(row);
			}
		}
		box.addComponent(scroll);
		makeDialogButtons(box, [
			{label: Language.get('io_done'), style: '', cb: function() {}}
		]);
		finalizeDialog(box, 120);
	}

	function backToOptions():Void
	{
		clearDialog();
		clearUI();
		ClientPrefs.saveSettings();
		FlxG.switchState(new options.OptionsState());
	}
}
