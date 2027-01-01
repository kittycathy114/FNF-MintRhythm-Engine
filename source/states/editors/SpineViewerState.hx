package states.editors;

import flixel.FlxCamera;
import flixel.FlxSprite;
import flixel.FlxG;
import flixel.group.FlxGroup;
import flixel.math.FlxMath;
import flixel.text.FlxText;
import flixel.util.FlxColor;

import backend.Language;
import backend.ui.EditorUITheme;
import haxe.ui.constants.Priority;
import haxe.ui.constants.ScrollMode;
import haxe.ui.constants.ScrollPolicy;
import haxe.ui.events.MouseEvent as UIMouseEvent;
import haxe.ui.backend.flixel.MouseHelper;
import haxe.ui.core.Component;
import haxe.ui.core.Screen;
import haxe.ui.components.Button;
import haxe.ui.components.CheckBox;
import haxe.ui.components.DropDown;
import haxe.ui.components.Label;
import haxe.ui.components.HorizontalSlider;
import haxe.ui.components.TextArea;
import haxe.ui.containers.Box;
import haxe.ui.containers.HBox;
import haxe.ui.containers.ScrollView;
import haxe.ui.containers.VBox;
import states.editors.content.FileDialogHandler;
#if android
import mobile.backend.AndroidFilePicker;
#end
import spineflixel.SpineViewerTextureLoader;
import mobile.backend.StorageUtil;

import spine.SkeletonData;
import spine.Physics;
import spine.SkeletonJson;
import spine.SkeletonBinary;
import spine.atlas.TextureAtlas;
import spine.attachments.AtlasAttachmentLoader;
import spine.animation.AnimationStateData;
import spine.flixel.NoCullSkeletonSprite;
import spine.attachments.RegionAttachment;
import spine.attachments.MeshAttachment;
import spine.atlas.TextureAtlasRegion;
import flixel.graphics.FlxGraphic;
import openfl.display.BitmapData;
import openfl.geom.Matrix;
import openfl.geom.Rectangle;

#if desktop
import lime.app.Application;
#end

#if cpp
import cpp.vm.Gc;
#end

/**
 * Spine Viewer — a toolbox editor that displays one or more Spine characters
 * loaded directly from disk, with free controls (pan / zoom) and buttons to
 * pick the `.atlas`, `.skel` and `.json` files.
 *
 * Multi-character mode (each character is independently controlled):
 *   - "Add" loads another character (it is appended and becomes the active one).
 *   - Click a character on the canvas to select it (the right panel then shows
 *     THAT character's animations / skins).
 *   - Drag a character to move it; drag empty space to pan all characters.
 *   - Ctrl + mouse wheel (or [ ] / +/- / on-screen buttons) zooms the active
 *     character; hold Shift for 4x wheel speed. Shift + wheel over the side
 *     lists also scrolls 4x faster (same shiftMult convention as Psych).
 *   - Right panel: play an animation / cycle skin / toggle loop for the active
 *     character. "◀ Char" / "Char ▶" switch the active character; "Del Char"
 *     removes it.
 *
 * Note: the flixel camera always stays at zoom = 1. Pan/zoom is done by moving
 * and scaling each skeleton itself, because spine-haxe does not apply the
 * camera zoom to the mesh vertices.
 */
class SpineViewerState extends MusicBeatState
{
	// 四区编辑器布局：顶部双行工具栏 / 左侧角色列表 / 中间画布 / 右侧属性检查器 / 底部状态栏
	static final TOP_BAR_H:Int = 80;
	static final LEFT_W:Int = 230;
	static final RIGHT_W:Int = 340;
	static final STATUS_H:Int = 38; // 固定单行状态栏：多行空间从一开始就交给左右侧栏与画布
	static final HINT_DURATION:Float = 3.0;
	// 与 EditorUITheme 的 .ed-btn.track-N 边框色一致，用于「图层 X」文字着色
	static final TRACK_COLORS:Array<Int> = [
		0xFFB0A2F0, // L0 紫
		0xFF5CD8E8, // L1 青
		0xFF7FD8A0, // L2 绿
		0xFFFFD76E, // L3 金
		0xFFF08AB0, // L4 玫红
		0xFF8AB0F0  // L5+ 蓝
	];

	var uiCam:FlxCamera;
	var uiComponents:Array<Component> = [];
	var leftPanel:Box;
	var rightPanel:Box;
	var leftPanelVisible:Bool = true;
	var rightPanelVisible:Bool = true;
	var leftHandle:FlxSprite;
	var rightHandle:FlxSprite;
	var leftHandleX:Float = 0;
	var rightHandleX:Float = 0;
	var leftPanelX:Float = 0;
	var rightPanelX:Float = 0;
	var slideTime:Float = 0;

	// 亚克力毛玻璃：HaxeUI-flixel 没有 backdrop-filter，Flixel 默认 tile 渲染下
	// FlxCamera.buffer 为 null；改为在面板下方铺程序化磨砂质感层，配合半透明
	// HaxeUI 面板让画布/角色自然透出。
	var acrylicSprites:Array<FlxSprite> = [];
	var acrylicRects:Array<Rectangle> = [];

	var charGroup:FlxGroup;

	var characters:Array<SpineCharacter> = [];
	var activeChar:SpineCharacter;
	var dragTarget:SpineCharacter;

	var atlasInput:TextArea;
	var skeletonInput:TextArea; // accepts either .skel or .json

	var fileHandler:FileDialogHandler;
	var pendingPicker:String = null; // 'atlas' | 'skeleton'

	#if desktop
	var dropHandler:(String)->Void = null;
	#end

	var animButtons:Array<Button> = [];
	var charButtons:Array<Button> = [];
	var animListBox:VBox;
	var charListBox:VBox;
	var charFilterInput:TextArea;
	var animFilterInput:TextArea;
	var xNumInput:TextArea;
	var yNumInput:TextArea;
	var scaleNumInput:TextArea;
	var gridSprite:FlxSprite;
	var gridBtn:Button;
	var bgm:flixel.sound.FlxSound = null;
	var rightScroll:ScrollView = null;
	var rightScrollTarget:Float = 0;
	var rightScrollSmoothing:Bool = false;

	var exitDialog:Array<Component> = [];
	var spineImportDialog:Array<Component> = [];
	var lastAnimKey:String = '';
	var activeTitleLabel:Label;
	var rSlider:HorizontalSlider;
	var gSlider:HorizontalSlider;
	var bSlider:HorizontalSlider;
	// Set true right after a native file dialog closes; we then wait for the
	// (stray) mouse press that "passes through" to be released before allowing a
	// new canvas drag, so it doesn't grab a character or overwrite the inputs.
	var awaitingMouseRelease:Bool = false;

	var skinBtn:Button;
	var loopBtn:CheckBox;
	// Background-music toggle. When checked (default) the viewer loops
	// romantic-smile.ogg with a fade-in as it enters; unchecking stops it.
	var musicBtn:CheckBox;
	// Smooth-zoom responsiveness. Higher = snappier glide. Used via
	// 1 - exp(-rate * dt) so the feel is frame-rate independent.
	var zoomSmoothRate:Float = 14;
	var infoLabel:Label;
	var hintLabel:Label;
	var statusBar:Box;
	var leftScroll:ScrollView;
	var hintAlpha:Float = 1;
	var hintActive:Bool = true;
	var hintTimer:Float = HINT_DURATION;
	var memLabel:Label;
	var memPeak:Float = 0;
	var trackLabel:Label;

	// 角色动画/物理更新帧率上限（0 = 不限）；只作用于本编辑器内的角色，
	// 不影响 UI、画布拖动与输入刷新。桌面默认 120，移动端默认 30。
	static final CHAR_FPS_CHOICES:Array<Int> = [15, 20, 24, 25, 30, 40, 45, 50, 60, 75, 90, 100, 120, 144, 165, 240, 0]; // 0 = 不限
	var charFpsDropDown:DropDown;
	var charFps:Float = 0;

	var dragging:Bool = false;
	var dragStartMouseX:Float = 0;
	var dragStartMouseY:Float = 0;
	// Frames during which canvas click/drag is ignored, so a click that
	// "passes through" when a native file dialog closes doesn't grab/drag a
	// character or overwrite the path inputs via selectChar().
	var inputLockFrames:Int = 0;

	override function create()
	{
		#if DISCORD_ALLOWED
		DiscordClient.changePresence("Spine Viewer", null);
		#end

		// super.create() initializes the psych camera and RESETS FlxG.cameras,
		// which would destroy any camera added before it. So initialize first.
		super.create();

		// 进入本 state 时临时隐藏全局 FPS 计数器（不受 showFPS 设置影响），
		// 退出时还原；左下角改用自建内存信息文本显示内存占用。
		Main.forceHideFPS = true;
		if (Main.fpsVar != null)
			Main.fpsVar.visible = false;

		FlxG.camera.bgColor = 0xFF1a1a24;

		// Reset main camera (used for the Spine characters only)
		FlxG.camera.zoom = 1;
		FlxG.camera.scroll.set(0, 0);

		// Single shared camera. Layering is controlled by FlxGroup order, not by
		// camera stacking (a separately-added camera ended up rendered *behind*
		// the default camera, putting characters on top of the UI).
		uiCam = FlxG.camera;

		// Group that holds every Spine character. Added before the UI so all
		// characters always render behind the UI.
		charGroup = new FlxGroup();
		add(charGroup);

		FlxG.mouse.visible = true;

		EditorUITheme.init();
		buildUI();
		initHandles();
		EditorUITheme.sync();

		// Enter the viewer with looping background music and a fade-in.
		startMusic();


		fileHandler = new FileDialogHandler();

		// 不启用 Psych 虚拟触控板：桌面触屏上它 alpha=0 不可见却仍会响应触摸，
		// 把点选/滑动误判成方向键、A/B/E，导致角色漂移、误弹退出等 UI 错乱。
		// 画布/UI 的触控统一交给 Flixel 鼠标事件与 HaxeUI 处理。

		#if desktop
		// Drag & drop a .atlas / .skel / .json file onto the window as a
		// reliable alternative to the native file dialog.
		dropHandler = function(path:String)
		{
			path = path.replace('\\', '/');
			var lower:String = path.toLowerCase();
					if (lower.endsWith('.atlas'))
						atlasInput.text = path;
					else if (lower.endsWith('.skel') || lower.endsWith('.json'))
						skeletonInput.text = path;
			else
			{
				showHint(Language.get('spine_err_drop_type'));
				return;
			}
			showHint(Language.get('spine_err_drop_ok'));
		};
		Application.current.window.onDropFile.add(dropHandler);
		#end
	}

	override function destroy()
	{
		#if desktop
		if (dropHandler != null && Application.current != null && Application.current.window != null)
			Application.current.window.onDropFile.remove(dropHandler);
		dropHandler = null;
		#end

		// 离开界面时立即停止流式背景音乐，避免串到其它 state
		stopMusic(true);

		if (fileHandler != null)
		{
			fileHandler.destroy();
			fileHandler = null;
		}
		// 还原 FPS 计数器的可见性（恢复为 showFPS 设置）。
		Main.forceHideFPS = false;
		Main.updateFPSCounterVisibility();
		clearUI();
		characters = [];
		activeChar = null;
		super.destroy();
	}

	/** 为顶栏 / 左栏 / 右栏 / 状态栏建立毛玻璃底层（位于角色之上、HaxeUI 之下） */
	function initAcrylic():Void
	{
		clearAcrylic();
		var W:Int = Std.int(FlxG.width);
		var H:Int = Std.int(FlxG.height);
		var bodyH:Int = H - TOP_BAR_H - STATUS_H;
		var rects:Array<Rectangle> = [
			new Rectangle(0, 0, W, TOP_BAR_H),
			new Rectangle(0, TOP_BAR_H, LEFT_W, bodyH),
			new Rectangle(W - RIGHT_W, TOP_BAR_H, RIGHT_W, bodyH),
			new Rectangle(0, H - STATUS_H, W, STATUS_H)
		];
		for (i in 0...rects.length)
		{
			var r:Rectangle = rects[i];
			var sp:FlxSprite = new FlxSprite(r.x, r.y);
			sp.makeGraphic(Std.int(r.width), Std.int(r.height), 0x00000000, true);
			sp.scrollFactor.set();
			sp.active = false;
			add(sp);
			acrylicSprites.push(sp);
			acrylicRects.push(r);
			bakeAcrylic(sp.pixels, Std.int(r.width), Std.int(r.height), i + 1);
			sp.pixels = sp.pixels;
		}
	}

	function clearAcrylic():Void
	{
		for (sp in acrylicSprites)
		{
			remove(sp, true);
			sp.destroy();
		}
		acrylicSprites = [];
		acrylicRects = [];
	}

	/**
	 * 一次性烘焙亚克力质感：低频柔光斑块（模拟模糊后的色块）+ 细密磨砂噪点
	 * + 顶部高光/底部暗边。配合半透明 HaxeUI 面板，画布与角色会真实透出。
	 */
	static function bakeAcrylic(bd:BitmapData, w:Int, h:Int, seed:Int):Void
	{
		if (bd == null) return;
		bd.fillRect(bd.rect, 0x00000000);
		var step:Int = 8;
		var cols:Int = Std.int(Math.ceil(w / step));
		var rows:Int = Std.int(Math.ceil(h / step));
		for (gy in 0...rows)
		{
			for (gx in 0...cols)
			{
				var nx:Float = (gx * step) / w;
				var ny:Float = (gy * step) / h;
				var glow:Float = 0.5 + 0.5 * Math.sin(nx * 5.2 + ny * 3.1 + seed) * Math.cos(nx * 2.3 - ny * 4.4 + seed * 0.7);
				var a:Int = Std.int(18 + glow * 30); // 7%~19% 淡紫白柔光
				var rw:Int = Std.int(Math.min(step, w - gx * step));
				var rh:Int = Std.int(Math.min(step, h - gy * step));
				bd.fillRect(new Rectangle(gx * step, gy * step, rw, rh), (a << 24) | 0xEDEBFF);
			}
		}
		// 稀疏磨砂颗粒（确定性 LCG，不刺眼）
		var s:Int = 1337 + seed * 7919;
		var dots:Int = Std.int(w * h / 120);
		for (i in 0...dots)
		{
			s = (s * 1103515245 + 12345) & 0x7fffffff;
			var px:Int = s % w;
			s = (s * 1103515245 + 12345) & 0x7fffffff;
			var py:Int = s % h;
			bd.setPixel32(px, py, 0x28FFFFFF);
		}
		bd.fillRect(new Rectangle(0, 0, w, 1), 0x55FFFFFF); // 顶部高光
		bd.fillRect(new Rectangle(0, h - 1, w, 1), 0x30000000); // 底部暗边
	}

	function buildUI():Void
	{
		var W:Float = FlxG.width;
		var H:Float = FlxG.height;
		var bodyH:Float = H - TOP_BAR_H - STATUS_H;

		// 先于 HaxeUI root 加入 state，保证毛玻璃层位于 UI 面板之下、角色之上
		initAcrylic();

		var root:Box = new Box();
		root.width = W; root.height = H;
		uiComponents.push(EditorUITheme.track(root));

		// 画布棋盘网格（一次性烘焙，默认开启，便于查看透明区域）
		gridSprite = new FlxSprite(0, TOP_BAR_H);
		gridSprite.pixels = createGridBmp(Std.int(W), Std.int(bodyH));
		gridSprite.visible = true;
		gridSprite.scrollFactor.set();
		add(gridSprite);
		remove(gridSprite);
		insert(0, gridSprite); // 网格位于角色画布之下

		// ===== 顶部双行工具栏（20px 点阵字，完整标签不挤压） =====
		var toolbar:Box = new Box();
		toolbar.addClass('ed-toolbar');
		toolbar.addClass('ed-glass');
		toolbar.x = 0; toolbar.y = 0;
		toolbar.width = W; toolbar.height = TOP_BAR_H;
		root.addComponent(EditorUITheme.abs(toolbar));

		// 第一行：资源路径 + 预设读写
		var row1:HBox = new HBox();
		row1.x = 8; row1.y = 6;
		row1.height = 32;
		row1.horizontalSpacing = 6;
		row1.verticalAlign = 'center';
		toolbar.addComponent(EditorUITheme.abs(row1));

		row1.addComponent(fixedLabel(Language.get('spine_atlas'), 56));
		atlasInput = EditorUITheme.inputPlaceholder('path/to/char.atlas');
		atlasInput.width = 270; atlasInput.height = 32;
		row1.addComponent(atlasInput);
		row1.addComponent(fixedButton(Language.get(#if android 'spine_browse_folder' #else 'spine_browse' #end), () -> openPicker('atlas'), 86, 32, 'ed-tab'));

		row1.addComponent(fixedLabel(Language.get('spine_skel'), 52));
		skeletonInput = EditorUITheme.inputPlaceholder('path/to/char.skel or .json');
		skeletonInput.width = 270; skeletonInput.height = 32;
		row1.addComponent(skeletonInput);
		row1.addComponent(fixedButton(Language.get(#if android 'spine_browse_folder' #else 'spine_browse' #end), () -> openPicker('skeleton'), 86, 32, 'ed-tab'));

		var sp1:Box = new Box(); sp1.percentWidth = 100;
		row1.addComponent(sp1);
		row1.addComponent(fixedButton(Language.get('spine_load_preset'), openPresetPicker, 132, 32, 'ed-tab'));
		row1.addComponent(fixedButton(Language.get('spine_save_preset'), savePreset, 132, 32, 'ed-tab'));

		// 第二行：角色 / 视图操作
		var row2:HBox = new HBox();
		row2.x = 8; row2.y = 42;
		row2.height = 32;
		row2.horizontalSpacing = 6;
		row2.verticalAlign = 'center';
		toolbar.addComponent(EditorUITheme.abs(row2));

		row2.addComponent(fixedButton(Language.get('spine_add_char'), addCharacter, 150, 32, 'ed-tab active'));
		row2.addComponent(fixedButton(Language.get('spine_delete'), deleteActiveChar, 90, 32, 'ed-tab danger'));
		row2.addComponent(fixedLabel('|', 8, 'muted'));
		row2.addComponent(fixedButton(Language.get('spine_reset_view'), resetCamera, 118, 32, 'ed-tab'));
		row2.addComponent(fixedButton(Language.get('spine_zoom_out'), () -> zoomActive(0.9), 86, 32, 'ed-tab'));
		row2.addComponent(fixedButton(Language.get('spine_zoom_in'), () -> zoomActive(1.1), 86, 32, 'ed-tab'));
		gridBtn = fixedButton(Language.get('spine_grid'), toggleGrid, 84, 32, 'ed-tab active');
		row2.addComponent(gridBtn);
		row2.addComponent(fixedLabel('|', 8, 'muted'));
		var globalToggles:HBox = new HBox();
		globalToggles.horizontalSpacing = 8;
		globalToggles.verticalAlign = 'center';
		loopBtn = makeCheck(true, function(_) toggleLoop());
		globalToggles.addComponent(loopBtn);
		// 复选框与文字保持同组对齐，不单独给 Label 加顶部补偿
		globalToggles.addComponent(EditorUITheme.label(Language.get('spine_loop')));
		musicBtn = makeCheck(true, function(_) toggleMusic());
		globalToggles.addComponent(musicBtn);
		globalToggles.addComponent(EditorUITheme.label(Language.get('spine_music')));
		row2.addComponent(globalToggles);
		row2.addComponent(fixedLabel('|', 8, 'muted'));
		var defaultFpsIdx:Int = CHAR_FPS_CHOICES.indexOf(#if mobile 30 #else 120 #end); // 按数值查找，增删档位不影响默认值
		charFps = CHAR_FPS_CHOICES[defaultFpsIdx];
		var fpsLabels:Array<String> = [];
		for (v in CHAR_FPS_CHOICES)
			fpsLabels.push(v == 0 ? Language.get('spine_fps_unlimited') : Std.string(v) + ' FPS');
		row2.addComponent(fixedLabel(Language.get('spine_char_fps'), 100, 'muted'));
		charFpsDropDown = EditorUITheme.dropDown(fpsLabels, defaultFpsIdx, onCharFpsChanged);
		charFpsDropDown.id = 'ed-fps-dropdown'; // popup 会加 ed-fps-dropdown-popup 类用于主题化
		charFpsDropDown.dropdownWidth = 140;
		charFpsDropDown.dropdownSize = Std.int(Math.min(CHAR_FPS_CHOICES.length, 12)); // 超出部分滚动，避免移动端弹窗过高
		charFpsDropDown.width = 140; charFpsDropDown.height = 32;
		row2.addComponent(charFpsDropDown);
		var sp2:Box = new Box(); sp2.percentWidth = 100;
		row2.addComponent(sp2);
		row2.addComponent(fixedButton(Language.get('spine_back'), requestExit, 90, 32, 'ed-tab'));

		// ===== 左侧角色列表 + 过滤 =====
		leftPanel = new Box();
		leftPanel.addClass('ed-panel');
		leftPanel.addClass('ed-glass');
		leftPanel.x = 0; leftPanel.y = TOP_BAR_H;
		leftPanel.width = LEFT_W; leftPanel.height = bodyH;
		root.addComponent(EditorUITheme.abs(leftPanel));

		leftPanel.addComponent(absAt(EditorUITheme.head(Language.get('spine_characters')), 8, 4));
		charFilterInput = EditorUITheme.inputPlaceholder(Language.get('spine_filter_chars'));
		charFilterInput.addClass('ed-glass-input');
		charFilterInput.x = 6; charFilterInput.y = 36;
		charFilterInput.width = LEFT_W - 12; charFilterInput.height = 32;
		charFilterInput.registerEvent(haxe.ui.events.UIEvent.CHANGE, function(_) rebuildCharList());
		leftPanel.addComponent(EditorUITheme.abs(charFilterInput));

		leftScroll = EditorUITheme.scrollView(LEFT_W - 12, bodyH - 80);
		leftScroll.addClass('ed-glass-clear');
		leftScroll.x = 6; leftScroll.y = 74;
		// 高优先级接管滚轮：Shift 时 4 倍速滚动（与右侧列表和原 Psych 的 shiftMult 一致），
		// 并阻止 HaxeUI 默认在 shiftKey 时把滚轮切到横向滚动。
		leftScroll.registerEvent(UIMouseEvent.MOUSE_WHEEL, function(e:UIMouseEvent) {
			e.cancel();
			if (e.ctrlKey) return; // Ctrl+滚轮只缩放角色，不滚动列表
			var mult:Float = e.shiftKey ? 4 : 1;
			var next:Float = leftScroll.vscrollPos - e.delta * 50 * mult;
			leftScroll.vscrollPos = Math.max(0, Math.min(leftScroll.vscrollMax, next));
		}, Priority.HIGH);
		leftPanel.addComponent(EditorUITheme.abs(leftScroll));
		charListBox = new VBox();
		charListBox.width = LEFT_W - 30;
		charListBox.verticalSpacing = 4;
		leftScroll.addComponent(charListBox);

		// ===== 右侧可折叠属性检查器：ScrollView + VBox 自动流式布局 =====
		rightPanel = new Box();
		rightPanel.addClass('ed-panel');
		rightPanel.addClass('ed-glass');
		rightPanel.x = W - RIGHT_W; rightPanel.y = TOP_BAR_H;
		rightPanel.width = RIGHT_W; rightPanel.height = bodyH;
		root.addComponent(EditorUITheme.abs(rightPanel));

		rightScroll = EditorUITheme.scrollView(RIGHT_W - 2, bodyH - 2);
		rightScroll.x = 1; rightScroll.y = 1;
		rightScroll.addClass('ed-right-scroll');
		rightScroll.addClass('ed-glass-clear');
		// 只允许纵向滚动；桌面端禁用鼠标拖拽滚动（仅滚轮/拖滚动条），
		// 移动端用 HaxeUI 原生惯性触控滚动，避免与 Windows 的「触摸转鼠标」双路输入打架。
		rightScroll.horizontalScrollPolicy = ScrollPolicy.NEVER;
		rightScroll.verticalScrollPolicy = ScrollPolicy.AUTO;
		#if mobile
		rightScroll.scrollMode = ScrollMode.INERTIAL;
		#else
		rightScroll.scrollMode = ScrollMode.NORMAL;
		#end
		// 高优先级接管滚轮，改为逐帧 lerp 的平滑滚动（覆盖 HaxeUI 默认 50px 硬跳）；
		// Shift 时 4 倍速滚动，与 BaseOptionsMenu / CharacterEditorState 的 shiftMult 一致。
		rightScroll.registerEvent(UIMouseEvent.MOUSE_WHEEL, function(e:UIMouseEvent) {
			e.cancel();
			if (e.ctrlKey) return; // Ctrl+滚轮只缩放角色，不滚动列表
			if (!rightScrollSmoothing) { rightScrollTarget = rightScroll.vscrollPos; rightScrollSmoothing = true; }
			var mult:Float = e.shiftKey ? 4 : 1;
			rightScrollTarget = Math.max(0, Math.min(rightScroll.vscrollMax, rightScrollTarget - e.delta * 44 * mult));
		}, Priority.HIGH);
		// 手动拖拽滚动条时立即中止平滑目标，避免 update() 与拖动互相拉扯
		rightScroll.registerEvent(UIMouseEvent.MOUSE_DOWN, function(_) rightScrollSmoothing = false, Priority.HIGH);
		#if !mobile
		// Windows 11 触屏默认被 SDL/Lime 转成普通鼠标事件（FlxG.touches 始终为空），
		// 因此桌面端用「带阈值的拖动」同时覆盖触屏滑动与鼠标滚轮：
		// 拖动超 10px 才滚动并清掉 HaxeUI 按下目标，避免抬手误触按钮；输入框/滚动条不参与。
		var dragActive:Bool = false;
		var dragMoved:Bool = false;
		var dragStartY:Float = 0;
		var dragLastY:Float = 0;
		rightScroll.registerEvent(UIMouseEvent.MOUSE_DOWN, function(e:UIMouseEvent) {
			dragActive = false;
			var t:Component = e.target;
			while (t != null && t != rightScroll)
			{
				if (t.hasTextInput() || Std.isOfType(t, haxe.ui.components.Scroll))
					return;
				t = t.parentComponent;
			}
			dragActive = true;
			dragMoved = false;
			dragStartY = e.screenY;
			dragLastY = e.screenY;
		}, Priority.HIGH);
		rightScroll.registerEvent(UIMouseEvent.MOUSE_MOVE, function(e:UIMouseEvent) {
			if (!dragActive || !e.buttonDown) { dragActive = false; return; }
			if (!dragMoved && Math.abs(e.screenY - dragStartY) > 10)
			{
				dragMoved = true;
				rightScrollSmoothing = false;
				rightScrollTarget = rightScroll.vscrollPos;
				@:privateAccess MouseHelper._mouseDownLeft = null;
			}
			if (dragMoved)
			{
				var dy:Float = e.screenY - dragLastY;
				rightScrollTarget = Math.max(0, Math.min(rightScroll.vscrollMax, rightScrollTarget - dy));
				rightScroll.vscrollPos = rightScrollTarget;
			}
			dragLastY = e.screenY;
		}, Priority.HIGH);
		rightScroll.registerEvent(UIMouseEvent.MOUSE_UP, function(_) dragActive = false, Priority.HIGH);
		#end
		rightPanel.addComponent(EditorUITheme.abs(rightScroll));

		// 预留竖向滚动条宽度，杜绝内容触发横向滚动
		var innerW:Float = RIGHT_W - 36;
		var rightContent:VBox = new VBox();
		rightContent.width = innerW;
		rightContent.verticalSpacing = 6;
		rightContent.padding = 4;
		rightScroll.addComponent(rightContent);

		activeTitleLabel = EditorUITheme.label(Language.get('spine_no_character'), 'gold');
		activeTitleLabel.width = innerW;
		rightContent.addComponent(activeTitleLabel);

		// Character 分节（Loop / Music 已移到顶部工具栏）
		var charBody:Box = new Box();
		charBody.x = 0; charBody.width = innerW; charBody.height = 100;
		skinBtn = fixedButton(Language.get('spine_skin') + ': —', cycleSkin, innerW, 32);
		charBody.addComponent(absAt(skinBtn, 0, 4));
		var xyRow:HBox = new HBox();
		xyRow.horizontalSpacing = 4;
		xyRow.addComponent(fixedLabel('X', 22));
		xNumInput = EditorUITheme.input('0'); xNumInput.width = 76; xNumInput.height = 30;
		xNumInput.registerEvent(haxe.ui.events.UIEvent.CHANGE, function(_) applyTransformInputs());
		xyRow.addComponent(xNumInput);
		xyRow.addComponent(fixedLabel('Y', 22));
		yNumInput = EditorUITheme.input('0'); yNumInput.width = 76; yNumInput.height = 30;
		yNumInput.registerEvent(haxe.ui.events.UIEvent.CHANGE, function(_) applyTransformInputs());
		xyRow.addComponent(yNumInput);
		xyRow.addComponent(fixedLabel('S', 22));
		scaleNumInput = EditorUITheme.input('1'); scaleNumInput.width = 62; scaleNumInput.height = 30;
		scaleNumInput.registerEvent(haxe.ui.events.UIEvent.CHANGE, function(_) applyTransformInputs());
		xyRow.addComponent(scaleNumInput);
		charBody.addComponent(absAt(xyRow, 0, 44));
		addSection(rightContent, Language.get('spine_section_character'), charBody);

		// RGB 分节
		var rgbBody:Box = new Box();
		rgbBody.x = 0; rgbBody.width = innerW; rgbBody.height = 104;
		rSlider = makeRGBSlider('R', 0xFFE07A7A, 0, 4, innerW, rgbBody);
		gSlider = makeRGBSlider('G', 0xFF7FD8A0, 0, 38, innerW, rgbBody);
		bSlider = makeRGBSlider('B', 0xFF7FD8E8, 0, 72, innerW, rgbBody);
		addSection(rightContent, Language.get('spine_section_rgb'), rgbBody);

		// Layer 分节（- / + / Layer / Clr / All / ◀ Prev / Next ▶）
		var layerBody:Box = new Box();
		layerBody.x = 0; layerBody.width = innerW; layerBody.height = 82;
		var trackRow:HBox = new HBox();
		trackRow.horizontalSpacing = 4;
		trackRow.addComponent(fixedButton('-', decTrack, 36, 30));
		trackRow.addComponent(fixedButton('+', incTrack, 36, 30));
		trackLabel = EditorUITheme.label(StringTools.replace(Language.get('spine_layer_label'), '{0}', '0'));
		trackLabel.width = 88;
		trackRow.addComponent(trackLabel);
		trackRow.addComponent(fixedButton(Language.get('spine_clear_layer'), clearTrack, 56, 30));
		trackRow.addComponent(fixedButton(Language.get('spine_clear_all'), clearAllTracks, 56, 30));
		layerBody.addComponent(absAt(trackRow, 0, 4));
		var navRow:HBox = new HBox();
		navRow.horizontalSpacing = 6;
		var halfNav:Int = Std.int((innerW - 6) / 2);
		navRow.addComponent(fixedButton(Language.get('spine_prev_char'), () -> cycleActiveChar(-1), halfNav, 30, 'ed-tab'));
		navRow.addComponent(fixedButton(Language.get('spine_next_char'), () -> cycleActiveChar(1), halfNav, 30, 'ed-tab'));
		layerBody.addComponent(absAt(navRow, 0, 42));
		addSection(rightContent, Language.get('spine_section_layer'), layerBody);

		// Animations 分节：不再嵌套第二层 ScrollView，列表自然展开，整块右栏共用一个滚动条
		var animBody:VBox = new VBox();
		animBody.width = innerW;
		animBody.verticalSpacing = 4;
		animFilterInput = EditorUITheme.inputPlaceholder(Language.get('spine_search_anims'));
		animFilterInput.addClass('ed-glass-input');
		animFilterInput.width = innerW; animFilterInput.height = 32;
		animFilterInput.registerEvent(haxe.ui.events.UIEvent.CHANGE, function(_) buildAnimList());
		animBody.addComponent(animFilterInput);
		animListBox = new VBox();
		animListBox.width = innerW;
		animListBox.verticalSpacing = 2;
		animBody.addComponent(animListBox);
		addSection(rightContent, Language.get('spine_section_animations'), animBody);

		// ===== 底部状态栏 =====
		statusBar = new Box();
		statusBar.addClass('ed-status');
		statusBar.addClass('ed-glass');
		statusBar.x = 0; statusBar.y = H - STATUS_H;
		statusBar.width = W; statusBar.height = STATUS_H;
		root.addComponent(EditorUITheme.abs(statusBar));

		// 提示行放在状态栏上方的独立浮层，带半透明深色底板，避免背景贴图压住文字
		hintLabel = EditorUITheme.label('', 'muted');
		hintLabel.addClass('ed-hint-bar');
		hintLabel.x = 8; hintLabel.y = H - STATUS_H - 26;
		hintLabel.width = W - 16; hintLabel.height = 24;
		root.addComponent(EditorUITheme.abs(hintLabel));

		// 状态栏信息行：两个标签直接绝对定位，避免 HBox + percentWidth 弹性间隔
		// 在文本长度变化后不重排、把右侧 infoLabel 推出可视范围的问题。
		memLabel = EditorUITheme.label('', 'cyan');
		memLabel.x = 12; memLabel.y = 8;
		memLabel.width = 360;
		statusBar.addComponent(EditorUITheme.abs(memLabel));
		infoLabel = EditorUITheme.label('', 'green');
		infoLabel.addClass('ed-info-right');
		infoLabel.x = 380; infoLabel.y = 8;
		infoLabel.width = W - 392;
		statusBar.addComponent(EditorUITheme.abs(infoLabel));

		applyPanelVisibility();

		// 从「无提示」态起步，让开场提示也带渐显动效（不动任何布局）
		hintAlpha = 0;
		hintActive = false;
		hintTimer = 0;
		showHint(Language.get('spine_hint_intro'));
		rebuildCharList();
		buildAnimList();
		updateInfo();
		EditorUITheme.crisp(root);
		EditorUITheme.sync();
	}

	/** 在 VBox 内容容器中压入一个可折叠分节：标题按钮 + 内容体，VBox 自动排布 */
	function addSection(parent:VBox, title:String, body:Box):Void
	{
		var hdr:Button = null;
		hdr = fixedButton(title + ' ▾', function() {
			var collapsed:Bool = !body.hidden;
			body.hidden = collapsed;
			// VBox(VerticalLayout) 只跳过 includeInLayout=false 的子项，不认 hidden；
			// 必须同步关掉布局占位，否则折叠后仍留下整块空白并把滚动范围撑大。
			body.includeInLayout = !collapsed;
			if (collapsed)
			{
				rightScrollSmoothing = false;
				rightScrollTarget = 0;
				if (rightScroll != null) rightScroll.vscrollPos = 0;
			}
			hdr.text = title + (collapsed ? ' ▸' : ' ▾');
			EditorUITheme.sync();
		}, Std.int(parent.width), 30, 'ed-section');
		hdr.addClass('ed-glass-item');
		parent.addComponent(hdr);
		parent.addComponent(body);
	}

	function createGridBmp(w:Int, h:Int):BitmapData
	{
		var bmp = new BitmapData(w, h, true, 0x00000000);
		var cell:Int = 32;
		for (y in 0...Std.int(h / cell) + 1)
		{
			for (x in 0...Std.int(w / cell) + 1)
			{
				if ((x + y) % 2 == 0)
					bmp.fillRect(new openfl.geom.Rectangle(x * cell, y * cell, cell, cell), 0x0CFFFFFF);
			}
		}
		return bmp;
	}

	function toggleGrid():Void
	{
		if (gridSprite != null) gridSprite.visible = !gridSprite.visible;
		if (gridBtn != null)
		{
			if (gridSprite.visible) gridBtn.addClass('active');
			else gridBtn.removeClass('active');
			EditorUITheme.sync();
		}
	}

	function toggleLeftPanel():Void
	{
		leftPanelVisible = !leftPanelVisible;
		applyPanelVisibility();
	}

	function toggleRightPanel():Void
	{
		rightPanelVisible = !rightPanelVisible;
		applyPanelVisibility();
	}

	/** 用 FlxSprite 做边缘三角把手，避开 HaxeUI 默认布局把先加入后设坐标的子项归零 */
	function initHandles():Void
	{
		if (leftHandle != null) { remove(leftHandle, true); leftHandle.destroy(); }
		if (rightHandle != null) { remove(rightHandle, true); rightHandle.destroy(); }
		leftHandle = new FlxSprite(0, TOP_BAR_H + 2);
		leftHandle.pixels = bakeHandle(true);
		leftHandle.scrollFactor.set();
		rightHandle = new FlxSprite(0, TOP_BAR_H + 2);
		rightHandle.pixels = bakeHandle(false);
		rightHandle.scrollFactor.set();
		add(leftHandle);
		add(rightHandle);
		applyPanelVisibility();
	}

	static function bakeHandle(pointLeft:Bool):BitmapData
	{
		var w:Int = 22, h:Int = 44;
		var bd:BitmapData = new BitmapData(w, h, true, 0x00000000);
		bd.fillRect(new Rectangle(0, 0, w, h), 0xDD4A4668);
		bd.fillRect(new Rectangle(0, 0, w, 1), 0xFF9A96C0);
		bd.fillRect(new Rectangle(0, 0, 1, h), 0xFF9A96C0);
		bd.fillRect(new Rectangle(w - 1, 0, 1, h), 0xFF9A96C0);
		bd.fillRect(new Rectangle(0, h - 1, w, 1), 0xFF9A96C0);
		var cx:Int = 11, cy:Int = 22;
		for (y in 0...h)
			for (x in 0...w)
			{
				var dx:Int = pointLeft ? (x - (cx - 5)) : ((cx + 5) - x);
				if (dx >= 0 && dx <= 10 && Math.abs(y - cy) <= dx)
					bd.setPixel32(x, y, 0xFFFFFFFF);
			}
		return bd;
	}

	/** 直接切换左右侧栏显示/隐藏（无滑动插值，避免 HaxeUI 坐标缓存导致的动效异常） */
	function applyPanelVisibility():Void
	{
		var W:Float = FlxG.width;
		leftPanelX = leftPanelVisible ? 0 : -LEFT_W;
		rightPanelX = rightPanelVisible ? W - RIGHT_W : W;
		if (leftPanel != null) leftPanel.hidden = !leftPanelVisible;
		if (rightPanel != null) rightPanel.hidden = !rightPanelVisible;
		if (leftHandle != null) leftHandle.flipX = !leftPanelVisible;
		if (rightHandle != null) rightHandle.flipX = !rightPanelVisible;
		applyPanelPositions();
		EditorUITheme.sync();
	}

	function applyPanelPositions():Void
	{
		if (leftPanel != null) leftPanel.x = leftPanelX;
		if (rightPanel != null) rightPanel.x = rightPanelX;
		// 毛玻璃底层顺序：toolbar / left / right / status
		if (acrylicSprites.length >= 3)
		{
			acrylicSprites[1].x = leftPanelX;
			acrylicSprites[2].x = rightPanelX;
			acrylicSprites[1].visible = leftPanelVisible;
			acrylicSprites[2].visible = rightPanelVisible;
		}
		var hy:Float = TOP_BAR_H + 2;
		if (leftHandle != null)
		{
			// 向外延伸：显示时贴在左栏右外侧，收起时停在屏幕左边缘
			leftHandle.x = leftPanelX + LEFT_W;
			leftHandle.y = hy;
		}
		if (rightHandle != null)
		{
			// 向外延伸：显示时贴在右栏左外侧，收起时停在屏幕右边缘
			rightHandle.x = rightPanelX - rightHandle.width;
			rightHandle.y = hy;
		}
	}

	/** 把手轻微呼吸动效 */
	function updateHandles(elapsed:Float):Void
	{
		slideTime += elapsed;
		var pulse:Float = 0.86 + 0.14 * Math.sin(slideTime * 3.5);
		if (leftHandle != null) leftHandle.alpha = pulse;
		if (rightHandle != null) rightHandle.alpha = pulse;
	}

	var updatingTransformInputs:Bool = false;

	/** 把当前角色的实时坐标/缩放回填到右侧数值栏（拖拽、键盘移动、缩放时同步） */
	function syncTransformInputs():Void
	{
		if (activeChar == null || updatingTransformInputs || EditorUITheme.isTyping())
			return;
		var s = activeChar.sprite;
		var nx:String = Std.string(Math.round(s.x));
		var ny:String = Std.string(Math.round(s.y));
		var ns:String = Std.string(Math.round(Math.abs(s.scaleX) * 100) / 100);
		var changed:Bool = (xNumInput != null && xNumInput.text != nx)
			|| (yNumInput != null && yNumInput.text != ny)
			|| (scaleNumInput != null && scaleNumInput.text != ns);
		if (!changed) return;
		updatingTransformInputs = true;
		if (xNumInput != null && xNumInput.text != nx) xNumInput.text = nx;
		if (yNumInput != null && yNumInput.text != ny) yNumInput.text = ny;
		if (scaleNumInput != null && scaleNumInput.text != ns) scaleNumInput.text = ns;
		updatingTransformInputs = false;
	}

	/** 将右侧 X/Y/Scale 数值栏写回当前角色 */
	function applyTransformInputs():Void
	{
		if (activeChar == null || updatingTransformInputs) return;
		var nx:Float = Std.parseFloat(xNumInput.text);
		var ny:Float = Std.parseFloat(yNumInput.text);
		var ns:Float = Std.parseFloat(scaleNumInput.text);
		if (!Math.isNaN(nx)) { activeChar.vX = nx; activeChar.sprite.x = nx; }
		if (!Math.isNaN(ny)) { activeChar.vY = ny; activeChar.sprite.y = ny; }
		if (!Math.isNaN(ns) && ns > 0)
		{
			activeChar.vMagX = ns; activeChar.vMagY = ns;
			activeChar.sprite.scaleX = ns * (activeChar.sprite.flipX ? -1 : 1);
			activeChar.sprite.scaleY = ns * (activeChar.sprite.flipY ? -1 : 1);
		}
	}

	function absAt(comp:Component, x:Float, y:Float):Component
	{
		comp.x = x; comp.y = y;
		return EditorUITheme.abs(comp);
	}

	function fixedLabel(text:String, w:Float, cls:String = ''):Label
	{
		var l:Label = EditorUITheme.label(text, cls);
		l.width = w;
		if (text != '|') l.addClass('ed-top-label');
		return l;
	}

	function fixedButton(text:String, cb:Void->Void, w:Float, h:Float, cls:String = ''):Button
	{
		var b:Button = EditorUITheme.button(text, cb, cls);
		b.width = w; b.height = h;
		return b;
	}

	function makeCheck(selected:Bool, cb:Bool->Void):CheckBox
	{
		var c:CheckBox = new CheckBox();
		c.addClass('ed-checkbox');
		c.allowFocus = false;
		c.selected = selected;
		c.registerEvent(haxe.ui.events.UIEvent.CHANGE, function(_) cb(c.selected));
		return c;
	}

	function makeRGBSlider(prefix:String, color:Int, x:Float, y:Float, w:Float, parent:Box):HorizontalSlider
	{
		var row:HBox = new HBox();
		row.horizontalSpacing = 6;
		var lbl:Label = EditorUITheme.label(prefix);
		lbl.color = color;
		lbl.width = 18;
		row.addComponent(lbl);
		var s:HorizontalSlider = EditorUITheme.slider(1, function(_) applyActiveRGB());
		s.width = w - 24;
		s.height = 20;
		row.addComponent(s);
		parent.addComponent(absAt(row, x, y));
		return s;
	}

	function clearUI():Void
	{
		for (c in uiComponents)
		{
			try haxe.ui.core.Screen.instance.removeComponent(c) catch (e:Dynamic) {}
			try c.destroy() catch (e:Dynamic) {}
		}
		uiComponents = [];
		exitDialog = [];
		spineImportDialog = [];
		EditorUITheme.clearFocus();
		clearAcrylic();
	}

	// ------------------------------------------------------------------
	// File picking
	// ------------------------------------------------------------------
	function openPicker(type:String):Void
	{
		if (fileHandler == null)
			return;

		if (!fileHandler.completed)
		{
			// A previous dialog may have failed to open; let the user try again.
			fileHandler.completed = true;
		}

		pendingPicker = type;

		#if android
		// Android：SAF 目录选择器，把整个角色文件夹（atlas + skel/json + png）递归复制到缓存后再填路径
		pendingPicker = null;
		AndroidFilePicker.pickDirectoryToCache(function(dir:String) {
			inputLockFrames = 12;
			onAndroidFolderPicked(dir);
		});
		#end

		#if (desktop || (js && html5))
		try
		{
			// IMPORTANT: pass null title and an empty filter (=> show all files).
			// The engine's FileDialogHandler passes these straight into lime's
			// native dialog, and a non-null title / custom filter was causing a
			// hard crash here. We validate the chosen file's extension ourselves
			// in onPickerComplete() instead.
			fileHandler.open(null, null, [], onPickerComplete, null, onPickerError);
		}
		catch (e:Dynamic)
		{
			fileHandler.completed = true;
			showHint(StringTools.replace(Language.get('spine_err_picker_open'), '{0}', Std.string(e)));
		}
		#elseif !android
		// 其它无系统文件对话框的目标：手动填写完整路径
		pendingPicker = null;
		showHint(Language.get('spine_no_picker'));
		#end
	}

	#if android
	/** 从 Android SAF 复制后的目录树里找出 .atlas 与 .skel/.json 并填入输入框 */
	function onAndroidFolderPicked(dir:String):Void
	{
		if (dir == null)
			return;
		var atlases:Array<String> = [];
		var skels:Array<String> = [];
		var jsons:Array<String> = [];
		findSpineFiles(dir, 0, function(p:String) {
			var lower:String = p.toLowerCase();
			if (lower.endsWith('.atlas')) atlases.push(p);
			else if (lower.endsWith('.skel')) skels.push(p);
			else if (lower.endsWith('.json')) jsons.push(p);
		});
		atlases.sort(function(a, b) return a < b ? -1 : (a > b ? 1 : 0));
		skels.sort(function(a, b) return a < b ? -1 : (a > b ? 1 : 0));
		jsons.sort(function(a, b) return a < b ? -1 : (a > b ? 1 : 0));

		// 一个文件夹可能有多个角色：按「同目录 + 同名优先，.skel 优先于 .json」自动配对并全部导入
		var usedSkels:Map<String, Bool> = new Map();
		var pairs:Array<{atlas:String, skel:String}> = [];
		for (atlas in atlases)
		{
			var aDir:String = dirname(atlas);
			var base:String = stripExt(atlas).toLowerCase();
			var matched:String = null;
			for (s in skels)
			{
				if (usedSkels.exists(s) || dirname(s) != aDir) continue;
				if (stripExt(s).toLowerCase() == base) { matched = s; break; }
			}
			if (matched == null)
				for (s in skels)
					if (!usedSkels.exists(s) && dirname(s) == aDir) { matched = s; break; }
			if (matched == null)
				for (s in jsons)
					if (!usedSkels.exists(s) && dirname(s) == aDir) { matched = s; break; }
			if (matched != null)
			{
				usedSkels.set(matched, true);
				pairs.push({atlas: atlas, skel: matched});
			}
		}

		if (atlases.length == 0)
		{
			showHint(Language.get('spine_import_no_atlas'));
			return;
		}
		if (pairs.length == 0)
		{
			showHint(Language.get('spine_import_no_skel'));
			return;
		}

		// 单组直接导入；多组弹选择列表，由玩家勾选要导入的一个或多个角色
		if (pairs.length > 1)
			showSpineFolderPicker(dir, pairs);
		else
			importSpinePairs(pairs);
	}

	#end

	/** 把选中的 atlas/skel 配对全部加载进场景并刷新左右列表 */
	function importSpinePairs(pairs:Array<{atlas:String, skel:String}>):Void
	{
		if (pairs.length == 0) return;
		var loaded:Int = 0;
		var lastPair:{atlas:String, skel:String} = pairs[0];
		var lastChar:SpineCharacter = null;
		for (pair in pairs)
		{
			var ch:SpineCharacter = buildCharacter(pair.atlas, pair.skel, null);
			if (ch != null)
			{
				loaded++;
				lastPair = pair;
				lastChar = ch;
			}
		}
		atlasInput.text = lastPair.atlas;
		skeletonInput.text = lastPair.skel;
		if (loaded > 0 && lastChar != null)
		{
			selectChar(lastChar);
			rebuildCharList();
			lastAnimKey = '';
			buildAnimList();
			updateInfo();
			EditorUITheme.sync();
			showHint(StringTools.replace(Language.get(loaded > 1 ? 'spine_import_multiple' : 'spine_import_ok'), '{0}', Std.string(loaded)));
		}
		else
			showHint(Language.get('spine_err_load_failed'));
	}

	/** 文件夹内有多组骨骼时，弹列表让玩家单选或多选要导入的角色 */
	function showSpineFolderPicker(dir:String, pairs:Array<{atlas:String, skel:String}>):Void
	{
		closeSpineFolderPicker();
		var overlay:Box = new Box();
		overlay.addClass('ed-overlay');
		overlay.x = 0; overlay.y = 0;
		overlay.width = FlxG.width; overlay.height = FlxG.height;
		spineImportDialog.push(EditorUITheme.track(overlay));

		var dlgW:Float = 620;
		var dlgH:Float = 520;
		var box:VBox = new VBox();
		box.addClass('ed-panel');
		box.padding = 16;
		box.verticalSpacing = 10;
		box.width = dlgW; box.height = dlgH;
		box.x = (FlxG.width - dlgW) / 2;
		box.y = (FlxG.height - dlgH) / 2;
		box.addComponent(EditorUITheme.head(Language.get('spine_pick_title')));

		var listScroll:ScrollView = EditorUITheme.scrollView(dlgW - 32, 350);
		listScroll.horizontalScrollPolicy = ScrollPolicy.NEVER;
		var listBox:VBox = new VBox();
		listBox.width = dlgW - 46;
		listBox.verticalSpacing = 4;
		listScroll.addComponent(listBox);
		box.addComponent(listScroll);

		var checks:Array<CheckBox> = [];
		for (pair in pairs)
		{
			var labelText:String = stripExt(pair.atlas);
			var relDir:String = dirname(pair.atlas).substr(dir.length).replace('\\', '/');
			if (relDir.length > 1) labelText += '  (' + relDir.substr(1) + ')';
			var cb:CheckBox = new CheckBox();
			cb.addClass('ed-checkbox');
			cb.allowFocus = false;
			cb.selected = false;
			checks.push(cb);
			var row:HBox = new HBox();
			row.horizontalSpacing = 8;
			row.verticalAlign = 'center';
			row.addComponent(cb);
			var lbl:Label = EditorUITheme.label(labelText);
			lbl.width = dlgW - 110;
			row.addComponent(lbl);
			listBox.addComponent(row);
		}

		var confirmBtn:Button = fixedButton(StringTools.replace(Language.get('spine_pick_confirm'), '{0}', '0'), function() {}, 124, 36, 'ed-tab active');
		function refreshConfirm():Void
		{
			var n:Int = 0;
			for (cb in checks) if (cb.selected) n++;
			confirmBtn.text = StringTools.replace(Language.get('spine_pick_confirm'), '{0}', Std.string(n));
		}
		for (cb in checks)
			cb.registerEvent(haxe.ui.events.UIEvent.CHANGE, function(_) refreshConfirm());

		var btnRow:HBox = new HBox();
		btnRow.horizontalSpacing = 8;
		btnRow.verticalAlign = 'center';
		btnRow.addComponent(fixedButton(Language.get('spine_pick_all'), function() {
			for (cb in checks) cb.selected = true;
			refreshConfirm();
		}, 92, 36, 'ed-tab'));
		btnRow.addComponent(fixedButton(Language.get('spine_pick_none'), function() {
			for (cb in checks) cb.selected = false;
			refreshConfirm();
		}, 92, 36, 'ed-tab'));
		var sp:Box = new Box(); sp.percentWidth = 100;
		btnRow.addComponent(sp);
		btnRow.addComponent(fixedButton(Language.get('spine_cancel'), closeSpineFolderPicker, 92, 36, 'ed-tab'));
		btnRow.addComponent(confirmBtn);
		box.addComponent(btnRow);

		confirmBtn.registerEvent(haxe.ui.events.MouseEvent.CLICK, function(_) {
			var chosen:Array<{atlas:String, skel:String}> = [];
			for (i in 0...checks.length)
				if (checks[i].selected) chosen.push(pairs[i]);
			if (chosen.length == 0)
			{
				showHint(Language.get('spine_pick_none_selected'));
				return;
			}
			closeSpineFolderPicker();
			importSpinePairs(chosen);
		});

		spineImportDialog.push(EditorUITheme.track(box));
		EditorUITheme.crisp(box);
		EditorUITheme.sync();
	}

	function closeSpineFolderPicker():Void
	{
		for (c in spineImportDialog)
		{
			uiComponents.remove(c);
			try haxe.ui.core.Screen.instance.removeComponent(c) catch (e:Dynamic) {}
			try c.destroy() catch (e:Dynamic) {}
		}
		spineImportDialog = [];
		EditorUITheme.sync();
	}

	static function stripExt(p:String):String
	{
		var name:String = p.substring(p.lastIndexOf('/') + 1);
		var dot:Int = name.lastIndexOf('.');
		return dot > 0 ? name.substring(0, dot) : name;
	}

	static function findSpineFiles(dir:String, depth:Int, cb:String->Void):Void
	{
		if (depth > 6 || !sys.FileSystem.exists(dir)) return;
		for (name in sys.FileSystem.readDirectory(dir))
		{
			var full:String = dir + '/' + name;
			try
			{
				if (sys.FileSystem.isDirectory(full))
					findSpineFiles(full, depth + 1, cb);
				else
					cb(full);
			}
			catch (e:Dynamic) {}
		}
	}
	function onPickerComplete():Void
	{
		// The native dialog is closing; block the click that will "pass through"
		// to the game window for a few frames so it doesn't grab a character.
		inputLockFrames = 12;
		if (fileHandler == null || fileHandler.path == null)
		{
			pendingPicker = null;
			return;
		}
		var path:String = fileHandler.path.replace('\\', '/');
		var lower:String = path.toLowerCase();
		switch (pendingPicker)
		{
			case "atlas":
				if (!lower.endsWith(".atlas"))
					showHint(Language.get('spine_err_atlas_ext'));
				else
					atlasInput.text = path;
			case "skeleton":
				if (lower.endsWith(".skel"))
					skeletonInput.text = path;
				else if (lower.endsWith(".json"))
					skeletonInput.text = path;
				else
					showHint(Language.get('spine_err_skel_ext'));
		}
		pendingPicker = null;
	}

	function onPickerError():Void
	{
		// The native dialog is closing (error or cancel): block the pass-through
		// click just like a successful pick.
		inputLockFrames = 12;
		pendingPicker = null;
	}

	// ------------------------------------------------------------------
	// Preset import / export
	//
	// A preset is a JSON snapshot of the whole scene: every character's
	// atlas/skeleton paths, on-screen position, scale, RGB tint, current
	// skin, loop flag and playing animation. "Save" exports it; "Load"
	// clears the current scene and restores exactly what was saved.
	// ------------------------------------------------------------------
	function openPresetPicker():Void
	{
		if (fileHandler == null)
			return;
		if (!fileHandler.completed)
			fileHandler.completed = true;

		#if android
		// Android：SAF 选预设 JSON 并直接读取文本
		AndroidFilePicker.pick('application/json', function(text:String, name:String) {
			inputLockFrames = 12;
			if (text == null) return;
			loadPresetFromJson(text);
		});
		#end

		#if (desktop || (js && html5))
		try
		{
			// Mirror openPicker: pass null title + empty filter (a custom
			// filter was crashing the native dialog), and validate the
			// extension ourselves in onPresetLoaded().
			fileHandler.open(null, null, [], onPresetLoaded, null, onPresetLoadError);
		}
		catch (e:Dynamic)
		{
			fileHandler.completed = true;
			showHint(StringTools.replace(Language.get('spine_err_preset_picker'), '{0}', Std.string(e)));
		}
		#elseif !android
		// On mobile there is no system file dialog; load the fixed preset file
		// from the external storage directory instead.
		#if sys
		var p:String = StorageUtil.getExternalStorageDirectory() + 'saves/spine_preset.json';
		if (!sys.FileSystem.exists(p))
		{
			showHint(StringTools.replace(Language.get('spine_err_mobile_preset_missing'), '{0}', p));
			return;
		}
		loadPresetFromJson(sys.io.File.getContent(p));
		#else
		showHint(Language.get('spine_err_no_preset_platform'));
		#end
		#end
	}

	function onPresetLoaded():Void
	{
		// Block the click that "passes through" when the native dialog closes.
		inputLockFrames = 12;
		if (fileHandler == null || fileHandler.path == null)
			return;
		var path:String = fileHandler.path.replace('\\', '/');
		if (!path.toLowerCase().endsWith(".json"))
		{
			showHint(Language.get('spine_err_preset_json'));
			return;
		}
		var str:String = fileHandler.data;
		#if sys
		if ((str == null || str.length == 0) && sys.FileSystem.exists(path))
			str = sys.io.File.getContent(path);
		#end
		loadPresetFromJson(str);
	}

	function onPresetLoadError():Void
	{
		inputLockFrames = 12;
	}

	function savePreset():Void
	{
		if (activeChar == null)
		{
			showHint(Language.get('spine_err_no_active_char'));
			return;
		}
		var c = activeChar;
		// A preset is a single character (its paths, transform, color, skin and
		// playing animation). The default file name follows the character's
		// resource name so it is easy to tell presets apart.
		// Serialize every active layer (track index + animation name), sorted
		// by track so the order is stable across saves.
		var layerList:Array<SpineLayerPreset> = [];
		for (t in c.trackAnims.keys())
			layerList.push({track: t, anim: c.trackAnims.get(t), loop: trackLooping(c, t)});
		layerList.sort((a, b) -> a.track - b.track);
		var def:SpineCharPreset = {
			version: 1,
			name: c.name,
			atlasPath: c.atlasPath,
			skeletonPath: c.skeletonPath,
			x: c.sprite.x,
			y: c.sprite.y,
			// Store the scale as a magnitude and the flip as a separate flag.
			// In spine-haxe the flip is implemented by negating skeleton.scaleY,
			// so we must NOT save the raw (possibly negative) scaleY AND a flip
			// flag at the same time — that double-applies the flip on import and
			// produces a spurious vertical flip. The flag re-applies the negation
			// on load, so the magnitude is what we persist.
			scaleX: Math.abs(c.sprite.scaleX),
			scaleY: Math.abs(c.sprite.scaleY),
			flipX: c.sprite.flipX,
			flipY: c.sprite.flipY,
			r: c.r, g: c.g, b: c.b,
			curSkin: c.curSkin,
			looping: c.looping,
			currentAnim: c.currentAnim,
			// Persist every active layer (track index + animation name).
			layers: layerList
		};
		var json:String = haxe.Json.stringify(def, '\t');
		var defaultName:String = c.name + '.json';

		#if android
		// Android：SAF ACTION_CREATE_DOCUMENT 另存为 JSON
		AndroidFilePicker.saveFile(defaultName, 'application/json', json, function(ok:Bool, uri:String) {
			inputLockFrames = 12;
			if (ok)
				showHint(StringTools.replace(Language.get('spine_ok_preset_exported'), '{0}', c.name));
			else
				showHint(Language.get('spine_err_save_cancel'));
		});
		#end

		#if (desktop || (js && html5))
		try
		{
			if (fileHandler == null)
				return;
			if (!fileHandler.completed)
				fileHandler.completed = true;
			fileHandler.save(defaultName, json, onPresetSaved, onPresetSaveCancel, onPresetSaveError);
		}
		catch (e:Dynamic)
		{
			fileHandler.completed = true;
			showHint(StringTools.replace(Language.get('spine_err_save_open'), '{0}', Std.string(e)));
		}
		#elseif !android
		// Mobile: write to the external storage directory.
		#if sys
		try
		{
			StorageUtil.saveContent(defaultName, json, false);
			showHint(StringTools.replace(Language.get('spine_err_preset_save_mobile'), '{0}', defaultName));
		}
		catch (e:Dynamic)
		{
			showHint(StringTools.replace(Language.get('spine_err_save_fail'), '{0}', Std.string(e)));
		}
		#else
		showHint(Language.get('spine_err_no_preset_export_platform'));
		#end
		#end
	}

	function onPresetSaved():Void
	{
		inputLockFrames = 12;
		showHint(StringTools.replace(Language.get('spine_ok_preset_exported'), '{0}', (activeChar != null ? activeChar.name : "")));
	}

	function onPresetSaveCancel():Void
	{
		inputLockFrames = 12;
	}

	function onPresetSaveError():Void
	{
		inputLockFrames = 12;
	}

	// Parse a single character definition (a Dynamic from JSON) into a typed
	// SpineCharPreset, filling in defaults for any missing fields.
	function readCharDef(cdef:Dynamic):SpineCharPreset
	{
		return {
			version: Reflect.hasField(cdef, "version") ? Std.int(cdef.version) : 1,
			name: Reflect.hasField(cdef, "name") ? cdef.name : "",
			atlasPath: cdef.atlasPath,
			skeletonPath: cdef.skeletonPath,
			x: Reflect.hasField(cdef, "x") ? cdef.x : FlxG.width / 2,
			y: Reflect.hasField(cdef, "y") ? cdef.y : FlxG.height * 0.55,
			// Use the magnitude of scaleY/scaleX (a buggy older export may have
			// stored a negative scaleY); the flip is re-applied via flipX/flipY.
			scaleX: Reflect.hasField(cdef, "scaleX") ? Math.abs(cdef.scaleX) : 1,
			scaleY: Reflect.hasField(cdef, "scaleY") ? Math.abs(cdef.scaleY) : 1,
			flipX: Reflect.hasField(cdef, "flipX") ? cdef.flipX : false,
			flipY: Reflect.hasField(cdef, "flipY") ? cdef.flipY : false,
			r: Reflect.hasField(cdef, "r") ? cdef.r : 1,
			g: Reflect.hasField(cdef, "g") ? cdef.g : 1,
			b: Reflect.hasField(cdef, "b") ? cdef.b : 1,
			curSkin: Reflect.hasField(cdef, "curSkin") ? Std.int(cdef.curSkin) : 0,
			looping: Reflect.hasField(cdef, "looping") ? cdef.looping : true,
			currentAnim: Reflect.hasField(cdef, "currentAnim") ? cdef.currentAnim : "",
			layers: (Reflect.hasField(cdef, "layers") && cdef.layers != null)
				? [
					for (l in cast(cdef.layers, Array<Dynamic>))
						{
							track: Std.int(l.track),
							anim: Std.string(l.anim),
							loop: Reflect.hasField(l, "loop") ? l.loop : true
						}
				]
				: []
		};
	}

	// Parse a preset JSON string and ADD the character(s) it describes to the
	// current scene (it appends — it never clears existing characters). The
	// modern format is one SpineCharPreset object; the older whole-scene format
	// wrapped them in a `characters` array and is still accepted.
	function loadPresetFromJson(str:String):Void
	{
		if (str == null || str.length == 0)
		{
			showHint(Language.get('spine_err_preset_empty'));
			return;
		}
		var parsed:Dynamic;
		try
		{
			parsed = haxe.Json.parse(str);
		}
		catch (e:Dynamic)
		{
			showHint(StringTools.replace(Language.get('spine_err_preset_parse'), '{0}', Std.string(e)));
			return;
		}
		if (parsed == null)
		{
			showHint(Language.get('spine_err_preset_format'));
			return;
		}

		var defs:Array<SpineCharPreset> = [];
		if (Reflect.hasField(parsed, "characters"))
		{
			// Old whole-scene format: import each character it lists.
			var arr:Array<Dynamic> = parsed.characters;
			if (arr != null)
				for (cdef in arr)
					if (cdef != null)
						defs.push(readCharDef(cdef));
		}
		else if (Reflect.hasField(parsed, "atlasPath") && Reflect.hasField(parsed, "skeletonPath"))
		{
			// Single-character format (current).
			defs.push(readCharDef(parsed));
		}
		else
		{
			showHint(Language.get('spine_err_preset_no_chars'));
			return;
		}

		if (defs.length == 0)
		{
			showHint(Language.get('spine_err_preset_zero'));
			return;
		}

		var loaded:Array<SpineCharacter> = [];
		for (def in defs)
		{
			if (def.atlasPath == null || def.skeletonPath == null)
				continue;
			var ch:SpineCharacter = buildCharacter(def.atlasPath, def.skeletonPath, def);
			if (ch != null)
				loaded.push(ch);
		}

		if (loaded.length == 0)
		{
			showHint(Language.get('spine_err_preset_all_failed'));
			updateInfo();
			return;
		}

		// Select (and play the animation of) the last character we just added,
		// so the user immediately sees what was imported.
		var last:SpineCharacter = loaded[loaded.length - 1];
		selectChar(last);
		if (last.currentAnim.length > 0)
			playAnimation(last.currentAnim);
		updateInfo();
		showHint(StringTools.replace(Language.get('spine_ok_preset_imported'), '{0}', Std.string(loaded.length)));
	}

	// ------------------------------------------------------------------
	// Loading a Spine character (appends to the list)
	// ------------------------------------------------------------------
	function addCharacter():Void
	{
		var atlasPath:String = atlasInput.text.trim();
		var skeletonPath:String = skeletonInput.text.trim();

		if (atlasPath.length == 0 || atlasPath == "path/to/char.atlas")
		{
			showHint(Language.get('spine_err_need_atlas'));
			return;
		}
		if (skeletonPath.length == 0 || skeletonPath == "path/to/char.skel or .json")
		{
			showHint(Language.get('spine_err_need_skel'));
			return;
		}

		// The same atlas+skeleton may be loaded more than once, so several
		// copies of one character can be shown at once. We therefore no longer
		// de-duplicate here: every "Add" appends a fresh, independent instance
		// (offset on screen so the copies don't fully overlap).

		var ch:SpineCharacter = buildCharacter(atlasPath, skeletonPath, null);
		if (ch == null)
			return;
		// 不重置 hintActive：buildCharacter 成功时可能给出兼容骨架版本提示，
		// 立即归零会让它在添加角色时瞬间淡出、用户根本看不到。
		selectChar(ch);
		if (ch.animList.length > 0)
			playAnimation(ch.animList[0]);
		rebuildCharList();
		lastAnimKey = '';
		buildAnimList();
		updateInfo();
		hintAddedChar(ch); // 覆盖为「已添加角色：xxx（兼容骨架版本）」的合并提示
		EditorUITheme.sync();
	}

	/** 添加角色后的统一灰色提示：角色名 + 实时转换报告或源文件版本 */
	function hintAddedChar(c:SpineCharacter):Void
	{
		var msg:String = StringTools.replace(Language.get('spine_added_char'), '{0}', c.name);
		if (c.convertedFromVersion != null)
		{
			var key:String = c.convertLossCount > 0 ? 'spine_rt_convert_lossy' : 'spine_rt_convert';
			msg += ' ' + StringTools.replace(
				StringTools.replace(Language.get(key), '{0}', c.convertedFromVersion),
				'{1}', Std.string(c.convertLossCount));
		}
		else if (c.skeletonVersion != null && c.skeletonVersion != SPINE_RUNTIME_VERSION)
			msg += ' ' + StringTools.replace(Language.get('spine_compat_suffix'), '{0}', c.skeletonVersion);
		showHint(msg);
	}

	// Returns true if a character with the given display name already exists in
	// the list. Used to disambiguate duplicate loads of the same resource so
	// each copy reads uniquely in the title / preset list.
	function nameTaken(nm:String):Bool
	{
		for (c in characters)
			if (c.name == nm)
				return true;
		return false;
	}

	function canvasBounds():{x:Float, y:Float, w:Float, h:Float}
	{
		var lw:Int = leftPanelVisible ? LEFT_W : 0;
		var rw:Int = rightPanelVisible ? RIGHT_W : 0;
		return {
			x: lw,
			y: TOP_BAR_H,
			w: FlxG.width - lw - rw,
			h: FlxG.height - TOP_BAR_H - STATUS_H
		};
	}

	/** 按实际渲染包围盒自动缩放并居中角色，避免不同骨架原点导致跑到右下角或几乎看不见 */
	function fitCharacterToCanvas(c:SpineCharacter, staggerIndex:Int = 0):Void
	{
		if (c == null) return;
		var s = c.sprite;
		var cb = canvasBounds();
		var b = s.skeleton.getBounds();

		var slot:Int = staggerIndex % 9;
		var staggerX:Float = ((slot % 3) - 1) * 70;
		var staggerY:Float = (Std.int(slot / 3) - 1) * 45;
		var targetX:Float = cb.x + cb.w / 2 + staggerX;
		var targetY:Float = cb.y + cb.h / 2 + staggerY;

		if (b == null || !Math.isFinite(b.width) || !Math.isFinite(b.height) || b.width <= 0 || b.height <= 0)
		{
			s.x = targetX; s.y = targetY;
			c.vX = s.x; c.vY = s.y;
			return;
		}

		var fit:Float = Math.min((cb.w * 0.72) / b.width, (cb.h * 0.76) / b.height);
		fit = FlxMath.bound(fit, 0.05, 3.0);
		s.scaleX = fit;
		s.scaleY = fit;
		s.skeleton.updateWorldTransform(Physics.update);

		// 实际渲染顺序：顶点先按 skeleton.scale 缩放，再平移 (x + offsetX, y + offsetY)
		var corners:Array<Array<Float>> = [
			[b.x, b.y], [b.x + b.width, b.y],
			[b.x + b.width, b.y + b.height], [b.x, b.y + b.height]
		];
		var minX:Float = Math.POSITIVE_INFINITY, maxX:Float = Math.NEGATIVE_INFINITY;
		var minY:Float = Math.POSITIVE_INFINITY, maxY:Float = Math.NEGATIVE_INFINITY;
		for (p in corners)
		{
			var tmp:Array<Float> = [p[0] * fit, p[1] * fit];
			s.skeletonToHaxeWorldCoordinates(tmp);
			if (tmp[0] < minX) minX = tmp[0];
			if (tmp[0] > maxX) maxX = tmp[0];
			if (tmp[1] < minY) minY = tmp[1];
			if (tmp[1] > maxY) maxY = tmp[1];
		}
		s.x += targetX - (minX + maxX) / 2;
		s.y += targetY - (minY + maxY) / 2;
		c.vMagX = fit; c.vMagY = fit;
		c.vX = s.x; c.vY = s.y;
	}

	/**
	 * Loads a Spine character from disk and adds it to the scene. When `def` is
	 * provided (preset import) it also restores the saved transform, color, skin
	 * and animation. Returns the created SpineCharacter, or null on failure.
	 */
	function buildCharacter(atlasPath:String, skeletonPath:String, def:SpineCharPreset):SpineCharacter
	{
		var lower:String = skeletonPath.toLowerCase();
		var isBinary:Bool = lower.endsWith(".skel");

		try
		{
			#if sys
			if (!sys.FileSystem.exists(atlasPath))
			{
				showHint(StringTools.replace(Language.get('spine_err_atlas_missing'), '{0}', atlasPath));
				return null;
			}
			if (!sys.FileSystem.exists(skeletonPath))
			{
				showHint(StringTools.replace(Language.get('spine_err_skel_missing'), '{0}', skeletonPath));
				return null;
			}
			#end

			var baseDir:String = dirname(atlasPath);
			var atlasContent:String = readText(atlasPath);
			var convFrom:String = null;
			var convLoss:Int = 0;
			var isLegacyMajor:Bool = false;

			// 实时内存转换：非 4.2.x 的骨架（3.8 / 4.1 / 4.3）先转成 4.2.9 再解析。
			// 默认不保存任何文件；4.2.x（含 4.2.33）直接由内置 break-fix 解析器读取。
			var skeletonBytes:haxe.io.Bytes = isBinary ? readBytes(skeletonPath) : null;
			var skeletonJsonText:String = isBinary ? null : readText(skeletonPath);
			var detectBytes:haxe.io.Bytes = isBinary ? skeletonBytes : haxe.io.Bytes.ofString(skeletonJsonText);
			var det = backend.spine.SpineConverter.detect(detectBytes);
			if (det != null && (det.major != 4 || det.minor != 2))
			{
				var conv = backend.spine.SpineConverter.convert(detectBytes, "4.2.9",
					det.major <= 3 ? haxe.io.Bytes.ofString(atlasContent) : null);
				if (conv != null)
				{
					if (isBinary) skeletonBytes = conv.bytes;
					else skeletonJsonText = conv.bytes.toString();
					convFrom = conv.fromVersion;
					convLoss = conv.lossCount;
					isLegacyMajor = det.major <= 3;
				}
			}
			if (isLegacyMajor)
			{
				var convertedAtlas:String = backend.spine.SpineConverter.convertAtlas(atlasContent, "4.2.9");
				if (convertedAtlas != null) atlasContent = convertedAtlas;
			}

			var loader = new spineflixel.SpineViewerTextureLoader(baseDir);
			var atlas:TextureAtlas = new TextureAtlas(atlasContent, loader);
			var attachmentLoader:AtlasAttachmentLoader = new AtlasAttachmentLoader(atlas);

			var skeletonData:SkeletonData;
			if (isBinary)
			{
				try
				{
					var bin:SkeletonBinary = new SkeletonBinary(attachmentLoader);
					bin.scale = 1;
					skeletonData = bin.readSkeletonData(skeletonBytes);
				}
				catch (e:Dynamic)
				{
					// 4.2.x 若仍解析失败，再用转换器兜底一次
					if (convFrom == null)
					{
						var fallback = backend.spine.SpineConverter.convert(skeletonBytes, "4.2.9");
						if (fallback != null)
						{
							var bin2:SkeletonBinary = new SkeletonBinary(attachmentLoader);
							bin2.scale = 1;
							skeletonData = bin2.readSkeletonData(fallback.bytes);
							convFrom = fallback.fromVersion;
							convLoss = fallback.lossCount;
						}
						else throw e;
					}
					else throw e;
				}
			}
			else
			{
				var sj:SkeletonJson = new SkeletonJson(attachmentLoader);
				sj.scale = 1;
				skeletonData = sj.readSkeletonData(skeletonJsonText);
			}

			var stateData:AnimationStateData = new AnimationStateData(skeletonData);
			var sprite:NoCullSkeletonSprite = new NoCullSkeletonSprite(skeletonData, stateData);
			sprite.updateRate = charFps;
			if (def != null)
			{
				sprite.x = def.x;
				sprite.y = def.y;
				sprite.scaleX = def.scaleX;
				sprite.scaleY = def.scaleY;
				// Restore the flip AFTER the scale, so its negation stays
				// consistent with what was on screen when the preset was saved.
				sprite.flipX = def.flipX;
				sprite.flipY = def.flipY;
			}
			else
			{
				// 先归零，稍后按实际渲染包围盒自动缩放并居中到画布
				sprite.x = 0;
				sprite.y = 0;
				sprite.scaleX = 1;
				sprite.scaleY = 1;
			}
			sprite.antialiasing = ClientPrefs.data.antialiasing;
			sprite.active = true;
			sprite.cameras = [FlxG.camera];
			charGroup.add(sprite);

			// Derive a display name from the skeleton file name (unless the
			// preset supplied one).
			var nm:String = skeletonPath;
			var slash:Int = nm.lastIndexOf("/");
			var back:Int = nm.lastIndexOf("\\");
			var d:Int = slash > back ? slash : back;
			if (d >= 0)
				nm = nm.substring(d + 1);
			var dot:Int = nm.lastIndexOf(".");
			if (dot > 0)
				nm = nm.substring(0, dot);
			if (def != null && def.name != null && def.name.length > 0)
				nm = def.name;
			// Disambiguate duplicate display names (e.g. loading the same
			// resource again) by appending " (2)", " (3)", ... so each copy
			// reads uniquely in the title / preset list. IMPORTANT: test the
			// *candidate* name `nm`, not the original `base` — `base` stays in
			// the list forever, so checking it would loop infinitely and freeze
			// the game on any name collision.
			var base:String = nm;
			var copyN:Int = 2;
			while (nameTaken(nm))
			{
				nm = base + " (" + copyN + ")";
				copyN++;
			}

			var ch:SpineCharacter = new SpineCharacter(sprite, nm, atlasPath, skeletonPath);
			ch.convertedFromVersion = convFrom;
			ch.convertLossCount = convLoss;
			for (anim in skeletonData.animations)
				ch.animList.push(anim.name);
			for (skin in skeletonData.skins)
				ch.skinNames.push(skin.name);
			ch.curSkin = 0;
			ch.looping = true;
			ch.currentAnim = '';

			// Restore the saved state from a preset, if any.
			if (def != null)
			{
				ch.r = def.r;
				ch.g = def.g;
				ch.b = def.b;
				var col = sprite.skeleton.color;
				col.r = def.r;
				col.g = def.g;
				col.b = def.b;
				if (def.curSkin >= 0 && def.curSkin < ch.skinNames.length)
				{
					ch.curSkin = def.curSkin;
					sprite.skeleton.skinName = ch.skinNames[ch.curSkin];
					sprite.skeleton.setSlotsToSetupPose();
				}
				ch.looping = def.looping;
				// Restore layered animations. Prefer the explicit layers array
				// (newer presets); fall back to the legacy single currentAnim.
				var restored:Bool = false;
				if (def.layers != null && def.layers.length > 0)
				{
					for (layer in def.layers)
					{
						var anim = sprite.skeleton.data.findAnimation(layer.anim);
						if (anim != null)
						{
							// Per-layer loop: use the saved value, defaulting to
							// the character's base flag for older presets.
							var lp:Bool = layer.loop != null ? layer.loop : ch.looping;
							ch.trackAnims.set(layer.track, layer.anim);
							ch.trackLoops.set(layer.track, lp);
							sprite.state.setAnimation(layer.track, anim, lp);
							if (layer.track == 0)
								ch.currentAnim = layer.anim;
							restored = true;
						}
					}
				}
				if (!restored && def.currentAnim != null && def.currentAnim.length > 0)
				{
					var anim = sprite.skeleton.data.findAnimation(def.currentAnim);
					if (anim != null)
					{
						ch.currentAnim = def.currentAnim;
						ch.trackAnims.set(0, def.currentAnim);
						ch.trackLoops.set(0, ch.looping);
						sprite.state.setAnimation(0, anim, ch.looping);
					}
				}
			}

		// Recompute the world transform once so the very first rendered
		// frame already matches the saved pose (avoids a one-frame vertical
		// flip that would otherwise only correct itself on the next zoom).
		sprite.skeleton.updateWorldTransform(Physics.update);

		// Seed the smooth-zoom targets with the actual transform so the first
		// update() lerp has nothing to animate (no surprise snap on load).
		ch.vMagX = Math.abs(sprite.scaleX);
		ch.vMagY = Math.abs(sprite.scaleY);
		ch.vX = sprite.x;
		ch.vY = sprite.y;

		// 新 Add 的角色按实际骨架包围盒自动适配并居中，不受骨架原点偏移影响
		if (def == null)
			fitCharacterToCanvas(ch, characters.length);

		characters.push(ch);
		#if sys
		// 记录骨架版本：只要源文件版本不是 4.2.9 就给出中性版本提示；
		// 预设批量导入时仍用下方提示，避免覆盖「已导入 N 个角色」。
		ch.skeletonVersion = detectSkeletonVersion(skeletonPath);
		if (ch.skeletonVersion != null && ch.skeletonVersion != SPINE_RUNTIME_VERSION)
			showHint(StringTools.replace(Language.get('spine_compat_loaded'), '{0}', 'Spine ' + ch.skeletonVersion));
		#end
			return ch;
		}
		catch (e:Dynamic)
		{
			var detail:String = Std.string(e);
			#if sys
			var skelVer:String = detectSkeletonVersion(skeletonPath);
			var parts:Array<String> = skelVer != null ? skelVer.split('.') : [];
			var non42:Bool = parts.length >= 2 && (parts[0] != '4' || parts[1] != '2');
			if (non42 && !backend.spine.SpineConverter.isAvailable())
			{
				showHint(StringTools.replace(Language.get('spine_err_converter_missing'), '{0}', skelVer));
			}
			else if (skelVer != null && skeletonVersionNewerThanRuntime(skelVer))
			{
				showHint(StringTools.replace(
					StringTools.replace(Language.get('spine_err_version_mismatch'), '{0}', skelVer),
					'{1}', detail));
			}
			else
			{
				showHint(StringTools.replace(Language.get('spine_err_load_failed'), '{0}', detail));
			}
			#else
			showHint(StringTools.replace(Language.get('spine_err_load_failed'), '{0}', detail));
			#end
			trace("SpineViewerState.buildCharacter error: " + detail);
			return null;
		}
	}

	/** 与 Project.xml 使用的 spine-haxe 版本保持一致；升级依赖时同步修改 */
	static final SPINE_RUNTIME_VERSION:String = '4.2.9';

	/** 读取 .skel 头部或 .json 开头的 Spine 导出版本号（如 "4.2.33" / "3.8.96"）；读取失败返回 null */
	function detectSkeletonVersion(path:String):String
	{
		#if sys
		try
		{
			if (!sys.FileSystem.exists(path)) return null;
			// 版本字段总在文件头部；只读前 4KB，避免批量导入时整份大骨架读入内存
			var maxRead:Int = 4096;
			var total:Int = Std.int(sys.FileSystem.stat(path).size);
			if (total <= 0) return null;
			var head:haxe.io.Bytes = haxe.io.Bytes.alloc(total < maxRead ? total : maxRead);
			var fin:sys.io.FileInput = sys.io.File.read(path, true);
			try
			{
				fin.readBytes(head, 0, head.length);
			}
			catch (e:Dynamic) {}
			fin.close();
			var verEReg:EReg = ~/^\d+\.\d+(?:\.\d+)?[a-z0-9]*$/i;
			if (path.toLowerCase().endsWith('.skel'))
			{
				// Spine 4.x: 8 字节 hash + readString(varint) 版本
				var v4:String = readSkelStringAt(head, 8, 32);
				if (v4 != null && verEReg.match(v4)) return v4;
				// Spine 3.8.x: readString(varint) hash + readString(varint) 版本
				var hashLen:Null<Int> = readSkelVarint(head, 0);
				if (hashLen != null && hashLen > 1 && hashLen <= 128)
				{
					var verPos:Int = hashLen; // 1 字节长度前缀 + (hashLen - 1) 字节 hash
					var v3:String = readSkelStringAt(head, verPos, 32);
					if (v3 != null && verEReg.match(v3)) return v3;
				}
				return null;
			}
			else
			{
				var txt:String = head.getString(0, head.length);
				var m:EReg = ~/"spine"\s*:\s*"([^"]+)"/;
				return m.match(txt) ? m.matched(1) : null;
			}
		}
		catch (e:Dynamic) return null;
		#else
		return null;
		#end
	}

	#if sys
	/** 从 bytes 的 pos 处读 Spine BinaryInput.readString：varint 长度（含计数前缀 1） */
	static function readSkelVarint(bytes:haxe.io.Bytes, pos:Int):Null<Int>
	{
		if (pos < 0 || pos >= bytes.length) return null;
		var len:Int = 0, shift:Int = 0, b:Int;
		while (true)
		{
			if (pos >= bytes.length || shift > 28) return null;
			b = bytes.get(pos++);
			len |= (b & 0x7f) << shift;
			shift += 7;
			if ((b & 0x80) == 0) break;
		}
		return len;
	}

	static function readSkelStringAt(bytes:haxe.io.Bytes, pos:Int, maxLen:Int):Null<String>
	{
		var len:Null<Int> = readSkelVarint(bytes, pos);
		if (len == null) return null;
		var n:Int = len - 1;
		var start:Int = pos + 1;
		if (n <= 0 || n > maxLen || start + n > bytes.length) return null;
		var sb:StringBuf = new StringBuf();
		for (i in 0...n) sb.addChar(bytes.get(start + i));
		return sb.toString();
	}
	#end

	static function skeletonVersionNewerThanRuntime(ver:String):Bool
	{
		var a:Array<String> = ver.split('.');
		var b:Array<String> = SPINE_RUNTIME_VERSION.split('.');
		if (a.length < 3 || b.length < 3) return false;
		var av:Array<Null<Int>> = [Std.parseInt(a[0]), Std.parseInt(a[1]), Std.parseInt(a[2])];
		var bv:Array<Null<Int>> = [Std.parseInt(b[0]), Std.parseInt(b[1]), Std.parseInt(b[2])];
		if (av[0] == null || av[1] == null || av[2] == null) return false;
		for (i in 0...3)
		{
			if (av[i] > bv[i]) return true;
			if (av[i] < bv[i]) return false;
		}
		return false;
	}

	function applyActiveRGB():Void
	{
		if (activeChar == null)
			return;
		var r:Float = (rSlider.value : Float);
		var g:Float = (gSlider.value : Float);
		var b:Float = (bSlider.value : Float);
		activeChar.r = r;
		activeChar.g = g;
		activeChar.b = b;
		var col = activeChar.sprite.skeleton.color;
		col.r = r;
		col.g = g;
		col.b = b;
	}

	function selectChar(c:SpineCharacter):Void
	{
		activeChar = c;
		atlasInput.text = c.atlasPath;
		skeletonInput.text = c.skeletonPath;
		// Reflect this character's stored RGB on the sliders, then apply it.
		if (rSlider != null) rSlider.value = c.r;
		if (gSlider != null) gSlider.value = c.g;
		if (bSlider != null) bSlider.value = c.b;
		applyActiveRGB();
		if (skinBtn != null)
			skinBtn.text = c.skinNames.length > 0 ? Language.get('spine_skin') + ": " + c.skinNames[c.curSkin] : Language.get('spine_skin') + ": —";
		updatingTransformInputs = true;
		if (xNumInput != null) xNumInput.text = Std.string(Math.round(c.sprite.x));
		if (yNumInput != null) yNumInput.text = Std.string(Math.round(c.sprite.y));
		if (scaleNumInput != null) scaleNumInput.text = Std.string(Math.round(Math.abs(c.sprite.scaleX) * 100) / 100);
		updatingTransformInputs = false;
		refreshAnimHighlights();
		updateTrackLabel();
		updateLoopCheckbox();
		updateCharSelectionHighlight();
		buildAnimList();
		updateInfo();
		EditorUITheme.sync();
	}

	function cycleActiveChar(dir:Int):Void
	{
		if (characters.length == 0)
			return;
		var idx:Int = characters.indexOf(activeChar);
		if (idx < 0)
			idx = 0;
		idx = (idx + dir + characters.length) % characters.length;
		selectChar(characters[idx]);
	}

	function deleteActiveChar():Void
	{
		if (activeChar == null)
			return;
		var idx:Int = characters.indexOf(activeChar);
		charGroup.remove(activeChar.sprite);
		activeChar.sprite.destroy();
		characters.remove(activeChar);
		if (characters.length > 0)
			selectChar(characters[Std.int(Math.max(0, idx - 1))]);
		else
		{
			activeChar = null;
			buildAnimList();
			updateInfo();
		}
		rebuildCharList();
		lastAnimKey = '';
		buildAnimList();
		updateInfo();
		EditorUITheme.sync();
	}

	function buildAnimList():Void
	{
		var filter:String = (animFilterInput != null) ? animFilterInput.text.trim().toLowerCase() : '';
		var anims:Array<String> = (activeChar != null) ? activeChar.animList : [];
		var key:String = (activeChar != null ? activeChar.name : '') + '|' + anims.join('|') + '|' + filter;
		if (key == lastAnimKey && animListBox != null && animListBox.childComponents.length == animButtons.length)
			return; // 选中同一角色且动画集合/筛选未变：不重建，避免闪烁与卡顿
		lastAnimKey = key;

		if (activeTitleLabel != null)
		{
			if (activeChar != null)
			{
				var idx:Int = characters.indexOf(activeChar);
				activeTitleLabel.text = '${activeChar.name}  (${idx + 1}/${characters.length})';
			}
			else
				activeTitleLabel.text = Language.get('spine_no_character');
		}
		animListBox.removeAllComponents();
		animButtons = [];
		var maxChars:Int = Std.int((RIGHT_W - 52) / 10); // 20px Fusion Pixel 约 10px/字符
		for (name in anims)
		{
			if (filter.length > 0 && name.toLowerCase().indexOf(filter) < 0) continue;
			var wrapped = wrapAnimName(name, maxChars);
			var btn:Button = EditorUITheme.button(wrapped.text, function() playAnimation(name));
			btn.addClass('ed-glass-item');
			btn.id = name; // 保留完整动画名供高亮匹配，显示文本可为多行
			btn.width = RIGHT_W - 36;
			btn.height = 32 + (wrapped.lines - 1) * 20;
			animListBox.addComponent(btn);
			animButtons.push(btn);
		}
		refreshAnimHighlights();
		EditorUITheme.crisp(animListBox);
	}

	/** 长动画名按宽度自动折行（优先在 '_' 处断开，最多 3 行），避免溢出右栏 */
	function wrapAnimName(name:String, maxChars:Int):{text:String, lines:Int}
	{
		if (name.length <= maxChars || maxChars < 8)
			return {text: name, lines: 1};
		var out:Array<String> = [];
		var rest:String = name;
		while (rest.length > maxChars && out.length < 2)
		{
			var take:Int = maxChars;
			var us:Int = rest.lastIndexOf('_', maxChars);
			if (us >= Std.int(maxChars * 0.55)) take = us + 1;
			out.push(rest.substr(0, take));
			rest = rest.substr(take);
		}
		if (out.length < 3)
			out.push(rest);
		else
			out[2] = out[2].substr(0, maxChars - 1) + '…';
		return {text: out.join('\n'), lines: out.length};
	}

	/** 多层叠加时按轨道索引给动画按钮上不同颜色（同一动画出现在多层时取最低层颜色） */
	function refreshAnimHighlights():Void
	{
		var active:Map<String, Int> = new Map();
		if (activeChar != null)
			for (track in activeChar.trackAnims.keys())
			{
				var anim:String = activeChar.trackAnims.get(track);
				if (anim == null) continue;
				var prev:Null<Int> = active.get(anim);
				if (prev == null || track < prev) active.set(anim, track);
			}
		for (btn in animButtons)
		{
			btn.removeClass('accent');
			for (t in 0...6) btn.removeClass('track-' + t);
			var track:Null<Int> = active.get(btn.id);
			if (track != null)
			{
				if (track == 0) btn.addClass('accent');
				btn.addClass('track-' + (track >= 5 ? 5 : track));
			}
		}
	}

	/** 重建左侧角色列表：与右侧动画列表一样支持多行折行，保持 20px 点阵字号不缩小 */
	function rebuildCharList():Void
	{
		var filter:String = (charFilterInput != null) ? charFilterInput.text.trim().toLowerCase() : '';
		charListBox.removeAllComponents();
		charButtons = [];
		var btnW:Float = LEFT_W - 34;
		var maxChars:Int = Std.int((btnW - 12) / 11); // 20px Fusion Pixel 约 11px/ASCII 字符
		for (c in characters)
		{
			if (filter.length > 0 && c.name.toLowerCase().indexOf(filter) < 0) continue;
			var isActive:Bool = (c == activeChar);
			var wrapped = wrapAnimName(c.name, maxChars);
			var btn:Button = EditorUITheme.button(wrapped.text, function() selectChar(c), isActive ? 'accent' : '');
			btn.addClass('ed-glass-item');
			btn.width = btnW;
			btn.height = 32 + (wrapped.lines - 1) * 20;
			charListBox.addComponent(btn);
			charButtons.push(btn);
		}
		EditorUITheme.crisp(charListBox);
	}

	/** 增量更新选中态，不销毁/重建任何列表按钮 */
	function updateCharSelectionHighlight():Void
	{
		var filter:String = (charFilterInput != null) ? charFilterInput.text.trim().toLowerCase() : '';
		var visible:Int = 0;
		for (c in characters)
			if (filter.length == 0 || c.name.toLowerCase().indexOf(filter) >= 0)
				visible++;
		// 数量不一致说明有角色被新增（如「加载预设」）/删除但列表未重建，必须补一次全量重建
		if (visible != charButtons.length)
		{
			rebuildCharList();
			return;
		}
		var idx:Int = 0;
		for (c in characters)
		{
			if (filter.length > 0 && c.name.toLowerCase().indexOf(filter) < 0) continue;
			if (idx < charButtons.length)
			{
				if (c == activeChar) charButtons[idx].addClass('accent');
				else charButtons[idx].removeClass('accent');
			}
			idx++;
		}
	}

	function playAnimation(name:String):Void
	{
		if (activeChar == null)
			return;
		var anim = activeChar.sprite.skeleton.data.findAnimation(name);
		if (anim == null)
			return;
		// Assign the animation to the currently selected layer (Spine track).
		// Higher tracks blend on top of lower ones, so a character can play
		// e.g. a walk cycle on layer 0 and a wave on layer 1 at the same time.
		var track:Int = activeChar.currentTrack;
		activeChar.trackAnims.set(track, name);
		if (track == 0)
			activeChar.currentAnim = name;
		// Loop is per-layer: use whatever the Loop checkbox shows for the
		// current layer (it mirrors this layer's stored flag), and remember it.
		var loop:Bool = loopBtn != null ? loopBtn.selected : trackLooping(activeChar, track);
		activeChar.trackLoops.set(track, loop);
		activeChar.sprite.state.setAnimation(track, anim, loop);
		refreshAnimHighlights();
		updateTrackLabel();
		updateInfo();
	}

	// The loop flag for a given layer, defaulting to the character's base
	// `looping` value when that layer has no explicit setting yet.
	function trackLooping(c:SpineCharacter, track:Int):Bool
	{
		if (c.trackLoops.exists(track))
			return c.trackLoops.get(track);
		return c.looping;
	}

	// Sync the Loop checkbox with the currently selected layer's loop flag.
	function updateLoopCheckbox():Void
	{
		if (loopBtn == null || activeChar == null)
			return;
		loopBtn.selected = trackLooping(activeChar, activeChar.currentTrack);
	}

	function cycleSkin():Void
	{
		if (activeChar == null || activeChar.skinNames.length == 0)
			return;
		activeChar.curSkin = (activeChar.curSkin + 1) % activeChar.skinNames.length;
		var name:String = activeChar.skinNames[activeChar.curSkin];
		activeChar.sprite.skeleton.skinName = name;
		activeChar.sprite.skeleton.setSlotsToSetupPose();
		skinBtn.text = Language.get('spine_skin') + ": " + name;
	}

	function toggleLoop():Void
	{
		if (activeChar == null)
			return;
		// PsychUICheckBox already toggled `checked` before invoking onClick, so
		// just read back the new state instead of flipping it ourselves.
		// Loop is per-layer: only affect the currently selected layer.
		var track:Int = activeChar.currentTrack;
		activeChar.trackLoops.set(track, loopBtn.selected);
		// Keep the base value in sync with layer 0 so it acts as the default
		// for any layer that hasn't been touched yet.
		if (track == 0)
			activeChar.looping = loopBtn.selected;
		// Apply live to the animation currently on that layer, if any, without
		// restarting it.
		var entry = activeChar.sprite.state.getCurrent(track);
		if (entry != null)
			entry.loop = loopBtn.selected;
	}

	// --- Background music ------------------------------------------------

	// Start (or restart) the looping background track in streaming mode at 10% of
	// the in-game master volume. update() tracks FlxG.sound.volume / muted every
	// frame so the ratio stays exact even if the player changes volume in-game.
	// FlxG.sound.load(url=...) uses FlxSound.loadStream and loadHelper, and
	// persist=false ensures the sound never leaks into other states.
	static inline var BGM_VOLUME_RATIO:Float = 0.1;

	function startMusic():Void
	{
		if (musicBtn == null || !musicBtn.selected)
			return;
		stopMusic(true, false);

		var path:String = Paths.getPath('music/romantic-smile.${Paths.SOUND_EXT}', openfl.utils.AssetType.SOUND, null, true);
		if (path == null || path.length == 0)
			return;

		bgm = FlxG.sound.load(null, 0, true, FlxG.sound.defaultMusicGroup, false, false, path, null, function() {
			if (bgm != null)
			{
				bgm.volume = 0; // 由 update() 平滑逼近 主音量 × 10%
				bgm.play();
			}
		});
		if (bgm != null)
		{
			bgm.persist = false;
			FlxG.sound.music = bgm;
		}
	}

	// Fade the music out and stop it (Music checkbox unchecked / state exit).
	// 退出时必须恢复一个有效的 FlxG.sound.music：MasterEditorMenu.update() 和
	// MainMenuState.update() 都会直接访问 FlxG.sound.music.volume，为 null 会崩溃。
	function stopMusic(immediate:Bool = false, restoreMenu:Bool = true):Void
	{
		var m:flixel.sound.FlxSound = bgm;
		bgm = null;
		if (m != null)
		{
			if (immediate) m.stop();
			else m.fadeOut(0.4, 0, (_) -> m.stop());
		}
		else if (FlxG.sound.music != null)
		{
			var prev:flixel.sound.FlxSound = FlxG.sound.music;
			if (immediate) prev.stop();
			else prev.fadeOut(0.4, 0, (_) -> prev.stop());
		}
		if (immediate && restoreMenu)
			FlxG.sound.playMusic(Paths.menuMusicAudio(), 0, true);
	}

	// Music checkbox toggle: play (with fade-in) or stop (with fade-out).
	function toggleMusic():Void
	{
		if (musicBtn == null)
			return;
		if (musicBtn.selected)
			startMusic();
		else
			stopMusic();
	}

	// --- Layered animation (Spine tracks) ---------------------------------

	// Pick a lower layer (track index). Layer 0 is the base pose; higher
	// layers overlay it. Never goes negative.
	function decTrack():Void
	{
		if (activeChar == null)
			return;
		if (activeChar.currentTrack > 0)
			activeChar.currentTrack--;
		updateTrackLabel();
		updateLoopCheckbox();
	}

	function incTrack():Void
	{
		if (activeChar == null)
			return;
		if (activeChar.currentTrack < 15)
			activeChar.currentTrack++;
		updateTrackLabel();
		updateLoopCheckbox();
	}

	// Stop and remove the currently selected layer.
	function clearTrack():Void
	{
		if (activeChar == null)
			return;
		activeChar.sprite.state.clearTrack(activeChar.currentTrack);
		activeChar.trackAnims.remove(activeChar.currentTrack);
		activeChar.trackLoops.remove(activeChar.currentTrack);
		if (activeChar.currentTrack == 0)
			activeChar.currentAnim = "";
		refreshAnimHighlights();
		updateTrackLabel();
		updateLoopCheckbox();
		updateInfo();
	}

	// Stop every layer on the active character.
	function clearAllTracks():Void
	{
		if (activeChar == null)
			return;
		activeChar.sprite.state.clearTracks();
		activeChar.trackAnims.clear();
		activeChar.trackLoops.clear();
		activeChar.currentAnim = "";
		refreshAnimHighlights();
		updateTrackLabel();
		updateLoopCheckbox();
		updateInfo();
	}

	// Reflect the active character's selected layer in the right-panel label.
	function updateTrackLabel():Void
	{
		if (trackLabel == null || activeChar == null)
			return;
		var t:Int = activeChar.currentTrack;
		trackLabel.text = StringTools.replace(Language.get('spine_layer_label'), '{0}', Std.string(t));
		trackLabel.color = TRACK_COLORS[Std.int(Math.min(Math.max(t, 0), TRACK_COLORS.length - 1))];
	}

	// ------------------------------------------------------------------
	// Camera / transform controls (per character)
	// ------------------------------------------------------------------
	function resetCamera():Void
	{
		// The Spine character is panned/zoomed via its OWN transform (not the
		// camera), because spine-haxe does not apply camera zoom to the mesh
		// vertices. Keep the camera at identity and reset the active skeleton.
		FlxG.camera.zoom = 1;
		FlxG.camera.scroll.set(0, 0);
		if (activeChar != null)
		{
			// 按实际包围盒自动适配并居中到画布（保留 flip 标志，update() 会重新应用符号）
			fitCharacterToCanvas(activeChar, 0);
			// Reset per-character RGB tint to white, and sync the sliders.
			activeChar.r = activeChar.g = activeChar.b = 1;
			var col = activeChar.sprite.skeleton.color;
			col.r = col.g = col.b = 1;
			if (rSlider != null) rSlider.value = 1;
			if (gSlider != null) gSlider.value = 1;
			if (bSlider != null) bSlider.value = 1;
		}
		updateInfo();
	}

	// Zoom a specific skeleton around the screen point (sx, sy) so the world
	// point under the cursor stays under the cursor after zooming. (Camera
	// stays at zoom = 1; scaling is done on the skeleton.)
	function zoomChar(c:SpineCharacter, factor:Float, sx:Float, sy:Float):Void
	{
		if (c == null)
			return;
		var s = c.sprite;
		// Work in magnitudes only. The flip is kept as the SIGN of the
		// flipX/flipY booleans and applied separately in update() (see the
		// smooth-zoom loop), so the lerp never passes through scale = 0
		// (which would squash the character to a line / make it glitch).
		var magX0:Float = c.vMagX;
		var magY0:Float = c.vMagY;
		var magX1:Float = FlxMath.bound(magX0 * factor, 0.05, 20);
		var magY1:Float = FlxMath.bound(magY0 * factor, 0.05, 20);
		var f:Float = magY1 / magY0;

		// Anchor the zoom on the screen point (sx, sy) using the *target*
		// position, so successive wheel ticks / button clicks accumulate
		// correctly while the sprite glides toward the target instead of
		// snapping. update() lerps the sprite to (vX, vY, vMagX, vMagY).
		var ox:Float = s.offsetX;
		var oy:Float = s.offsetY;
		c.vX = sx - ox - f * (sx - c.vX - ox);
		c.vY = sy - oy - f * (sy - c.vY - oy);

		// Store the (positive) target magnitudes; the flip sign is supplied by
		// the flipX/flipY booleans when the sprite is actually scaled.
		c.vMagX = magX1;
		c.vMagY = magY1;
	}

	// Zoom the active character IN PLACE: anchor the zoom on the character's
	// own position instead of the screen center, so it scales around itself
	// rather than jumping to keep the screen center fixed. (The mouse wheel
	// zooms around the cursor — which feels stable because the point under the
	// cursor stays put — whereas anchoring at the screen center drags any
	// off-center character toward the middle on every click, looking like a
	// teleport.)
	function zoomActive(factor:Float):Void
	{
		if (activeChar == null)
			return;
		var s = activeChar.sprite;
		zoomChar(activeChar, factor, s.x + s.offsetX, s.y + s.offsetY);
	}

	// Topmost character whose *opaque* (alpha != 0) pixel is under the mouse.
	// The bounding box (FlxG.mouse.overlaps) includes transparent margins, so we
	// test the actual drawn triangles and sample the atlas alpha — clicking the
	// transparent edge no longer selects/drags the character.
	function charUnderMouse():SpineCharacter
	{
		var mx:Float = FlxG.mouse.x;
		var my:Float = FlxG.mouse.y;
		var i:Int = characters.length - 1;
		while (i >= 0)
		{
			if (pixelHitTest(characters[i], mx, my))
				return characters[i];
			i--;
		}
		return null;
	}

	// Pixel-perfect hit test for one character. Returns true only if (mx,my)
	// lands inside a visible triangle whose sampled atlas texel is opaque.
	function pixelHitTest(c:SpineCharacter, mx:Float, my:Float):Bool
	{
		var s = c.sprite;
		var verts:Array<Float> = [];
		var drawOrder:Array<spine.Slot> = s.skeleton.drawOrder;
		var i:Int = drawOrder.length - 1;
		while (i >= 0)
		{
			var slot:spine.Slot = drawOrder[i];
			i--;
			var att = slot.attachment;
			var worldX:Array<Float> = null;
			var uvs:Array<Float> = null;
			var tris:Array<Int> = null;
			var tex:Dynamic = null;
			if (Std.isOfType(att, RegionAttachment))
			{
				var region:RegionAttachment = cast att;
				verts.resize(8);
				region.computeWorldVertices(slot, verts, 0, 2);
				worldX = toScreen(s, verts, 4);
				uvs = region.uvs;
				tris = [0, 1, 2, 2, 3, 0];
				tex = cast(region.region, TextureAtlasRegion).page.texture;
			}
			else if (Std.isOfType(att, MeshAttachment))
			{
				var mesh:MeshAttachment = cast att;
				verts.resize(mesh.worldVerticesLength);
				mesh.computeWorldVertices(slot, 0, mesh.worldVerticesLength, verts, 0, 2);
				worldX = toScreen(s, verts, mesh.worldVerticesLength >> 1);
				uvs = mesh.uvs;
				tris = mesh.triangles;
				tex = cast(mesh.region, TextureAtlasRegion).page.texture;
			}
			else
				continue;

			if (pointInTrisScreen(mx, my, worldX, uvs, tris, tex))
				return true;
		}
		return false;
	}

	// Map skeleton-local vertices to screen coordinates, reusing the sprite's
	// own transform (handles scale / angle / offset / position like render()).
	function toScreen(s:NoCullSkeletonSprite, verts:Array<Float>, vcount:Int):Array<Float>
	{
		var out:Array<Float> = [];
		out.resize(vcount * 2);
		var k:Int = 0;
		while (k < vcount)
		{
			var p:Array<Float> = [verts[k * 2], verts[k * 2 + 1]];
			s.skeletonToHaxeWorldCoordinates(p);
			out[k * 2] = p[0];
			out[k * 2 + 1] = p[1];
			k++;
		}
		return out;
	}

	// Barycentric point-in-triangle on screen-space verts. If the point is
	// inside, sample the atlas page at the interpolated UV; return true only
	// when that texel is opaque (alpha >= threshold). tex null -> treat the
	// geometry itself as opaque (safe fallback so a char is never ungrabbable).
	function pointInTrisScreen(px:Float, py:Float, verts:Array<Float>, uvs:Array<Float>,
		tris:Array<Int>, tex:Dynamic):Bool
	{
		var bmp = (tex != null) ? cast(tex, FlxGraphic).bitmap : null;
		var W:Int = (bmp != null) ? bmp.width : 0;
		var Hh:Int = (bmp != null) ? bmp.height : 0;
		var t:Int = 0;
		while (t < tris.length)
		{
			var ia:Int = tris[t], ib:Int = tris[t + 1], ic:Int = tris[t + 2];
			t += 3;
			var ax:Float = verts[ia * 2], ay:Float = verts[ia * 2 + 1];
			var bx:Float = verts[ib * 2], by:Float = verts[ib * 2 + 1];
			var cx:Float = verts[ic * 2], cy:Float = verts[ic * 2 + 1];
			var v0x:Float = bx - ax, v0y:Float = by - ay;
			var v1x:Float = cx - ax, v1y:Float = cy - ay;
			var v2x:Float = px - ax, v2y:Float = py - ay;
			var denom:Float = v0x * v1y - v1x * v0y;
			if (denom == 0)
				continue;
			var w1:Float = (v2x * v1y - v1x * v2y) / denom;
			var w2:Float = (v0x * v2y - v2x * v0y) / denom;
			var w0:Float = 1 - w1 - w2;
			if (w0 >= 0 && w1 >= 0 && w2 >= 0)
			{
				if (bmp == null)
					return true;
				var u:Float = w0 * uvs[ia * 2] + w1 * uvs[ib * 2] + w2 * uvs[ic * 2];
				var v:Float = w0 * uvs[ia * 2 + 1] + w1 * uvs[ib * 2 + 1] + w2 * uvs[ic * 2 + 1];
				var tx:Int = Std.int(u * W);
				var ty:Int = Std.int(v * Hh);
				if (tx >= 0 && tx < W && ty >= 0 && ty < Hh)
				{
					var a:Int = (bmp.getPixel32(tx, ty) >> 24) & 0xFF;
					if (a >= 8)
						return true;
				}
			}
		}
		return false;
	}

	function isOverUI(px:Float, py:Float):Bool
	{
		// 四区编辑器边框：工具栏 / 左侧角色列表 / 右侧检查器 / 底部状态栏（侧栏可隐藏）
		if (py <= TOP_BAR_H) return true;
		if (py >= FlxG.height - STATUS_H) return true;
		// 收起后仍留在屏幕边缘的三角把手
		if (px <= 24 || px >= FlxG.width - 24) return true;
		if (px <= (leftPanelVisible ? LEFT_W : 0)) return true;
		if (px >= FlxG.width - (rightPanelVisible ? RIGHT_W : 0)) return true;
		return false;
	}

	function updateCamera(elapsed:Float):Void
	{
		// Keyboard pan (skip while typing in an input field) — moves the active char
		var typing:Bool = EditorUITheme.isTyping();
		var panSpeed:Float = 600 * elapsed; // screen pixels; camera stays at zoom 1
		if (!typing && activeChar != null)
		{
			var s = activeChar.sprite;
			if (controls.UI_LEFT || FlxG.keys.pressed.A) s.x -= panSpeed;
			if (controls.UI_RIGHT || FlxG.keys.pressed.D) s.x += panSpeed;
			if (controls.UI_UP || FlxG.keys.pressed.W) s.y -= panSpeed;
			if (controls.UI_DOWN || FlxG.keys.pressed.S) s.y += panSpeed;

			if (FlxG.keys.justPressed.R)
				resetCamera();
		}

		// Ctrl + 鼠标滚轮：缩放当前选中角色；Shift 再乘 4 倍速度（原 Psych shiftMult 约定）
		// 普通滚轮不再缩放（左右栏滚轮由 ScrollView 接管）
		if (FlxG.mouse.wheel != 0 && FlxG.keys.pressed.CONTROL && activeChar != null)
		{
			var wheelMult:Float = FlxG.keys.pressed.SHIFT ? 4 : 1;
			zoomActive(Math.pow(1.12, FlxG.mouse.wheel * wheelMult));
		}

		// Drag to move: a specific character if one was grabbed, else pan all.
		var mx:Float = FlxG.mouse.x;
		var my:Float = FlxG.mouse.y;
		if (FlxG.mouse.pressed && !awaitingMouseRelease && !isOverUI(mx, my))
		{
			if (!dragging)
			{
				// Begin a drag only when an opaque pixel is grabbed. Clicking
				// the transparent gap starts nothing.
				var hit:SpineCharacter = charUnderMouse();
				if (hit != null)
				{
					dragging = true;
					dragStartMouseX = mx;
					dragStartMouseY = my;
					dragTarget = hit;
					hit.dragStartX = hit.sprite.x;
					hit.dragStartY = hit.sprite.y;
				}
			}
			else if (dragTarget != null)
			{
				var dx:Float = mx - dragStartMouseX;
				var dy:Float = my - dragStartMouseY;
				// Follow the mouse (character moves the same direction as the drag).
			dragTarget.sprite.x = dragTarget.dragStartX + dx;
			dragTarget.sprite.y = dragTarget.dragStartY + dy;
			// Keep the smooth-zoom target in lock-step with the drag so the
			// next update() lerp doesn't yank the character back.
			dragTarget.vX = dragTarget.sprite.x;
			dragTarget.vY = dragTarget.sprite.y;
		}
	}
	else
		dragging = false;
}

	override function update(elapsed:Float)
	{
		// A click that "passes through" when a native file dialog closes can
		// instantly grab/drag a character and overwrite the path inputs. Ignore
		// the stray press for a few frames, and only re-arm once the button is
		// actually released.
		if (inputLockFrames > 0)
		{
			inputLockFrames--;
			dragging = false;
			if (FlxG.mouse.pressed)
				awaitingMouseRelease = true;
		}
		else if (awaitingMouseRelease && !FlxG.mouse.pressed)
		{
			awaitingMouseRelease = false;
		}

		if (FlxG.mouse.justPressed && !awaitingMouseRelease)
		{
			var mx:Float = FlxG.mouse.x;
			var my:Float = FlxG.mouse.y;
			var hitHandle:Bool = false;
			if (leftHandle != null && leftHandle.visible
				&& mx >= leftHandle.x && mx <= leftHandle.x + leftHandle.width
				&& my >= leftHandle.y && my <= leftHandle.y + leftHandle.height)
			{
				toggleLeftPanel();
				hitHandle = true;
			}
			else if (rightHandle != null && rightHandle.visible
				&& mx >= rightHandle.x && mx <= rightHandle.x + rightHandle.width
				&& my >= rightHandle.y && my <= rightHandle.y + rightHandle.height)
			{
				toggleRightPanel();
				hitHandle = true;
			}
			if (!hitHandle && !isOverUI(mx, my))
			{
				// Only an opaque-pixel hit selects and starts a drag. Clicking
				// the transparent gap does nothing (no drag, no pan).
				var c:SpineCharacter = charUnderMouse();
				if (c != null)
				{
					selectChar(c);
					dragging = true;
					dragStartMouseX = mx;
					dragStartMouseY = my;
					dragTarget = c;
					c.dragStartX = c.sprite.x;
					c.dragStartY = c.sprite.y;
				}
			}
		}

		// 返回/退出：BACKSPACE 只用于文本编辑，绝不触发退出；ESC / 手柄 B 走带提示的 requestExit
		if (spineImportDialog.length > 0)
		{
			if (FlxG.keys.justPressed.ESCAPE || FlxG.gamepads.anyJustPressed(B))
				closeSpineFolderPicker();
		}
		else if (exitDialog.length > 0)
		{
			if (FlxG.keys.justPressed.ESCAPE)
				closeExitDialog();
		}
		else if (FlxG.keys.justPressed.ESCAPE || FlxG.gamepads.anyJustPressed(B))
		{
			requestExit();
		}

		updateCamera(elapsed);

		// Smooth zoom: glide every character's scale/position toward its target
		// (set by zoomChar) instead of snapping. The exponential factor is
		// frame-rate independent, so the glide feels the same at any FPS.
		var zoomK:Float = 1 - Math.exp(-zoomSmoothRate * elapsed);
		for (c in characters)
		{
			var s = c.sprite;
			// Lerp the magnitude (always positive) and re-apply the flip sign
			// from the booleans, so the scale can never cross zero and the
			// character never gets squashed.
			var magX:Float = FlxMath.lerp(Math.abs(s.scaleX), c.vMagX, zoomK);
			var magY:Float = FlxMath.lerp(Math.abs(s.scaleY), c.vMagY, zoomK);
			s.x = FlxMath.lerp(s.x, c.vX, zoomK);
			s.y = FlxMath.lerp(s.y, c.vY, zoomK);
			s.scaleX = magX * (s.flipX ? -1 : 1);
			s.scaleY = magY * (s.flipY ? -1 : 1);
		}
		syncTransformInputs();

		// 右栏平滑滚轮：逐帧逼近目标位置
		if (rightScrollSmoothing && rightScroll != null)
		{
			rightScrollTarget = Math.max(0, Math.min(rightScroll.vscrollMax, rightScrollTarget));
			var k:Float = 1 - Math.exp(-14 * elapsed);
			rightScroll.vscrollPos = FlxMath.lerp(rightScroll.vscrollPos, rightScrollTarget, k);
			if (Math.abs(rightScroll.vscrollPos - rightScrollTarget) < 0.5)
			{
				rightScroll.vscrollPos = rightScrollTarget;
				rightScrollSmoothing = false;
			}
		}

		// 背景音乐始终跟随游戏主音量 × 10%，并在主音量变化时实时生效
		if (bgm != null)
		{
			var targetVol:Float = (FlxG.sound.muted ? 0 : FlxG.sound.volume) * BGM_VOLUME_RATIO;
			bgm.volume = FlxMath.lerp(bgm.volume, targetVol, 1 - Math.exp(-6 * elapsed));
		}

		// HaxeUI's inertial ScrollView still writes hscroll.pos on horizontal drag
		// even when horizontalScrollPolicy == NEVER; pin horizontal offset to 0.
		if (leftScroll != null && leftScroll.hscrollPos != 0) leftScroll.hscrollPos = 0;
		if (rightScroll != null && rightScroll.hscrollPos != 0) rightScroll.hscrollPos = 0;

		updateMemText();
		updateInfo();
		updateHandles(elapsed);
		updateHintTransition(elapsed);
		super.update(elapsed);
	}

	function requestExit():Void
	{
		if (exitDialog.length > 0)
		{
			closeExitDialog();
			return;
		}
		if (characters.length == 0)
		{
			onBack();
			return;
		}
		showExitConfirm();
	}

	function showExitConfirm():Void
	{
		closeExitDialog();
		var overlay:Box = new Box();
		overlay.addClass('ed-overlay');
		overlay.x = 0; overlay.y = 0;
		overlay.width = FlxG.width; overlay.height = FlxG.height;
		exitDialog.push(EditorUITheme.track(overlay));

		var dlgW:Float = 440;
		var box:VBox = new VBox();
		box.addClass('ed-panel');
		box.padding = 20;
		box.verticalSpacing = 18;
		box.width = dlgW;
		box.x = (FlxG.width - dlgW) / 2;
		box.addComponent(EditorUITheme.head(Language.get('spine_exit_title')));
		box.addComponent(EditorUITheme.label(Language.get('spine_exit_body')));

		var row:HBox = new HBox();
		row.horizontalSpacing = 10;
		var sp:Box = new Box(); sp.percentWidth = 100;
		row.addComponent(sp);
		row.addComponent(fixedButton(Language.get('spine_cancel'), closeExitDialog, 100, 34, 'ed-tab'));
		row.addComponent(fixedButton(Language.get('spine_confirm'), function() {
			closeExitDialog();
			onBack();
		}, 100, 34, 'ed-tab danger'));
		box.addComponent(row);
		box.y = (FlxG.height - 160) / 2;
		exitDialog.push(EditorUITheme.track(box));
		EditorUITheme.crisp(box);
		EditorUITheme.sync();
	}

	function closeExitDialog():Void
	{
		for (c in exitDialog)
		{
			uiComponents.remove(c);
			try haxe.ui.core.Screen.instance.removeComponent(c) catch (e:Dynamic) {}
			try c.destroy() catch (e:Dynamic) {}
		}
		exitDialog = [];
		EditorUITheme.sync();
	}

	function onBack():Void
	{
		MusicBeatState.switchState(new MasterEditorMenu());
	}

	// ------------------------------------------------------------------
	// Helpers
	// ------------------------------------------------------------------
	function onCharFpsChanged(idx:Int):Void
	{
		if (idx < 0 || idx >= CHAR_FPS_CHOICES.length) return;
		charFps = CHAR_FPS_CHOICES[idx];
		applyCharFps();
		var label:String = charFps == 0 ? Language.get('spine_fps_unlimited') : Std.string(Std.int(charFps)) + ' FPS';
		showHint(StringTools.replace(Language.get('spine_fps_set'), '{0}', label));
	}

	function applyCharFps():Void
	{
		for (c in characters)
			if (c.sprite != null) c.sprite.updateRate = charFps;
	}

	function updateInfo():Void
	{
		if (infoLabel == null)
			return;
		var n:Int = characters.length;
		var idx:Int = activeChar != null ? characters.indexOf(activeChar) : -1;
		var zoomPct:Int = activeChar != null ? Math.round(Math.abs(activeChar.sprite.scaleX) * 100) : 100;
		var skin:String = (activeChar != null && activeChar.skinNames.length > 0) ? activeChar.skinNames[activeChar.curSkin] : "—";
		// 显示源骨架的 Spine 版本，不限版本（含 3.8 / 4.1 / 4.2 / 4.3 等）
		var ver:String = (activeChar != null && activeChar.skeletonVersion != null && activeChar.skeletonVersion.length > 0)
			? activeChar.skeletonVersion : '—';
		var wantW:Float = FlxG.width - 392;
		if (infoLabel.width != wantW) infoLabel.width = wantW;
		// 动画名已在右侧列表高亮显示，状态栏不再重复 Anim 字段，把空间让给角色名
		var tail:String = 'Zoom: ${zoomPct}%  Skin: ${skin}  Spine: ${ver}';
		var head:String = 'Char: ';
		var idxTag:String = activeChar != null ? ' (${idx + 1}/${n})  ' : '  ';
		var maxPx:Float = wantW - 8;
		var fixedW:Float = estimateInfoWidth(head + idxTag + tail);
		var nm:String = activeChar != null ? activeChar.name : '—';
		var txt:String = head + nm + idxTag + tail;
		if (estimateInfoWidth(txt) > maxPx && activeChar != null)
		{
			// 只省略角色名尾部，绝不把 Char: 前缀、序号或右侧状态字段从左侧整行裁掉
			var budget:Float = maxPx - fixedW - 20; // 20 = "…" 的点阵宽度
			if (budget >= 12)
			{
				var sb:StringBuf = new StringBuf();
				var w:Float = 0;
				for (i in 0...nm.length)
				{
					var code:Int = StringTools.fastCodeAt(nm, i);
					var cw:Float = code > 127 ? 20 : 12;
					if (w + cw > budget) break;
					sb.addChar(code);
					w += cw;
				}
				nm = sb.toString() + '…';
			}
			else
				nm = '…';
			txt = head + nm + idxTag + tail;
		}
		infoLabel.text = txt;
	}

	/** Fusion Pixel 10px × 2 的点阵宽度估算：ASCII 12px，非 ASCII 含省略号 20px */
	static function estimateInfoWidth(s:String):Float
	{
		var w:Float = 0;
		for (i in 0...s.length)
			w += StringTools.fastCodeAt(s, i) > 127 ? 20 : 12;
		return w;
	}

	/** 显示提示并重启 3s 计时；渐隐/渐显期间重复调用可随时打断并平滑反向 */
	function showHint(msg:String):Void
	{
		if (hintLabel != null)
		{
			hintLabel.text = msg;
			hintLabel.width = hintBarWidth(msg);
			hintLabel.syncComponentValidation(false);
			hintLabel.visible = true;
		}
		hintActive = true;
		hintTimer = HINT_DURATION;
	}

	/** 按 Fusion Pixel 20px 点阵字宽估算提示条宽度，让底板贴合文本而非铺满整行 */
	static function hintBarWidth(msg:String):Float
	{
		if (msg == null) return 100;
		var est:Float = 16; // 左右内边距与边框
		for (i in 0...msg.length)
		{
			var code:Int = StringTools.fastCodeAt(msg, i);
			est += (code == '\n'.code) ? 0 : (code > 127 ? 20 : 12);
		}
		return FlxMath.bound(est, 100, FlxG.width - 16);
	}

	/** 提示 3s 后纯透明度渐隐/渐显，支持随时打断；所有面板布局保持固定，杜绝底边错位 */
	function updateHintTransition(elapsed:Float):Void
	{
		if (hintActive)
		{
			hintTimer -= elapsed;
			if (hintTimer <= 0) hintActive = false;
		}
		var targetA:Float = hintActive ? 1 : 0;
		if (Math.abs(hintAlpha - targetA) <= 0.005)
		{
			if (hintAlpha != targetA)
			{
				hintAlpha = targetA;
				if (hintLabel != null)
				{
					hintLabel.alpha = hintAlpha;
					hintLabel.visible = hintAlpha > 0.01;
				}
			}
			return;
		}
		hintAlpha += (targetA - hintAlpha) * (1 - Math.exp(-10 * elapsed));
		if (hintLabel != null)
		{
			hintLabel.alpha = hintAlpha;
			hintLabel.visible = hintAlpha > 0.01;
		}
	}

	// Refresh the bottom-left memory readout: current RAM usage plus the peak
	// seen since entering this state (mirrors the FPS counter's mempeak line).
	function updateMemText():Void
	{
		if (memLabel == null)
			return;
		var bytes:Float = getMemBytes();
		if (bytes > memPeak)
			memPeak = bytes;
		memLabel.text = 'RAM: ' + flixel.util.FlxStringUtil.formatBytes(bytes)
			+ '   Peak: ' + flixel.util.FlxStringUtil.formatBytes(memPeak);
	}

	// Current memory usage in bytes (cpp targets read the GC stats; other
	// targets fall back to 0 since the runtime doesn't expose it the same way).
	function getMemBytes():Float
	{
		#if cpp
		try
		{
			var v:Dynamic = Gc.memInfo64(Gc.MEM_INFO_USAGE);
			if (Std.is(v, Float) || Std.is(v, Int))
			{
				var m:Float = cast v;
				if (Math.isFinite(m) && m >= 0)
					return m;
			}
		}
		catch (e:Dynamic) {}
		try
		{
			var v:Dynamic = Gc.memInfo(Gc.MEM_INFO_USAGE);
			if (Std.is(v, Float) || Std.is(v, Int))
			{
				var m:Float = cast v;
				if (Math.isFinite(m) && m >= 0)
					return m;
			}
		}
		catch (e:Dynamic) {}
		#end
		return 0;
	}

	function dirname(p:String):String
	{
		var idx:Int = -1;
		var i:Int = p.lastIndexOf("/"); if (i > idx) idx = i;
		var j:Int = p.lastIndexOf("\\"); if (j > idx) idx = j;
		return idx > -1 ? p.substring(0, idx) : "";
	}

	function readText(path:String):String
	{
		#if sys
		if (sys.FileSystem.exists(path))
			return sys.io.File.getContent(path);
		#end
		return openfl.utils.Assets.getText(path);
	}

	function readBytes(path:String):haxe.io.Bytes
	{
		#if sys
		if (sys.FileSystem.exists(path))
			return sys.io.File.getBytes(path);
		#end
		var data = openfl.utils.Assets.getBytes(path);
		return haxe.io.Bytes.ofData(data);
	}
}

/**
 * A single character's saved state — this IS the preset file (one JSON object).
 * It is backwards-compatible with the older whole-scene format that wrapped this
 * in a `characters` array. `flipX`/`flipY` are captured alongside the scale so a
 * flipped character survives a round-trip (the skeleton's flip works by negating
 * `scaleY`, so saving only the scale would lose the flip).
 */
typedef SpineCharPreset =
{
	version:Int,
	name:String,
	atlasPath:String,
	skeletonPath:String,
	x:Float,
	y:Float,
	scaleX:Float,
	scaleY:Float,
	flipX:Bool,
	flipY:Bool,
	r:Float,
	g:Float,
	b:Float,
	curSkin:Int,
	looping:Bool,
	currentAnim:String,
	// Per-layer animations (track index -> animation name). Empty for
	// pre-layering presets; restored onto separate Spine tracks on load.
	layers:Array<SpineLayerPreset>
}

/**
 * One stacked animation layer: a Spine AnimationState track index and the
 * animation name playing on it.
 */
typedef SpineLayerPreset =
{
	track:Int,
	anim:String,
	// Whether this layer's animation loops (per-layer, controlled by the Loop
	// checkbox). Optional for older presets.
	?loop:Bool
}

/**
 * A single Spine character instance and all of its independently-controlled
 * state (animation list, current skin, loop flag, loaded file paths).
 */
private class SpineCharacter
{
	public var sprite:NoCullSkeletonSprite;
	public var name:String;
	public var atlasPath:String;
	public var skeletonPath:String;
	// 骨架文件的 Spine 版本（如 "4.2.8"）；null 表示未检测到（非 sys 平台）
	public var skeletonVersion:String = null;
	// 实时内存转换的源版本与有损项数量（null 表示未经转换）
	public var convertedFromVersion:String = null;
	public var convertLossCount:Int = 0;
	public var animList:Array<String>;
	public var currentAnim:String;
	public var skinNames:Array<String>;
	public var curSkin:Int;
	public var looping:Bool;
	// Layered playback: a Spine character can stack several animations by
	// putting each on a separate AnimationState track ("layer"). trackAnims
	// maps a track index -> the animation name currently playing on that
	// layer; currentTrack is the layer the next clicked animation goes onto
	// (selected via the right-panel stepper).
	public var trackAnims:Map<Int, String> = new Map();
	public var currentTrack:Int = 0;
	// Per-layer loop flag (track index -> looping). The Loop checkbox controls
	// only the currently selected layer, so each stacked animation can loop
	// (or not) independently. Missing entries fall back to `looping`.
	public var trackLoops:Map<Int, Bool> = new Map();
	// Per-character RGB tint (0..1) applied to skeleton.color.
	public var r:Float = 1;
	public var g:Float = 1;
	public var b:Float = 1;
	// Transient: character position captured when a drag starts.
	public var dragStartX:Float;
	public var dragStartY:Float;
	// Smooth-zoom targets. Each frame update() lerps the sprite's scale and
	// position toward these so zooming glides instead of snapping. The scale's
	// Smooth-zoom targets. Each frame update() lerps the sprite's scale
	// magnitude and position toward these so zooming glides instead of
	// snapping. The scale is stored as a POSITIVE magnitude; the flip is kept
	// as the SIGN of the flipX/flipY booleans (applied in update()), which
	// avoids the lerp ever crossing scale = 0 and squashing the character.
	public var vMagX:Float = 1;
	public var vMagY:Float = 1;
	public var vX:Float = 0;
	public var vY:Float = 0;

	public function new(sprite:NoCullSkeletonSprite, name:String, atlasPath:String, skeletonPath:String)
	{
		this.sprite = sprite;
		this.name = name;
		this.atlasPath = atlasPath;
		this.skeletonPath = skeletonPath;
		this.animList = [];
		this.currentAnim = '';
		this.skinNames = [];
		this.curSkin = 0;
		this.looping = true;
		this.trackAnims = new Map<Int, String>();
		this.currentTrack = 0;
		this.trackLoops = new Map<Int, Bool>();
		this.dragStartX = 0;
		this.dragStartY = 0;
	}
}
