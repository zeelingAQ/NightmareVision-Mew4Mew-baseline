package funkin.utils;

#if (android || ios)
import flixel.FlxG;
import openfl.Lib;
import openfl.display.Sprite;
import openfl.events.Event;

/**
 * 手机版「假窗口」。
 *
 * 桌面端模组会用 `songs/suki/window.hx` 真去改操作系统窗口的位置/大小/透明度，
 * 手机上没有可移动窗口，于是这里把**整个游戏画面**当成一个窗口来变换：
 * 缩放 + 平移 + 透明度，四周露出黑色底（模拟桌面），观感与桌面一致。
 *
 * 数据来源：脚本直接写 `FlxG.stage.window.width/height/x/y`，这些值在 lime 侧
 * 是纯 Haxe 字段（安卓后端不会真的改窗口），所以能原样读到；透明度因为 lime 走
 * 后端 getter 读不回来，改由 `WindowUtil.set_opacity` 记到 `FakeWindow.alpha`。
 */
class FakeWindow
{
	/** 假窗口透明度，由 WindowUtil.set_opacity 写入。 */
	public static var alpha:Float = 1;

	/** 是否已挂上每帧刷新。 */
	public static var inited(default, null):Bool = false;

	/** 铺满屏幕的纯黑背板，垫在游戏画面下面；画面缩小后露出的就是它。 */
	static var bg:Sprite;

	/** 是否已把黑底挂到 game 的父容器、并让父容器底色变黑（只做一次）。 */
	static var parentFixed:Bool = false;

	/**
	 * 最近一次「脚本想要」的窗口几何。
	 *
	 * 真窗口的 __width/__height/__x/__y 每帧都会被压回满屏，所以不能每帧直接读字段当意图：
	 * 脚本在同一帧里连着调 setWindowSize 然后 setWindowPosition，第二次 apply 读到的
	 * 已经是压回后的满屏值，会立刻把缩放覆盖回满屏——表现就是「有位移、但不缩小」。
	 */
	static var lastW:Float = -1;
	static var lastH:Float = -1;
	static var lastX:Float = 0;
	static var lastY:Float = 0;

	/** 上次压回满屏时写进字段的值，用来区分「脚本写的新值」与「我们自己压回的值」。 */
	static var backW:Float = -1;
	static var backH:Float = -1;

	public static function init():Void
	{
		if (inited) return;
		inited = true;
		if (Lib.current == null || Lib.current.stage == null) return;
		// 画面缩小后露出的底色必须是纯黑（桌面观感），否则会读到窗口默认底色，看着就是一圈「灰边」。
		try {
			var w:Dynamic = Lib.current.stage.window;
			w.backgroundColor = 0xFF000000;
		} catch (e:Dynamic) {}

		// 真正的黑底：垫一层纯黑 Sprite 在游戏画面底下。
		// 只设窗口底色在安卓上不可靠（走到的是 lime 的默认清屏色），露出来的就是那种 (#1b1a1f) 深灰。
		if (bg == null){
			bg = new Sprite();
			bg.graphics.beginFill(0xFF000000);
			bg.graphics.drawRect(0, 0, 1, 1);
			bg.graphics.endFill();
			// 底板不能吃触摸事件，否则整个游戏点不动
			bg.mouseEnabled = false;
			bg.mouseChildren = false;
			// 挂载统一放到 apply() 里做：必须和 FlxG.game 同一个父容器、并排在它下面。
		}

		Lib.current.stage.addEventListener(Event.ENTER_FRAME, _ -> apply());
	}

	/** 还原成铺满屏幕（等价于桌面端重新居中回到初始大小）。 */
	public static function reset():Void
	{
		alpha = 1;
		final win = FlxG.stage.window;
		final bounds = win.display.bounds;
		@:privateAccess
		{
			win.__width = Std.int(bounds.width);
			win.__height = Std.int(bounds.height);
			win.__x = 0;
			win.__y = 0;
		}
		lastW = bounds.width;
		lastH = bounds.height;
		lastX = 0;
		lastY = 0;
		apply();
	}

	/** 把「想要的窗口几何」投射到游戏画面上。 */
	public static function apply():Void
	{
		final game = FlxG.game;
		if (game == null) return;

		final win = FlxG.stage.window;
		final stage = Lib.current.stage;
		if (stage == null) return;

		final bounds = win.display.bounds;
		final dispW = bounds.width > 0 ? bounds.width : stage.stageWidth;
		final dispH = bounds.height > 0 ? bounds.height : stage.stageHeight;
		if (dispW <= 0 || dispH <= 0) return;

		// 先接住脚本意图，再立刻把「真窗口」压回满屏。
		// 顺序不能反：先读后写。脚本每帧都会把想要的大小写进来，我们读完就还原，
		// 这样真窗口始终是满屏 → 只有假窗口这一套缩放，不会两套叠加出现灰边。
		// 全程只碰 __width/__height/__x/__y 这些纯字段，不走 lime 后端 setter，所以不卡。
		@:privateAccess
		{
			final iw = win.__width;
			final ih = win.__height;
			final ix = win.__x;
			final iy = win.__y;

			// 只有「不等于我们自己压回的那个值」才算脚本写进来的新意图。
			// 尺寸和位置分开判：脚本的 setWindowSize / setWindowPosition 是两次独立调用。
			if (iw > 0 && (iw != backW || ih != backH))
			{
				lastW = iw;
				lastH = ih;
			}
			if (ix != 0 || iy != 0)
			{
				lastX = ix;
				lastY = iy;
			}

			// 压回满屏（纯字段赋值，不走 lime 后端，不会触发重布局）
			if (win.__width != Std.int(dispW)) win.__width = Std.int(dispW);
			if (win.__height != Std.int(dispH)) win.__height = Std.int(dispH);
			if (win.__x != 0) win.__x = 0;
			if (win.__y != 0) win.__y = 0;
			backW = dispW;
			backH = dispH;
		}

		// 首次：把黑底挂到 game 的父容器、并让它排在 game 之下。
		// 只 new 出来不加进显示树是看不见的（上一版就是这个错）。
		if (!parentFixed){
			var p = game.parent;
			if (p != null && Std.is(p, Sprite)){
				var sp:Sprite = cast p;
				sp.opaqueBackground = 0xFF000000;
				if (bg != null){
					if (bg.parent != sp) sp.addChildAt(bg, 0);
					else sp.setChildIndex(bg, 0);
				}
				parentFixed = true;
			}
		}

		// 还没有任何意图时按满屏算
		var w:Float = lastW > 0 ? lastW : dispW;
		var h:Float = lastH > 0 ? lastH : dispH;
		var wx:Float = lastX;
		var wy:Float = lastY;

		if (bg != null){
			bg.scaleX = dispW;
			bg.scaleY = dispH;
			bg.x = 0;
			bg.y = 0;
		}

		game.scaleX = w / dispW;
		game.scaleY = h / dispH;
		game.x = (wx / dispW) * stage.stageWidth;
		game.y = (wy / dispH) * stage.stageHeight;
		game.alpha = alpha < 0 ? 0 : (alpha > 1 ? 1 : alpha);
	}
}
#end
