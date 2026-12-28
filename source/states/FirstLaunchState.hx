package states;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.FlxState;
import flixel.group.FlxSpriteGroup;
import flixel.text.FlxText;
import flixel.tweens.FlxEase;
import flixel.tweens.FlxTween;
import flixel.ui.FlxButton;
import flixel.util.FlxColor;
import openfl.display.BitmapData;
import openfl.display.Shape;
import backend.ClientPrefs;
import backend.Language;
import backend.Paths;
import Main;
#if android
import states.integrity.IntegrityWarningState;
#end

/**
 * 首次启动设置向导（统一逻辑坐标版）。
 *
 * 设计约束：
 * - 全部使用固定 1280x720 逻辑坐标，不做任何按屏幕尺寸二次缩放；
 *   不同设备的画面比例完全一致，缩放交由引擎的 RenderScaleMode 统一处理。
 * - 背景与卡片、按钮底图均为一次性烘焙的静态位图；update() 无逐帧计算，
 *   仅保留 2 个低频 alpha 呼吸光效，适合低端设备。
 * - 三页流程：语言选择 → 操作与存档指引 → 闪光效果警告。
 * - 仅鼠标/触屏交互，所有文案来自语言包，字体统一走 Paths.font()。
 */
class FirstLaunchState extends MusicBeatState
{
	public static var leftState:Bool = false;

	static inline var W:Int = 1280;
	static inline var H:Int = 720;

	static inline var C_BG:Int = 0xFF12141A;
	static inline var C_PANEL:Int = 0xFF202531;
	static inline var C_ROW:Int = 0xFF252B38;
	static inline var C_BORDER:Int = 0xFF3E4759;
	static inline var C_ACCENT:Int = 0xFFD8B25C;
	static inline var C_GOLD_TXT:Int = 0xFFE3C071;
	static inline var C_TEXT:Int = 0xFFF2F5FA;
	static inline var C_DARK_TEXT:Int = 0xFF12141A;
	static inline var C_MUTED:Int = 0xFFAAB3C2;
	static inline var C_GREEN:Int = 0xFF52AD70;
	static inline var C_RED:Int = 0xFFC25C5C;

	var maxPages:Int = 3;
	var currentPage:Int = 0;
	var inTransition:Bool = false;
	var font:String = '';

	var availableLanguages:Array<String> = ['en_us', 'zh_cn', 'zh_tw'];
	var languageNames:Map<String, String> = [
		'en_us' => 'English',
		'zh_cn' => '简体中文',
		'zh_tw' => '繁體中文'
	];
	var selectedLanguage:String = 'en_us';

	var pageGroups:Array<FlxSpriteGroup> = [];
	var langButtons:Array<FlxButton> = [];
	var langKeys:Array<String> = [];
	var selectionFrame:FlxSprite;
	var guideTexts:Array<FlxText> = [];
	var flashBody:FlxText;

	var stepLabel:FlxText;
	var titleText:FlxText;
	var descText:FlxText;
	var stepBars:Array<FlxSprite> = [];
	var backBtn:FlxButton;
	var nextBtn:FlxButton;
	var yesBtn:FlxButton;
	var noBtn:FlxButton;
	var fadeOverlay:FlxSprite;

	override function create()
	{
		super.create();
		FlxG.mouse.visible = true;
		font = getPixelFont();

		// 临时隐藏 FPS 计数器，避免遮挡顶部进度条；用全局开关而非直接改 visible，
		// 因为窗口缩放会调用 updateFPSCounterVisibility 重新覆盖可见性
		Main.forceHideFPS = true;
		Main.updateFPSCounterVisibility();

		// 默认语言先于文本创建生效，保证首帧即为有效语言
		ClientPrefs.data.language = selectedLanguage;
		Language.load();

		buildStaticBackground();
		buildContentPanel();

		for (i in 0...maxPages)
		{
			var group = new FlxSpriteGroup();
			group.x = i * W;
			pageGroups.push(group);
			add(group);
		}

		buildLanguagePage(pageGroups[0]);
		buildGuidePage(pageGroups[1]);
		buildFlashPage(pageGroups[2]);
		// 前景遮罩放在页面组之后：翻页时滑出卡片的内容会被卡片边框与背景盖住
		buildForegroundMask();
		buildHeader();
		buildNavButtons();

		fadeOverlay = new FlxSprite().makeGraphic(W, H, FlxColor.BLACK);
		fadeOverlay.alpha = 0;
		fadeOverlay.scrollFactor.set();
		add(fadeOverlay);

		updateText();
		updateNavButtons();
		startIntroAnimation();
	}

	override function destroy()
	{
		// 离开首次启动界面后恢复 FPS 计数器（是否显示仍由 showFPS 设置决定）
		Main.forceHideFPS = false;
		Main.updateFPSCounterVisibility();
		super.destroy();
	}

	/**
	 * 首次启动界面专用点阵字体：Fusion Pixel 12px（unitsPerEm=1200，1 设计像素=100 单位）。
	 * 字号统一使用 24(2x) / 36(3x)，配合 antialiasing=false 保证每个点阵像素整数倍落点，
	 * 从字形源头杜绝 TTF 灰度抗锯齿；不影响 Language.get('game_font') 的全局设置。
	 */
	function getPixelFont():String
	{
		var variant:String = switch (selectedLanguage)
		{
			case 'zh_cn': 'zh_hans';
			case 'zh_tw': 'zh_hant';
			default: 'latin';
		};
		return Paths.font('fusion-pixel/12/fusion-pixel-12px-monospaced-$variant.ttf');
	}

	function applyPixelFont():Void
	{
		stepLabel.font = font;
		titleText.font = font;
		descText.font = font;
		flashBody.font = font;
		for (t in guideTexts) t.font = font;
		for (b in langButtons) b.label.font = font;
		yesBtn.label.font = font;
		noBtn.label.font = font;
		backBtn.label.font = font;
		nextBtn.label.font = font;
		centerButtonLabel(yesBtn, yesBtn.height);
		centerButtonLabel(noBtn, noBtn.height);
		centerButtonLabel(backBtn, backBtn.height);
		centerButtonLabel(nextBtn, nextBtn.height);
	}

	/** 一次性烘焙静态背景（同时供前景遮罩复用，保证卡片外像素完全一致） */
	function createBackgroundBmp():BitmapData
	{
		var shape = new Shape();
		var matrix = new openfl.geom.Matrix();
		matrix.createGradientBox(W, H, Math.PI / 2, 0, 0);
		shape.graphics.beginGradientFill(
			openfl.display.GradientType.LINEAR,
			[0xFF12141A, 0xFF1E2534, 0xFF12141A],
			[1.0, 1.0, 1.0],
			[0, 128, 255],
			matrix
		);
		shape.graphics.drawRect(0, 0, W, H);
		shape.graphics.endFill();

		// 斜向柔和微光，纯静态、低透明度
		var diag = new openfl.geom.Matrix();
		diag.createGradientBox(W, H, Math.PI / 5, 0, 0);
		shape.graphics.beginGradientFill(
			openfl.display.GradientType.LINEAR,
			[0xFFD8B25C, 0xFF3E5C8A],
			[0.06, 0.0],
			[0, 255],
			diag
		);
		shape.graphics.drawRect(0, 0, W, H);
		shape.graphics.endFill();

		// 细网格 + 对角细线，增加层次但不抢文字
		shape.graphics.lineStyle(1, 0xFF2A3140, 0.18);
		for (x in 0...Std.int(W / 80) + 1)
		{
			shape.graphics.moveTo(x * 80, 0);
			shape.graphics.lineTo(x * 80, H);
		}
		for (y in 0...Std.int(H / 80) + 1)
		{
			shape.graphics.moveTo(0, y * 80);
			shape.graphics.lineTo(W, y * 80);
		}
		shape.graphics.lineStyle(1, 0xFF384256, 0.35);
		for (i in 0...6)
		{
			var offset = i * 260 - 200;
			shape.graphics.moveTo(offset, 0);
			shape.graphics.lineTo(offset + 360, H);
		}

		// 大圆弧装饰（确定性坐标，无随机调用）
		shape.graphics.lineStyle(1, C_ACCENT, 0.10);
		shape.graphics.drawCircle(120, 680, 260);
		shape.graphics.lineStyle(1, 0xFF5C7FB8, 0.10);
		shape.graphics.drawCircle(W - 90, 80, 220);

		// 四角金色角标
		shape.graphics.lineStyle(2, C_ACCENT, 0.32);
		shape.graphics.moveTo(24, 64); shape.graphics.lineTo(24, 24); shape.graphics.lineTo(64, 24);
		shape.graphics.moveTo(W - 64, 24); shape.graphics.lineTo(W - 24, 24); shape.graphics.lineTo(W - 24, 64);
		shape.graphics.moveTo(24, H - 64); shape.graphics.lineTo(24, H - 24); shape.graphics.lineTo(64, H - 24);
		shape.graphics.moveTo(W - 64, H - 24); shape.graphics.lineTo(W - 24, H - 24); shape.graphics.lineTo(W - 24, H - 64);

		// 少量菱形点缀
		shape.graphics.beginFill(C_ACCENT, 0.18);
		for (pt in [[180, 120], [1110, 140], [220, 640], [1080, 660]])
		{
			var px = pt[0];
			var py = pt[1];
			shape.graphics.moveTo(px, py - 4);
			shape.graphics.lineTo(px + 4, py);
			shape.graphics.lineTo(px, py + 4);
			shape.graphics.lineTo(px - 4, py);
			shape.graphics.lineTo(px, py - 4);
		}
		shape.graphics.endFill();

		var bmp = new BitmapData(W, H, true, 0x00000000);
		bmp.draw(shape);
		return bmp;
	}

	function buildStaticBackground():Void
	{
		var bg = new FlxSprite();
		bg.pixels = createBackgroundBmp();
		bg.scrollFactor.set();
		add(bg);

		// 2 个低频呼吸光效：仅位置固定、alpha 由 tween 驱动，不进入 update 循环
		for (i in 0...2)
		{
			var glow = makeGlow(260, i == 0 ? C_ACCENT : 0xFF3E5C8A);
			glow.x = (i == 0) ? -60 : W - 200;
			glow.y = (i == 0) ? H - 280 : 20;
			glow.alpha = 0.09;
			add(glow);
			FlxTween.tween(glow, {alpha: 0.18}, 5.0 + i * 2.0, {
				type: FlxTween.PINGPONG,
				ease: FlxEase.sineInOut
			});
		}
	}

	/** 卡片前景遮罩：卡片外复刻背景，卡片内镂空并叠上边框，翻页文本不会越出边框 */
	function buildForegroundMask():Void
	{
		var bmp = createBackgroundBmp();
		bmp.fillRect(new openfl.geom.Rectangle(60, 184, 1160, 400), 0x00000000);

		var border = new Shape();
		border.graphics.lineStyle(1, C_BORDER);
		border.graphics.drawRoundRect(60, 184, 1160, 400, 8, 8);
		border.graphics.beginFill(C_ACCENT);
		border.graphics.drawRect(61, 185, 1158, 3);
		border.graphics.endFill();
		bmp.draw(border);

		var mask = new FlxSprite();
		mask.pixels = bmp;
		mask.scrollFactor.set();
		add(mask);
	}

	function makeGlow(size:Int, tint:Int):FlxSprite
	{
		var sprite = new FlxSprite().makeGraphic(size, size, 0x00000000);
		sprite.pixels = createRadialBmp(size, tint);
		sprite.scrollFactor.set();
		return sprite;
	}

	function createRadialBmp(size:Int, tint:Int):BitmapData
	{
		var bmp = new BitmapData(size, size, true, 0x00000000);
		var r = size / 2;
		var matrix = new openfl.geom.Matrix();
		matrix.createGradientBox(size, size, 0, 0, 0);
		var shape = new Shape();
		shape.graphics.beginGradientFill(
			openfl.display.GradientType.RADIAL,
			[tint, tint],
			[0.55, 0.0],
			[0, 255],
			matrix
		);
		shape.graphics.drawCircle(r, r, r);
		shape.graphics.endFill();
		bmp.draw(shape);
		return bmp;
	}

	function buildHeader():Void
	{
		stepLabel = new FlxText(60, 32, 200, '', 24);
		stepLabel.setFormat(font, 24, C_GOLD_TXT, LEFT, OUTLINE, FlxColor.BLACK);
		stepLabel.borderSize = 1;
		stepLabel.antialiasing = false;
		add(stepLabel);

		for (i in 0...maxPages)
		{
			var bar = new FlxSprite(1040 + i * 62, 44).makeGraphic(48, 4, C_ACCENT);
			bar.scrollFactor.set();
			stepBars.push(bar);
			add(bar);
		}

		titleText = new FlxText(60, 76, W - 120, '', 36);
		titleText.setFormat(font, 36, C_TEXT, LEFT, OUTLINE, FlxColor.BLACK);
		titleText.borderSize = 2;
		titleText.antialiasing = false;
		add(titleText);

		descText = new FlxText(60, 132, W - 120, '', 24);
		descText.setFormat(font, 24, C_MUTED, LEFT, OUTLINE, FlxColor.BLACK);
		descText.borderSize = 1;
		descText.antialiasing = false;
		add(descText);
	}

	/** 三页共用的内容卡片，只烘焙一次 */
	function buildContentPanel():Void
	{
		var shape = new Shape();
		shape.graphics.lineStyle(1, C_BORDER);
		shape.graphics.beginFill(C_PANEL);
		shape.graphics.drawRoundRect(0, 0, 1160, 400, 8, 8);
		shape.graphics.endFill();
		shape.graphics.beginFill(C_ACCENT);
		shape.graphics.drawRect(1, 1, 1158, 3);
		shape.graphics.endFill();

		var bmp = new BitmapData(1160, 400, true, 0x00000000);
		bmp.draw(shape);
		var panel = new FlxSprite(60, 184);
		panel.pixels = bmp;
		panel.scrollFactor.set();
		add(panel);
	}

	function buildLanguagePage(group:FlxSpriteGroup):Void
	{
		var btnW = 420;
		var btnH = 56;
		var startY = 248;
		var gap = 76;

		// 选中态金色描边：只画一次，切换语言时仅移动位置，零分配
		var frameShape = new Shape();
		frameShape.graphics.lineStyle(2, C_ACCENT);
		frameShape.graphics.drawRoundRect(1, 1, btnW + 2, btnH + 2, 9, 9);
		var frameBmp = new BitmapData(btnW + 4, btnH + 4, true, 0x00000000);
		frameBmp.draw(frameShape);
		selectionFrame = new FlxSprite();
		selectionFrame.pixels = frameBmp;
		selectionFrame.scrollFactor.set();
		group.add(selectionFrame);

		for (i in 0...availableLanguages.length)
		{
			var lang = availableLanguages[i];
			var btn = makeBtn((W - btnW) / 2, startY + i * gap, btnW, btnH, languageNames[lang], C_ROW, C_BORDER, C_TEXT, function() {
				if (inTransition) return;
				selectedLanguage = lang;
				ClientPrefs.data.language = lang;
				Language.load();
				font = getPixelFont();
				applyPixelFont();
				updateLanguageButtons();
				updateText();
				FlxG.sound.play(Paths.sound('scrollMenu'), 0.5);
			});
			langButtons.push(btn);
			langKeys.push(lang);
			group.add(btn);
		}
	}

	function buildGuidePage(group:FlxSpriteGroup):Void
	{
		var keys = ['firstlaunch_guide_1', 'firstlaunch_guide_2', 'firstlaunch_guide_3', 'firstlaunch_guide_4'];
		for (i in 0...keys.length)
		{
			var y = 214 + i * 88;
			var bullet = new FlxSprite(100, y + 12).makeGraphic(8, 8, C_ACCENT);
			bullet.scrollFactor.set();
			group.add(bullet);

			var line = new FlxText(124, y, 1060, '', 24);
			line.setFormat(font, 24, C_TEXT, LEFT, OUTLINE, FlxColor.BLACK);
			line.borderSize = 1;
			line.wordWrap = true;
			line.antialiasing = false;
			guideTexts.push(line);
			group.add(line);
		}
	}

	function buildFlashPage(group:FlxSpriteGroup):Void
	{
		flashBody = new FlxText(120, 232, 1040, '', 24);
		flashBody.setFormat(font, 24, C_TEXT, CENTER, OUTLINE, FlxColor.BLACK);
		flashBody.borderSize = 1.5;
		flashBody.wordWrap = true;
		flashBody.antialiasing = false;
		group.add(flashBody);

		var btnW = 260;
		var btnH = 56;
		var btnY = 430;
		yesBtn = makeBtn(640 - 20 - btnW, btnY, btnW, btnH, Language.get('firstlaunch_yes'), C_GREEN, 0xFF62BD80, FlxColor.WHITE, function() {
			if (inTransition) return;
			ClientPrefs.data.flashing = true;
			FlxG.sound.play(Paths.sound('confirmMenu'), 0.5);
			saveAndExit();
		});
		noBtn = makeBtn(640 + 20, btnY, btnW, btnH, Language.get('firstlaunch_no'), C_RED, 0xFFD16B6B, FlxColor.WHITE, function() {
			if (inTransition) return;
			ClientPrefs.data.flashing = false;
			FlxG.sound.play(Paths.sound('confirmMenu'), 0.5);
			saveAndExit();
		});
		group.add(yesBtn);
		group.add(noBtn);
	}

	function buildNavButtons():Void
	{
		backBtn = makeBtn(60, 620, 180, 48, Language.get('firstlaunch_back'), C_ROW, C_BORDER, C_TEXT, function() {
			if (inTransition || currentPage <= 0) return;
			FlxG.sound.play(Paths.sound('cancelMenu'), 0.45);
			goToPage(currentPage - 1);
		});
		nextBtn = makeBtn(1040, 620, 180, 48, Language.get('firstlaunch_next'), C_ACCENT, C_ACCENT, C_DARK_TEXT, function() {
			if (inTransition || currentPage >= maxPages - 1) return;
			FlxG.sound.play(Paths.sound('scrollMenu'), 0.5);
			goToPage(currentPage + 1);
		});
		add(backBtn);
		add(nextBtn);
	}

	function makeBtn(x:Float, y:Float, w:Int, h:Int, label:String, fill:Int, border:Int, textColor:Int, cb:Void->Void):FlxButton
	{
		var shape = new Shape();
		shape.graphics.lineStyle(1, border);
		shape.graphics.beginFill(fill);
		shape.graphics.drawRoundRect(0, 0, w, h, 8, 8);
		shape.graphics.endFill();
		var bmp = new BitmapData(w, h, true, 0x00000000);
		bmp.draw(shape);

		var btn = new FlxButton(x, y, label, cb);
		btn.loadGraphic(bmp);
		// 深色字在浅金底上去掉黑描边，避免糊成一团；浅色字保留描边增强可读性
		var darkText = (textColor == C_DARK_TEXT);
		btn.label.setFormat(font, 24, textColor, CENTER, darkText ? NONE : OUTLINE, FlxColor.BLACK);
		btn.label.borderSize = darkText ? 0 : 1;
		btn.label.fieldWidth = w;
		btn.label.alignment = CENTER;
		// 仅本界面文字关闭抗锯齿，不跟随 ClientPrefs.data.antialiasing 全局设置
		btn.label.antialiasing = false;
		// FlxButton 默认 NORMAL 态标签只有 0.8 透明度，改为全不透明
		btn.labelAlphas = [1, 1, 0.9, 0.5];
		centerButtonLabel(btn, h);
		return btn;
	}

	/** FlxButton 每帧/状态变化都会用 labelOffsets 重置 label.y，必须改 offsets 才能真正垂直居中 */
	function centerButtonLabel(btn:FlxButton, h:Float):Void
	{
		btn.label.drawFrame(true);
		var offsetY:Float = (h - btn.label.height) / 2;
		for (off in btn.labelOffsets)
			off.y = offsetY;
		btn.label.y = btn.y + offsetY;
	}

	/**
	 * 真正关闭文字的抗锯齿：TTF 字形在 OpenFL 光栅化时已带灰度软边，
	 * 仅设 antialiasing=false 只能关闭纹理采样双线性插值，边缘仍糊。
	 * 这里在文案生成后把 alpha 二值化（>=128 保留，否则透明），彻底硬化边缘。
	 * 只在文案变化时调用，不进入 update 循环。
	 */
	function crispText(txt:FlxText):Void
	{
		if (txt == null) return;
		txt.antialiasing = false;
		txt.drawFrame(true);
		var bmp:BitmapData = txt.graphic.bitmap;
		if (bmp == null) return;
		for (y in 0...bmp.height)
		{
			for (x in 0...bmp.width)
			{
				var c:Int = bmp.getPixel32(x, y);
				var a:Int = (c >>> 24) & 0xFF;
				if (a > 0 && a < 255)
					bmp.setPixel32(x, y, ((a >= 128 ? 0xFF : 0x00) << 24) | (c & 0x00FFFFFF));
			}
		}
	}

	function updateLanguageButtons():Void
	{
		for (i in 0...langButtons.length)
		{
			var isSelected = (langKeys[i] == selectedLanguage);
			langButtons[i].label.color = isSelected ? C_GOLD_TXT : C_TEXT;
			if (isSelected)
			{
				selectionFrame.x = langButtons[i].x - 2;
				selectionFrame.y = langButtons[i].y - 2;
			}
		}
	}

	function updateNavButtons():Void
	{
		backBtn.visible = (currentPage > 0);
		backBtn.active = (currentPage > 0);
		nextBtn.visible = (currentPage < maxPages - 1);
		nextBtn.active = (currentPage < maxPages - 1);
	}

	function updateText():Void
	{
		stepLabel.text = (currentPage + 1) + ' / ' + maxPages;
		for (i in 0...stepBars.length)
			stepBars[i].alpha = (i == currentPage) ? 1.0 : (i < currentPage ? 0.55 : 0.2);

		switch (currentPage)
		{
			case 0:
				titleText.text = Language.get('firstlaunch_select');
				descText.text = Language.get('firstlaunch_select_desc');
			case 1:
				titleText.text = Language.get('firstlaunch_guide_title');
				descText.text = '';
			case 2:
				titleText.text = Language.get('firstlaunch_flash_title');
				descText.text = '';
		}

		var guideKeys = ['firstlaunch_guide_1', 'firstlaunch_guide_2', 'firstlaunch_guide_3', 'firstlaunch_guide_4'];
		for (i in 0...guideTexts.length)
			guideTexts[i].text = Language.get(guideKeys[i]);

		flashBody.text = Language.get('firstlaunch_flash_body');
		yesBtn.label.text = Language.get('firstlaunch_yes');
		noBtn.label.text = Language.get('firstlaunch_no');
		backBtn.label.text = Language.get('firstlaunch_back');
		nextBtn.label.text = Language.get('firstlaunch_next');
		centerButtonLabel(yesBtn, yesBtn.height);
		centerButtonLabel(noBtn, noBtn.height);
		centerButtonLabel(backBtn, backBtn.height);
		centerButtonLabel(nextBtn, nextBtn.height);
		updateLanguageButtons();

		// 文案生成完毕后统一硬化字形边缘（必须在 centerButtonLabel 的 drawFrame 之后）
		crispText(stepLabel);
		crispText(titleText);
		crispText(descText);
		crispText(flashBody);
		for (t in guideTexts) crispText(t);
		for (b in langButtons) crispText(b.label);
		crispText(yesBtn.label);
		crispText(noBtn.label);
		crispText(backBtn.label);
		crispText(nextBtn.label);
	}

	function startIntroAnimation():Void
	{
		titleText.alpha = 0;
		descText.alpha = 0;
		pageGroups[0].alpha = 0;
		FlxTween.tween(titleText, {alpha: 1}, 0.4, {ease: FlxEase.circOut});
		FlxTween.tween(descText, {alpha: 1}, 0.4, {ease: FlxEase.circOut, startDelay: 0.1});
		FlxTween.tween(pageGroups[0], {alpha: 1}, 0.4, {ease: FlxEase.circOut, startDelay: 0.1});
	}

	function goToPage(target:Int):Void
	{
		if (inTransition || target < 0 || target >= maxPages || target == currentPage) return;
		inTransition = true;
		currentPage = target;
		updateText();
		updateNavButtons();

		for (i in 0...pageGroups.length)
		{
			FlxTween.tween(pageGroups[i], {x: (i - currentPage) * W}, 0.35, {
				ease: FlxEase.circInOut,
				onComplete: function(_) {
					if (i == currentPage) inTransition = false;
				}
			});
		}
	}

	function saveAndExit():Void
	{
		inTransition = true;
		ClientPrefs.data.language = selectedLanguage;
		ClientPrefs.saveSettings();
		leftState = true;

		// 淡出由本状态自己播放；目标状态的淡入交给 MusicBeatState.create()
		FlxTransitionableState.skipNextTransIn = false;
		FlxTransitionableState.skipNextTransOut = false;
		Language.load();

		// 首次设置保存完、语言已加载：先按保存的 splashMode 算出真正的目标状态，
		// 完整性提示插在它前面；提示确认后再进入 logo / splash。
		var target:flixel.FlxState = Main.createPostFirstLaunchState();
		FlxTween.tween(fadeOverlay, {alpha: 1}, 0.45, {
			ease: FlxEase.quadIn,
			onComplete: function(_) {
				#if android
				if (IntegrityWarningState.showAfterFirstLaunch)
				{
					IntegrityWarningState.showAfterFirstLaunch = false;
					IntegrityWarningState.pendingState = target;
					FlxTransitionableState.skipNextTransIn = false;
					FlxTransitionableState.skipNextTransOut = false;
					MusicBeatState.switchState(new IntegrityWarningState(null));
					return;
				}
				#end
				FlxG.switchState(target);
			}
		});
	}
}
