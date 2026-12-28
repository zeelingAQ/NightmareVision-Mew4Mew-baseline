package funkin.utils;

#if (android || ios)
import flixel.FlxCamera;
import flixel.FlxG;
import funkin.states.PlayState;
import openfl.Lib;
import openfl.events.Event;

/**
 * 手机版「假窗口」。
 *
 * 桌面端模组会用 `songs/suki/window.hx` 真去改操作系统窗口的位置/大小/透明度，
 * 手机上没有可移动窗口，于是这里把**游戏内容**当成一个窗口来缩放：
 * 缩放 + 平移 + 透明度，四周露出纯黑（模拟桌面）。
 *
 * 关键：「窗口」必须落在**相机**上，不能落在 `FlxG.game` 这个 sprite 上。
 * 把整帧画成一个 sprite 再让 GPU 采样，缩放后采样坐标越过贴图边界会被 repeat 环绕，
 * 表现就是等距小格平铺；它自己又不负责清屏，所以还会露出上一帧的残影。
 * 改相机则由引擎在自己的渲染管线里按视口重画，两种现象都不会出现。
 *
 * 数据来源：脚本直接写 `FlxG.stage.window.width/height/x/y`，这些值在 lime 侧
 * 是纯 Haxe 字段（安卓后端不会真的改窗口），所以能原样读到；透明度因为 lime 走
 * 后端 getter 读不回来，改由 `WindowUtil.set_opacity` 记到 `FakeWindow.alpha`。
 */
class FakeWindow
{
	/** 假窗口透明度，由 WindowUtil.set_opacity 写入。作用在内容相机和 HUD 相机上。 */
	public static var alpha:Float = 1;

	/** 是否已挂上每帧刷新。 */
	public static var inited(default, null):Bool = false;

	/** 垫在相机链最前面的全屏黑底相机：画面缩小后露出的是它，而不是上一帧的残留。 */
	static var bgCam:FlxCamera;

	/** 被我们接管的相机 → 它原本的 zoom，还原时用。 */
	static var origZoom:Map<FlxCamera, Float> = new Map();
	/** 被我们接管的相机 → 它原本的 x/y，还原时用。 */
	static var origPos:Map<FlxCamera, Array<Float>> = new Map();

	/** 每帧在 scroll 上加过多少，用来先减掉再重加，避免相机没被 follow 重置时偏移累积。 */
	static var shiftX:Map<FlxCamera, Float> = new Map();
	static var shiftY:Map<FlxCamera, Float> = new Map();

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

		// 必须挂在 state 更新之后、渲染之前：camGame 的 scroll 每帧会被 follow 重算，
		// 挂在 ENTER_FRAME 上有可能被它覆盖掉，画面就会缩在左上角而不居中。
		var hooked:Bool = false;
		try
		{
			FlxG.signals.postUpdate.add(apply);
			hooked = true;
		}
		catch (e:Dynamic) {}

		if (!hooked) Lib.current.stage.addEventListener(Event.ENTER_FRAME, _ -> apply());
	}

	/** 还原成铺满屏幕（等价于桌面端重新居中回到初始大小）。 */
	public static function reset():Void
	{
		alpha = 1;
		lastW = -1;
		lastH = -1;
		lastX = 0;
		lastY = 0;

		final win = FlxG.stage.window;
		final bounds = win.display.bounds;
		@:privateAccess
		{
			win.__width = Std.int(bounds.width);
			win.__height = Std.int(bounds.height);
			win.__x = 0;
			win.__y = 0;
		}
		backW = bounds.width;
		backH = bounds.height;

		restoreCams();
	}

	/** 把「想要的窗口几何」投射到相机上。 */
	public static function apply():Void
	{
		final game = FlxG.game;
		final stage = Lib.current.stage;
		if (game == null || stage == null) return;

		// 这一层不再承担缩放：sprite 变换会让 GPU 越界采样出现平铺。统一压回原状。
		game.scaleX = 1;
		game.scaleY = 1;
		game.x = 0;
		game.y = 0;
		game.alpha = 1;

		final win = FlxG.stage.window;
		final bounds = win.display.bounds;
		final dispW = bounds.width > 0 ? bounds.width : stage.stageWidth;
		final dispH = bounds.height > 0 ? bounds.height : stage.stageHeight;
		if (dispW <= 0 || dispH <= 0) return;

		// 先接住脚本意图，再立刻把「真窗口」压回满屏。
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

			// 压回满屏（纯字段赋值，不走 lime 后端，不会触发重布局、不会二次缩放）
			if (win.__width != Std.int(dispW)) win.__width = Std.int(dispW);
			if (win.__height != Std.int(dispH)) win.__height = Std.int(dispH);
			if (win.__x != 0) win.__x = 0;
			if (win.__y != 0) win.__y = 0;
			backW = dispW;
			backH = dispH;
		}

		final winW = lastW > 0 ? lastW : dispW;
		final winH = lastH > 0 ? lastH : dispH;

		// 单一等比系数：画面比例始终跟着屏幕走，不会二次缩放。
		var s = Math.min(winW / dispW, winH / dispH);
		if (s > 1) s = 1;
		if (s <= 0) s = 1;

		// 脚本给的 x/y 是「窗口左上角」，换算成相对居中的位移量。
		// 这样即使 s 与实际窗口尺寸略有出入，画面也始终居中，不会贴左上。
		final kx = FlxG.width / dispW;
		final ky = FlxG.height / dispH;
		final offX = (lastX - (dispW - winW) * 0.5) * kx;
		final offY = (lastY - (dispH - winH) * 0.5) * ky;

		applyToCams(s, offX, offY, alpha);
	}

	static function applyToCams(s:Float, offX:Float, offY:Float, a:Float):Void
	{
		final ps = PlayState.instance;
		if (ps == null)
		{
			restoreCams();
			return;
		}

		ensureBgCam();

		scaleCam(ps.camGame, s, offX, offY);
		scaleCam(ps.camHUD, s, offX, offY);

		// camOther 与 virtualPadCam 一律不动：
		// camOther 挂黑幕/调试/过场，virtualPadCam 一缩按键就变小、触控区还对不上。
		final al = a < 0 ? 0 : (a > 1 ? 1 : a);
		ps.camGame.alpha = al;
		ps.camHUD.alpha = al;
	}

	static function scaleCam(cam:FlxCamera, s:Float, offX:Float, offY:Float):Void
	{
		if (cam == null) return;
		if (!origZoom.exists(cam))
		{
			origZoom.set(cam, cam.zoom);
			origPos.set(cam, [cam.x, cam.y, cam.width, cam.height]);
			shiftX.set(cam, 0);
			shiftY.set(cam, 0);
		}

		// cam.width/height 不能动：那是相机的画布尺寸，改字段不会重建画布，改完直接黑屏。
		// 所以只改 zoom（内容变小），再用 scroll 把世界中心挪到屏幕中心。
		final z = origZoom.get(cam) * s;

		// 先把上一帧自己加的偏移减掉：被 follow 的相机每帧会被重置，
		// 不被 follow 的（如 camHUD）没人重置，不减就逐帧累积成飞出去。
		cam.scroll.x -= shiftX.get(cam);
		cam.scroll.y -= shiftY.get(cam);

		cam.zoom = z;

		// 世界点 W/2 要落在屏幕 W/2：screenX = (worldX - scroll.x) * zoom + cam.x
		// → scroll.x = W/2 - (cam.width/2) / zoom；脚本给的位移按 zoom 折算成世界单位。
		final nx = FlxG.width * 0.5 - (cam.width * 0.5) / z - offX / z;
		final ny = FlxG.height * 0.5 - (cam.height * 0.5) / z - offY / z;

		cam.scroll.x += nx;
		cam.scroll.y += ny;
		shiftX.set(cam, nx);
		shiftY.set(cam, ny);
	}

	/** 一个铺满屏幕、纯黑、不透明的相机，插在相机链最前面垫底。 */
	static function ensureBgCam():Void
	{
		if (bgCam == null)
		{
			bgCam = new FlxCamera();
			bgCam.bgColor = 0xFF000000;
			bgCam.alpha = 1;
			bgCam.zoom = 1;
			bgCam.x = 0;
			bgCam.y = 0;
		}
		bgCam.width = FlxG.width;
		bgCam.height = FlxG.height;

		// 进歌时 PlayState 会 FlxG.cameras.reset(camGame) 把整条链清空，
		// 所以每帧都要确认它还在、而且在第 0 位（先画 = 垫在最底下）。
		final i = FlxG.cameras.list.indexOf(bgCam);
		if (i != 0)
		{
			if (i > 0) FlxG.cameras.list.remove(bgCam);
			else FlxG.cameras.add(bgCam, false);
			FlxG.cameras.list.remove(bgCam);
			FlxG.cameras.list.insert(0, bgCam);
		}
	}

	/** 把所有被接管的相机还原成原样，并撤掉黑底相机。 */
	static function restoreCams():Void
	{
		for (cam in origZoom.keys())
		{
			if (cam == null) continue;
			cam.scroll.x -= shiftX.exists(cam) ? shiftX.get(cam) : 0;
			cam.scroll.y -= shiftY.exists(cam) ? shiftY.get(cam) : 0;
			cam.zoom = origZoom.get(cam);
			final p = origPos.get(cam);
			if (p != null)
			{
				cam.x = p[0];
				cam.y = p[1];
				cam.width = Std.int(p[2]);
				cam.height = Std.int(p[3]);
			}
			cam.alpha = 1;
		}
		origZoom.clear();
		origPos.clear();
		shiftX.clear();
		shiftY.clear();

		if (bgCam != null)
		{
			FlxG.cameras.remove(bgCam);
			bgCam = null;
		}
	}
}
#end
