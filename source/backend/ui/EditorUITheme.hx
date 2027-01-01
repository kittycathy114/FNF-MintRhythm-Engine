package backend.ui;

import haxe.ui.Toolkit;
import haxe.ui.core.Component;
import haxe.ui.core.Screen;
import haxe.ui.components.Button;
import haxe.ui.components.DropDown;
import haxe.ui.components.Label;
import haxe.ui.components.NumberStepper;
import haxe.ui.components.HorizontalSlider;
import haxe.ui.components.TextArea;
import haxe.ui.backend.TextDisplayImpl;
import haxe.ui.containers.Box;
import haxe.ui.containers.HBox;
import haxe.ui.containers.ScrollView;
import haxe.ui.containers.VBox;
import haxe.ui.constants.ScrollMode;
import haxe.ui.constants.ScrollPolicy;
import haxe.ui.data.ArrayDataSource;
import haxe.ui.events.MouseEvent;
import haxe.ui.events.UIEvent;
import haxe.ui.focus.FocusManager;
import backend.ClientPrefs;
import backend.Paths;

/**
 * Spine 相关编辑器的共享 HaxeUI 主题与控件工厂。
 * - Fusion Pixel 10px 点阵字体（2× = 20px），按语言选 latin / zh_hans / zh_hant；
 *   20px 兼顾点阵锐利度与可读性，工具栏可显示完整标签而不挤压断字。
 * - 全部文本禁用换行与抗锯齿，点阵边缘锐利；
 * - 灰紫配色沿用原 PsychUI，分段选项卡风格用于页签与分组操作。
 */
class EditorUITheme
{
	public static inline var FONT_SIZE:Int = 20; // Fusion Pixel 10px 的 2× 整数倍

	public static inline var C_BG:Int = 0xFF1A1A24;
	public static inline var C_PANEL:Int = 0xFF242433;
	public static inline var C_PANEL_HEAD:Int = 0xFF2C2C3E;
	public static inline var C_BORDER:Int = 0xFF3A3A4A;
	public static inline var C_ACCENT:Int = 0xFF8A7BD8;

	static var initialized:Bool = false;
	static var fontName:String = '';

	/** 按当前语言选 Fusion Pixel 10px 变体（三变体 cmap 均覆盖中英繁简） */
	public static function pixelFontFor(?language:String):String
	{
		var lang:String = (language != null) ? language : ClientPrefs.data.language;
		var variant:String = switch (lang)
		{
			case 'zh_cn': 'zh_hans';
			case 'zh_tw': 'zh_hant';
			default: 'latin';
		};
		return Paths.font('fusion-pixel/10/fusion-pixel-10px-monospaced-$variant.ttf');
	}

	public static function init(?language:String):Void
	{
		if (!Toolkit.initialized)
		{
			Toolkit.autoScale = false;
			Toolkit.init();
		}
		FocusManager.instance.autoFocus = false;

		var nextFont:String = pixelFontFor(language);
		if (initialized && nextFont == fontName) return;
		fontName = nextFont;
		initialized = true;

		Toolkit.styleSheet.parse('
			.ed-btn { font-name: ${fontName}; font-size: ${FONT_SIZE}px; background: #3A3A4A #3A3A4A vertical; background-opacity: 0.62; color: #F2F0FA; border: 1px solid #4A4A60; border-radius: 4px; filter: none; padding: 0px; }
			.ed-btn .label { color: #F2F0FA; word-wrap: false; }
			.ed-btn:hover { background: #5A5A6E #5A5A6E vertical; border-color: #7B7B9C; }
			.ed-btn:down { background: #20202C #20202C vertical; }
			.ed-btn.accent { background: #5A4FA0 #5A4FA0 vertical; border-color: #8A7BD8; }
			.ed-btn.accent .label { color: #FFFFFF; }
			.ed-btn.accent:hover { background: #6C60B8 #6C60B8 vertical; }
			.ed-btn.danger { background: #7A3A4A #7A3A4A vertical; border-color: #C85A6A; }
			.ed-btn.danger:hover { background: #944659 #944659 vertical; }
			.ed-tab { background: #282838 #282838 vertical; background-opacity: 0.58; border: 1px solid #3A3A4A; border-radius: 0px; }
			.ed-tab:hover { background: #3A3A4E #3A3A4E vertical; background-opacity: 0.78; }
			.ed-tab.active { background: #5A4FA0 #5A4FA0 vertical; background-opacity: 0.78; border-color: #8A7BD8; }
			.ed-tab.active .label { color: #FFFFFF; }
			.ed-section { background: #2C2C3E #2C2C3E vertical; background-opacity: 0.62; border: 1px solid #3A3A4A; border-radius: 4px; }
			.ed-section .label { color: #FFD76E; word-wrap: false; }
			.ed-label { font-name: ${fontName}; font-size: ${FONT_SIZE}px; color: #F2F0FA; word-wrap: false; }
			.ed-label.muted { color: #AAA8C2; }
			.ed-label.gold { color: #FFD76E; }
			.ed-label.green { color: #7FD8A0; }
			.ed-label.cyan { color: #7FD8E8; }
			.ed-head { font-name: ${fontName}; font-size: ${FONT_SIZE}px; color: #FFD76E; word-wrap: false; }
			.ed-panel { background-color: #242433; border: 1px solid #3A3A4A; border-radius: 6px; }
			.ed-panel-head { background-color: #2C2C3E; border: 1px solid #3A3A4A; border-radius: 4px; }
			.ed-toolbar { background-color: #222230; border-bottom: 1px solid #3A3A4A; }
			.ed-status { background-color: #222230; border-top: 1px solid #3A3A4A; }
			.ed-overlay { background-color: #000000; background-opacity: 0.82; }
			.ed-gold-line { background-color: #8A7BD8; }
			.ed-input { font-name: ${fontName}; font-size: ${FONT_SIZE}px; color: #F4F2FF; background-color: #1E1E2C; border: 1px solid #5C5C78; border-radius: 4px; padding: 4px; word-wrap: false; }
			.ed-input:empty { color: #8E8CA8; }
			.ed-input:hover { border-color: #7A7A9C; }
			.ed-input:active { border-color: #A89BF2; background-color: #262638; }
			.ed-input:focus { border-color: #A89BF2; }
			.ed-scroll { background-color: #1A1A26; border: 1px solid #3A3A4A; border-radius: 4px; }
			.ed-scroll .scrollview-contents { background-color: none; }
			.ed-scroll .scroll { background-color: #14141E; border: none; border-radius: 5px; }
			.ed-scroll .vertical-scroll { width: 14px; }
			.ed-scroll .scroll .button { width: 10px; background-color: #8A7BD8; border: none; border-radius: 5px; filter: none; opacity: 0.9; }
			.ed-scroll .vertical-scroll .thumb { width: 10px; }
			.ed-scroll .scroll .button:hover { background-color: #A89BF2; opacity: 1; }
			.ed-row { background-color: #242433; border: 1px solid #3A3A4A; border-radius: 4px; pointer-events: true; cursor: pointer; }
			.ed-row:hover { background-color: #35354A; border-color: #8A7BD8; }
			.ed-checkbox { background-color: #242433; border-color: #4A4A60; }
			.ed-checkbox:selected { background-color: #8A7BD8; border-color: #B0A2F0; }
			.ed-slider { background-color: #242433; border: 1px solid #3A3A4A; }
			.ed-dropdown { font-name: ${fontName}; font-size: ${FONT_SIZE}px; }
			.ed-stepper { font-name: ${fontName}; font-size: ${FONT_SIZE}px; }
			.ed-sep { background-color: #3A3A4A; }
			.ed-input { font-name: ${fontName}; font-size: ${FONT_SIZE}px; color: #F4F2FF; background-color: #1E1E2C; background-opacity: 0.58; border: 1px solid #5C5C78; border-radius: 4px; padding: 4px; word-wrap: false; }
			.ed-scroll { background-color: #1A1A26; background-opacity: 0.35; border: 1px solid #3A3A4A; border-radius: 4px; }
			.ed-panel.ed-glass, .ed-toolbar.ed-glass, .ed-status.ed-glass { background-color: #262538; background-opacity: 0.50; border: 1px solid #8A86AE; }
			.ed-panel-head.ed-glass { background-color: #35324A; background-opacity: 0.72; border-color: #6A668A; }
			.ed-btn.small-text { font-size: 10px; }
			.ed-btn.small-text .label { font-size: 10px; }
			.ed-scroll.ed-glass-clear { background-color: #161626; background-opacity: 0.22; }
			.ed-scroll.ed-glass-clear .scroll { background-color: #8A7BD8; background-opacity: 0.65; }
			.ed-btn.ed-glass-item { background-color: #35354A; background-opacity: 0.55; }
			.ed-btn.ed-glass-item:hover { background-color: #4A4A66; background-opacity: 0.78; }
			.ed-btn.ed-glass-item.accent { background-color: #5A4FA0; background-opacity: 0.85; }
			.ed-section.ed-glass-item { background-color: #2C2C3E; background-opacity: 0.45; }
			.ed-input.ed-glass-input { background-color: #1E1E2C; background-opacity: 0.45; }
			.ed-btn.track-0 { background: #5A4FA0 #5A4FA0 vertical; background-opacity: 0.85; border-color: #8A7BD8; }
			.ed-btn.track-0 .label { color: #FFFFFF; }
			.ed-btn.track-1 { background: #2C7585 #2C7585 vertical; background-opacity: 0.85; border-color: #5CD8E8; }
			.ed-btn.track-1 .label { color: #FFFFFF; }
			.ed-btn.track-2 { background: #2E7D52 #2E7D52 vertical; background-opacity: 0.85; border-color: #7FD8A0; }
			.ed-btn.track-2 .label { color: #FFFFFF; }
			.ed-btn.track-3 { background: #8A6A2E #8A6A2E vertical; background-opacity: 0.85; border-color: #FFD76E; }
			.ed-btn.track-3 .label { color: #FFFFFF; }
			.ed-btn.track-4 { background: #8A3A5A #8A3A5A vertical; background-opacity: 0.85; border-color: #F08AB0; }
			.ed-btn.track-4 .label { color: #FFFFFF; }
			.ed-btn.track-5 { background: #3A5A9A #3A5A9A vertical; background-opacity: 0.85; border-color: #8AB0F0; }
			.ed-btn.track-5 .label { color: #FFFFFF; }
			/* 画布底部灰色操作提示条：加半透明深色底板，避免亮色角色贴图压住文字 */
			.ed-label.ed-hint-bar { background-color: #161624; background-opacity: 0.82; border: 1px solid #6A668A; border-radius: 3px; padding: 0px 6px; }
			/* 底部状态栏右侧信息：文本贴右边缘，与左侧 RAM 行对称 */
			.ed-label.ed-info-right { text-align: right; }
			/* 角色帧率下拉：本体与弹出列表统一 Fusion Pixel 点阵字体和深紫半透明皮肤 */
			.ed-dropdown.dropdown { font-name: ${fontName}; font-size: ${FONT_SIZE}px; color: #F2F0FA; background-color: #1E1E2C; background-opacity: 0.72; border: 1px solid #5C5C78; border-radius: 4px; padding: 4px 8px; }
			.ed-dropdown.dropdown:hover { border-color: #7A7A9C; }
			.ed-dropdown.dropdown:down { border-color: #A89BF2; background-color: #2C2C3E; }
			.ed-dropdown.dropdown .itemrenderer .label { font-name: ${fontName}; font-size: ${FONT_SIZE}px; color: #F2F0FA; }
			/* Mobile 默认把 DropDown 切到 mode:mobile（全屏 modal-background + 75% 屏宽弹窗），
			   编辑器下拉改为小弹窗以贴合控件，不再压白整个画面 */
			.dropdown.ed-dropdown:mobile { mode: default; }
			.ed-fps-dropdown-popup { background-color: #242438; background-opacity: 0.96; border: 1px solid #8A7BD8; border-radius: 4px; padding: 2px; }
			.ed-fps-dropdown-popup:mobile { width: 140px; }
			.ed-fps-dropdown-popup > .scrollview, .ed-fps-dropdown-popup > .scrollview:active { background-color: #242438; background-opacity: 0.96; border: none; }
			.ed-fps-dropdown-popup .scroll { background-color: #8A7BD8; background-opacity: 0.7; }
			.ed-fps-dropdown-popup .listview .listview-contents > .itemrenderer { padding: 5px 10px; background-color: #2C2C3E; background-opacity: 0.96; }
			.ed-fps-dropdown-popup .listview .listview-contents > .itemrenderer .label { font-name: ${fontName}; font-size: ${FONT_SIZE}px; color: #F2F0FA; }
			.ed-fps-dropdown-popup .listview .listview-contents > .itemrenderer:hover { background-color: #4A4A66; }
			.ed-fps-dropdown-popup .listview .listview-contents > .itemrenderer:hover .label { color: #FFFFFF; }
			.ed-fps-dropdown-popup .listview .listview-contents > .itemrenderer:selected { background-color: #5A4FA0; }
			.ed-fps-dropdown-popup .listview .listview-contents > .itemrenderer:selected .label { color: #FFFFFF; }
			/* HaxeUI LabelLayout 固定 top=paddingTop 不做内部垂直居中；并排标签补顶部内边距以对齐按钮/输入框文字 */
			.ed-label.ed-top-label { padding-top: 6px; }
		');
	}

	public static function track(comp:Component):Component
	{
		Screen.instance.addComponent(comp);
		return comp;
	}

	/** Box 的 DefaultLayout 会把子项重排到 (0,0)；绝对定位子项必须关闭 includeInLayout */
	public static function abs(comp:Component):Component
	{
		comp.includeInLayout = false;
		return comp;
	}

	/** 同步完成全屏布局与显示刷新（只在结构变化时调用，不要放进点击热路径） */
	public static function sync():Void
	{
		try
		{
			for (c in Screen.instance.rootComponents)
				c.syncComponentValidation(false);
		}
		catch (e:Dynamic) {}
	}

	/** 关闭本界面所有 HaxeUI 文本的抗锯齿，保留点阵字体锐利边缘 */
	public static function crisp(root:Component):Void
	{
		if (root == null) return;
		if (root.hasTextDisplay())
		{
			var td = root.getTextDisplay();
			if (Std.isOfType(td, TextDisplayImpl))
			{
				var impl:TextDisplayImpl = cast td;
				if (impl.tf != null) impl.tf.antialiasing = false;
			}
		}
		if (root.hasTextInput())
		{
			try
			{
				@:privateAccess var ti = root.getTextInput().tf;
				if (ti != null) ti.antialiasing = false;
			}
			catch (e:Dynamic) {}
		}
		for (child in root.childComponents)
			crisp(child);
	}

	public static function isTyping():Bool
	{
		return Std.isOfType(FocusManager.instance.focus, TextArea);
	}

	public static function clearFocus():Void
	{
		FocusManager.instance.focus = null;
	}

	public static function label(text:String, cls:String = ''):Label
	{
		var l:Label = new Label();
		l.text = text;
		l.addClass('ed-label');
		if (cls != '') l.addClass(cls);
		return l;
	}

	public static function head(text:String):Label
	{
		return label(text, 'ed-head');
	}

	public static function button(text:String, cb:Void->Void, cls:String = ''):Button
	{
		var b:Button = new Button();
		b.text = text;
		b.addClass('ed-btn');
		if (cls != '') b.addClass(cls);
		b.allowFocus = false;
		b.registerEvent(MouseEvent.CLICK, function(_) cb());
		return b;
	}

	public static function input(text:String = ''):TextArea
	{
		var t:TextArea = new TextArea();
		t.addClass('ed-input');
		t.text = text;
		styleTextSelection(t);
		return t;
	}

	/** 真占位文本：不把提示词写进 text，避免筛选框把提示词当成过滤条件 */
	public static function inputPlaceholder(placeholder:String):TextArea
	{
		var t:TextArea = new TextArea();
		t.addClass('ed-input');
		t.placeholder = placeholder;
		styleTextSelection(t);
		return t;
	}

	/** Flixel 后端 FlxInputText 默认选中色为黑色，在深色输入框里几乎不可见 */
	public static function styleTextSelection(area:TextArea):Void
	{
		#if (haxeui_flixel && flixel >= "5.9.0")
		try
		{
			@:privateAccess var ti = area.getTextInput().tf;
			if (ti != null)
			{
				ti.selectionColor = 0xFF4E79C4;
				ti.selectedTextColor = 0xFFFFFFFF;
				ti.caretColor = 0xFFE3C071;
			}
		}
		catch (e:Dynamic) {}
		#end
	}

	public static function slider(value:Float, cb:Float->Void):HorizontalSlider
	{
		var s:HorizontalSlider = new HorizontalSlider();
		s.addClass('ed-slider');
		s.min = 0;
		s.max = 1;
		s.value = value;
		s.allowFocus = false;
		s.registerEvent(UIEvent.CHANGE, function(_) cb((s.value : Float)));
		return s;
	}

	public static function stepper(value:Float, min:Float, max:Float, step:Float, cb:Float->Void):NumberStepper
	{
		var s:NumberStepper = new NumberStepper();
		s.addClass('ed-stepper');
		s.min = min;
		s.max = max;
		s.step = step;
		s.value = value;
		s.registerEvent(UIEvent.CHANGE, function(_) cb((s.value : Float)));
		return s;
	}

	public static function setDropDownItems(dd:DropDown, items:Array<String>):Void
	{
		var ds:ArrayDataSource<Dynamic> = new ArrayDataSource<Dynamic>();
		for (s in items)
			ds.add({text: s, value: s});
		dd.dataSource = ds;
	}

	public static function dropDown(items:Array<String>, selectedIndex:Int, cb:Int->Void):DropDown
	{
		var dd:DropDown = new DropDown();
		dd.addClass('ed-dropdown');
		dd.allowFocus = false;
		setDropDownItems(dd, items);
		dd.selectedIndex = selectedIndex;
		dd.registerEvent(UIEvent.CHANGE, function(_) cb(dd.selectedIndex));
		return dd;
	}

	public static function dropDownValue(dd:DropDown):String
	{
		var item:Dynamic = dd.selectedItem;
		if (item == null) return '';
		if (Std.isOfType(item, String)) return cast item;
		var v:Dynamic = Reflect.field(item, 'value');
		if (v != null) return Std.string(v);
		var t:Dynamic = Reflect.field(item, 'text');
		return (t != null) ? Std.string(t) : '';
	}

	public static function panel(title:String = ''):VBox
	{
		var box:VBox = new VBox();
		box.addClass('ed-panel');
		box.padding = 0;
		box.verticalSpacing = 0;
		if (title != '')
		{
			var head:Box = new Box();
			head.addClass('ed-panel-head');
			head.height = 30;
			var line:Box = new Box();
			line.addClass('ed-gold-line');
			line.height = 2;
			head.addComponent(abs(line));
			var lbl:Label = label(title, 'ed-head');
			lbl.x = 10; lbl.y = 4;
			head.addComponent(abs(lbl));
			box.addComponent(head);
		}
		return box;
	}

	public static function scrollView(width:Float, height:Float):ScrollView
	{
		var s:ScrollView = new ScrollView();
		s.addClass('ed-scroll');
		s.width = width;
		s.height = height;
		s.autoHideScrolls = false;
		s.scrollMode = ScrollMode.INERTIAL;
		// Editor lists are strictly vertical: never allow horizontal dragging or
		// Shift+wheel to shift the list contents sideways.
		s.horizontalScrollPolicy = ScrollPolicy.NEVER;
		return s;
	}

	public static function separator(width:Float):Box
	{
		var b:Box = new Box();
		b.addClass('ed-sep');
		b.width = width;
		b.height = 1;
		return b;
	}
}
