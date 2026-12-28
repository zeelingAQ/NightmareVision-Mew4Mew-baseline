import funkin.utils.WindowUtil;
import flixel.system.scaleModes.PixelPerfectScaleMode;
import funkin.backend.FunkinRatioScaleMode;
import flixel.math.FlxAngle;

var enabled:Bool = false;
var e = 0;
// 手机线自己的计时器（秒）：只在本曲播放时累加，用来替代 modManager 的步进
var mobT:Float = 0;

// 手机线开关：安卓/iOS 上窗口几何交给引擎的「假窗口」，脚本一律不碰原生窗口。
// 桌面线保持原样（就是模组作者写的那套）。
var isMobilePlatform:Bool = WindowUtil.isMobile;

if (ClientPrefs.windowEffects && !isMobilePlatform){
	WindowUtil.resetWindow();
	enabled = true;
}
// 手机线：假窗口是移植的核心演出，不能被 Options 里那个「窗口抖动」开关关掉。
// 关掉之后这段 onUpdate 整个不执行，尺寸/位置一次都不上报，引擎只能按满屏算。
// 手机线：suki 这首走满屏，脚本不接管窗口几何（其余演出代码一行未动）
if (isMobilePlatform) enabled = false;

//essentials: Self explanatory (W: Width & H: Height), using MaxWinX & MaxWinY will make the window go off screen. 
var MaxWinX:Int = WindowUtil.get_monitorResolutionWidth();
var MaxWinY:Int = WindowUtil.get_monitorResolutionHeight();
var DefaultWinX:Int = WindowUtil.get_windowX() * 1.33;
var DefaultWinY:Int = WindowUtil.get_windowY();
var DefaultWinW:Int = WindowUtil.get_windowWidth()/1.33;
var DefaultWinH:Int = WindowUtil.get_windowHeight();
// 手机线：桌面原版的窗口是 1277x720 / 1920x1080 = 高占屏 66.7%、16:9、居中。
// 原来的 get_windowHeight() 在手机上传的是屏幕短边（= 满屏高），照它算窗口只会左右缩到 0.8，
// 看着就是「没缩小」。这里直接按短边 2/3 折算出等效窗口，比例和桌面完全一致。
if (WindowUtil.isMobile){
	var _short:Int = Std.int(Math.min(MaxWinX, MaxWinY));
	DefaultWinH = Std.int(_short * 0.667);
	DefaultWinW = Std.int(DefaultWinH * 16 / 9);
	if (DefaultWinW > MaxWinX){
		DefaultWinW = MaxWinX;
		DefaultWinH = Std.int(DefaultWinW * 9 / 16);
	}
	DefaultWinX = Std.int((MaxWinX - DefaultWinW) * 0.5);
	DefaultWinY = Std.int((MaxWinY - DefaultWinH) * 0.5);
}
//essentials part 2: Used for tracking Window pos and size
var CurWindowX:Int = DefaultWinX;
var CurWindowY:Int = DefaultWinY;
var CurWindowH:Int = DefaultWinH;
var CurWindowW:Int = DefaultWinW;
var CurWindowAlpha:Float = 1;
// 手机线：原版那些位移是 modManager 上的 FlxTween 做的，实测送不到脚本，
// 所以自己维护一组「目标值」，每帧缓动跟随，等效替代 FlxTween。
var targX:Int = DefaultWinX;
var targY:Int = DefaultWinY;
var targW:Int = DefaultWinW;
var targH:Int = DefaultWinH;
var targA:Float = 1;

//controls the strenghts of the effects (the lower "CircleStrength" & "InfiniteStrength" are the bigger the strength)
var CircleSpeed = 1;
var InfiniteSpeed = 2.5;
var WaterfallSpeed = 10;
var SwipeSpeed = 5;
var HoverSpeed = 1;
var CircleStrength = 0.01;
var HoverStrength = 0.025;
var InfiniteStrength = 0.01;


function onUpdatePost(){
	if (isMobilePlatform) return;
	if (ClientPrefs.windowEffects){
		if (FlxG.stage.window.fullscreen){
			FlxG.stage.window.fullscreen = false;
		}

		if (WindowUtil.get_maximized()){
			WindowUtil.set_maximized(false);
		}
	}
}



function onLoad() {
	holdSubdivisions = ClientPrefs.lowQuality ? 1 : 4;
	if (ClientPrefs.windowEffects && !isMobilePlatform){
		FlxG.stage.window.fullscreen = false;
	}
}

function onCreatePost() {
	// 手机线：满屏且不留边。引擎默认 FunkinRatioScaleMode 保比例，20:9 屏上跑 16:9 画面
	// 左右会留两条黑边；这里置 fillScreen 让画面铺满屏幕（超出部分裁掉）。
	// 离开本曲时 onDestroy/onEndSong 会 new 一个默认 scaleMode，自动恢复。
	if (isMobilePlatform){
		var sm = FlxG.scaleMode;
		if (Std.isOfType(sm, FunkinRatioScaleMode)) cast(sm, FunkinRatioScaleMode).fillScreen = true;
	}
	if (ClientPrefs.windowEffects){
		windowModchart();
		if (isMobilePlatform){
			// 手机线：开局就是缩小后的窗口，不等 16 拍那个 WindowReset。
			// 桌面线这里给的是满屏，靠 queueFuncOnce(16) 的 WindowReset 缩回去；
			// 但 queueFunc 在这条移植链上不一定送达脚本，一旦没送达就整首歌满屏
			// —— v40 到 v45 一直就是这个现象。
			CurWindowX = DefaultWinX;
			CurWindowY = DefaultWinY;
			CurWindowW = DefaultWinW;
			CurWindowH = DefaultWinH;
			targX = DefaultWinX;
			targY = DefaultWinY;
			targW = DefaultWinW;
			targH = DefaultWinH;
			targA = 1;
		} else {
			CurWindowX = 0;
			CurWindowY = 0;
			CurWindowW = MaxWinX;
			CurWindowH = MaxWinY;
		}
		if (!isMobilePlatform) FlxG.scaleMode = new PixelPerfectScaleMode();
	}
}


function windowModchart()	
{
	modManager.queueFuncOnce(16, ()->{
		WindowReset(crotchet/500, true, true, true, true, true, true, FlxEase.cubeOut);
	});

	for (i in[48, 80, 112, 144, 176, 208, 240]){
		modManager.queueFuncOnce(i, ()->{
			CurWindowX = CurWindowX + 100;
			WindowReset(crotchet/250, true, false, false, false, false, false, FlxEase.quartOut);
		});
	}

	for (i in[32, 64, 96, 128, 160, 192, 224, 256]){
		modManager.queueFuncOnce(i, ()->{
			CurWindowX = CurWindowX - 100;
			WindowReset(crotchet/250, true, false, false, false, false, false, FlxEase.quartOut);
		});
	}

	modManager.queueFuncOnce(104, ()->{
		FlxTween.num(DefaultWinY, MaxWinY, crotchet/500, {ease: FlxEase.expoIn, onUpdate: (t)->{
			updateWinY(t.value);
		}});
	});

	modManager.queueFuncOnce(112, ()->{
		FlxTween.num(-MaxWinY, DefaultWinY, crotchet/500, {ease: FlxEase.expoOut, onUpdate: (t)->{
			updateWinY(t.value);
		}});
	});

	modManager.queueFunc(272, 528, (event, step) -> {
		e += FlxG.elapsed;
		windowCircle(false);
	});

	modManager.queueFuncOnce(272, ()->{
		FlxTween.num(0.025, CircleStrength, crotchet/1000, {ease: FlxEase.quartOut, onUpdate: (t)->{
			CircleStrength = t.value;
		}});
	});

	modManager.queueFuncOnce(400, ()->{
		FlxTween.num(CircleStrength * 2, CircleStrength, crotchet/1000, {ease: FlxEase.cubeOut, onUpdate: (t)->{
			CircleStrength = t.value;
		}});
	});

	modManager.queueFuncOnce(528, ()->{
		WindowFullscreen(0.00001, true, true, true, true, true, true, FlxEase.linear);
	});

	modManager.queueFuncOnce(544, ()->{
		WindowReset(0.0001, false, true, true, true, false, false, FlxEase.quartOut);
		FlxTween.num(-MaxWinX, DefaultWinX, crotchet/250, {ease: FlxEase.expoOut, onUpdate: (t)->{
			updateWinX(t.value);
		}});
	});

	modManager.queueFunc(544, 800, (event, step) -> {
		e += FlxG.elapsed;
		windowHover(true);
	});
	
	for (i in[576, 600, 624, 656]){
		modManager.queueFuncOnce(i, ()->{
			FlxTween.num(CurWindowX, DefaultWinX + 100, crotchet/1000, {ease: FlxEase.quartOut, onUpdate: (t)->{
				updateWinX(t.value);
			}});
		});
	}

	for (i in[560, 592, 608, 640]){
		modManager.queueFuncOnce(i, ()->{
			FlxTween.num(CurWindowX, DefaultWinX - 100, crotchet/1000, {ease: FlxEase.quartOut, onUpdate: (t)->{
				updateWinX(t.value);
			}});
		});
	}

	modManager.queueFuncOnce(664, ()->{
		FlxTween.num(DefaultWinX + 100, MaxWinX, crotchet/500, {ease: FlxEase.expoIn, onUpdate: (t)->{
			updateWinX(t.value);
		}});
	});

	modManager.queueFuncOnce(672, ()->{
		FlxTween.num(-MaxWinX, DefaultWinX, crotchet/250, {ease: FlxEase.expoOut, onUpdate: (t)->{
			updateWinX(t.value);
		}});
	});

	modManager.queueFuncOnce(800, ()->{
		setWindowAlpha(0.0001, 0);
	});

	// modManager.queueFuncOnce(824, ()->{
	// 	setWindowAlpha(crotchet/1250, 0.5);
	// });

	// modManager.queueFuncOnce(830, ()->{
	// 	setWindowAlpha(0.0001, 0);
	// });

	modManager.queueFuncOnce(832, ()->{
		setWindowAlpha(crotchet/1000, 1);
	});

	modManager.queueFunc(832, 1088, (event, step) -> {
		e += FlxG.elapsed;
		windowInfinite(true, false);
	});

	modManager.queueFuncOnce(1088, ()->{
		WindowReset(crotchet/500, true, true, true, true, false, false, FlxEase.quartOut);
	});

	modManager.queueFuncOnce(1336, ()->{
		FlxTween.num(DefaultWinY, MaxWinY, crotchet/500, {ease: FlxEase.expoIn, onUpdate: (t)->{
			updateWinY(t.value);
		}});
	});

	modManager.queueFuncOnce(1344, ()->{
		FlxTween.num(-MaxWinX, DefaultWinX, crotchet/250, {ease: FlxEase.expoOut, onUpdate: (t)->{
			updateWinX(t.value);
		}});

		CurWindowY = DefaultWinY;
	});
}






function windowCircle(strumEffect:Bool){
	CurWindowY = (Math.sin(e*-CircleSpeed)/CircleStrength) + DefaultWinY;
	CurWindowX = (Math.cos(e*CircleSpeed)/CircleStrength) + DefaultWinX;
	if(strumEffect){
		modManager.setValue("transformX", (Math.cos(e*CircleSpeed)/-CircleStrength), 0);
		modManager.setValue("transformY", (Math.sin(e*CircleSpeed)/CircleStrength), 0);
	}
}

function windowHover(strumEffect:Bool){
	CurWindowY = (Math.sin(e*-HoverSpeed)/HoverStrength) + DefaultWinY;
	if(strumEffect){
		modManager.setValue("transformY", (Math.sin(e*HoverSpeed)/HoverStrength), 0);
	}
}

function windowInfinite(strumEffect:Bool, strumRot:Bool){
	CurWindowY = (Math.sin(e*-InfiniteSpeed/2)/InfiniteStrength) + DefaultWinY;
	CurWindowX = (Math.sin(e*InfiniteSpeed)/InfiniteStrength) + DefaultWinX;
	if(strumEffect){
		modManager.setValue("transformX", (Math.sin(e*InfiniteSpeed)/-InfiniteStrength), -1);
		modManager.setValue("transformY", (Math.sin(e*InfiniteSpeed/2)/InfiniteStrength), -1);
	}

	if(strumRot){
		modManager.setValue("localrotateZ", (Math.sin(e*-InfiniteSpeed)/4), -1);
		modManager.setValue("localrotateY", (Math.sin(e*InfiniteSpeed)/4), -1);

		//modManager.setValue("localrotateZ", (e * 1) * -1.5, -1);
		//modManager.setValue("localrotateY", (e * 1) * 1.5, -1);
	}
}

function windowWaterfall(){
	WaterfallSpeed += 0.1;
	if (CurWindowY == MaxWinY){
		CurWindowY = -MaxWinY/2;
	}

	CurWindowY += WaterfallSpeed;
}

function windowSwipe(){

	if (CurWindowX == MaxWinX){
		CurWindowX = -MaxWinX/2;
	}

	CurWindowX += SwipeSpeed;
}


function WindowReset(durationR:Float,resetX:Bool,resetY:Bool,resetW:Bool,resetH:Bool,resetHUDx:Bool,resetHUDy:Bool, resetEase:FlxEase){
	if (resetX){
		FlxTween.num(CurWindowX, DefaultWinX, durationR, {ease: resetEase}, updateWinX);
	}

	if (resetY){
		FlxTween.num(CurWindowY, DefaultWinY, durationR, {ease: resetEase}, updateWinY);
	}

	if (resetW){
		FlxTween.num(CurWindowW, DefaultWinW, durationR, {ease: resetEase}, updateWidth);
	}

	if (resetH){
		FlxTween.num(CurWindowH, DefaultWinH, durationR, {ease: resetEase}, updateHeight);
	}

	if (resetHUDx){
		FlxTween.tween(camHUD, {x: 0}, durationR, {ease: resetEase});
	}

	if (resetHUDy){
		FlxTween.tween(camHUD, {y: 0}, durationR, {ease: resetEase});
	}
}



function WindowFullscreen(durationF:Float,resetX:Bool,resetY:Bool,resetW:Bool,resetH:Bool,resetHUDx:Bool,resetHUDy:Bool, resetEase:FlxEase){
	if (resetX){
		FlxTween.num(CurWindowX, 0, durationF, {ease: resetEase}, updateWinX);
	}

	if (resetY){
		FlxTween.num(CurWindowY, 0, durationF, {ease: resetEase}, updateWinY);
	}

	if (resetW){
		FlxTween.num(CurWindowW, MaxWinX, durationF, {ease: resetEase}, updateWidth);
	}

	if (resetH){
		FlxTween.num(CurWindowH, MaxWinY, durationF, {ease: resetEase}, updateHeight);
	}

	if (resetHUDx){
		FlxTween.tween(camHUD, {x: 0}, durationF, {ease: resetEase});
	}

	if (resetHUDy){
		FlxTween.tween(camHUD, {y: 0}, durationF, {ease: resetEase});
	}
}


function setWindowAlpha(durationA:Float, targetAlpha:Float){
	FlxTween.num(CurWindowAlpha, targetAlpha, durationA, {ease: FlxEase.linear}, updateWinAlpha);
}

//sum bullshit
function updateHeight(value:Int){
	CurWindowH = Std.int(Std.int(value));
}

function updateWidth(value:Int){
	CurWindowW = Std.int(Std.int(value));
}

function updateWinX(value:Int){
	CurWindowX = Std.int(Std.int(value));
}

function updateWinY(value:Int){
	CurWindowY = Std.int(Std.int(value));
}

function updateWinAlpha(value:Float){
	CurWindowAlpha = value;
}

function onUpdate(elapsed){
	if(enabled){
		if (isMobilePlatform){
			// 先把「想要多大、放哪」报给引擎，原生窗口一次都不动。
			// 顺序很重要：这一步必须排在最前。位移驱动要用一些只在特定作用域里可用的变量，
			// 万一那一步报错，也要保证尺寸/位置已经交出去了 —— 否则引擎收不到尺寸就按满屏算，
			// 整首歌会变成「不缩小」。上一版就是这样变成全屏的。
			WindowUtil.setWindowSize(CurWindowW, CurWindowH);
			WindowUtil.setWindowPosition(CurWindowX, CurWindowY);
			WindowUtil.set_opacity(CurWindowAlpha);

			// 位移驱动：原版靠 modManager 上的 FlxTween / queueFunc 推窗口轨迹，
			// 这些事件在本移植里送不到脚本，所以窗口只缩不动（「没有运动轨迹」）。
			// 这里在 onUpdate 里自己走一遍时间轴：目标值 + 每帧缓动，等效替代 FlxTween。
			mobT += elapsed;
			var stepDur:Float = 60.0 / 177.0 / 4.0; // suki bpm=177，一步 = 84.75ms
			var st:Float = mobT / stepDur;
			var k:Float = 1 - Math.exp(-elapsed * 9.0);
			CurWindowX = Std.int(CurWindowX + (targX - CurWindowX) * k);
			CurWindowY = Std.int(CurWindowY + (targY - CurWindowY) * k);
			CurWindowW = Std.int(CurWindowW + (targW - CurWindowW) * k);
			CurWindowH = Std.int(CurWindowH + (targH - CurWindowH) * k);
			CurWindowAlpha += (targA - CurWindowAlpha) * k;

			// 48/80/112/144/176/208/240 拍：窗口一级级往右让 100（原版 queueFuncOnce + WindowReset）
			var bumps:Array<Int> = [48, 80, 112, 144, 176, 208, 240];
			for (bi in 0...bumps.length)
				if (st >= bumps[bi] - 0.5) targX = DefaultWinX + 100 * (bi + 1);

			// 544 拍：窗口从屏幕左边外面滑回来（原版 FlxTween.num(-MaxWinX, DefaultWinX)）
			if (st >= 543.0 && st < 544.0) CurWindowX = -MaxWinX;
			if (st >= 544.0) targX = DefaultWinX;

			// 800 拍淡出到几乎全透明，832 拍淡回来
			if (st >= 800.0) targA = 0.0001;
			if (st >= 832.0) targA = 1;

			// 1088 拍收尾，窗口回到默认位置
			if (st >= 1088.0)
			{
				targX = DefaultWinX; targY = DefaultWinY;
				targW = DefaultWinW; targH = DefaultWinH; targA = 1;
			}

			// 三段持续漂移（原版 windowCircle / windowHover / windowInfinite）
			if (st >= 272 && st <= 528) { e += elapsed; windowCircle(false); }
			else if (st >= 560 && st <= 800) { e += elapsed; windowHover(true); }
			else if (st >= 832 && st <= 1088) { e += elapsed; windowInfinite(true, false); }
		} else {
			// 桌面线：原样
			FlxG.stage.window.height = CurWindowH;
			FlxG.stage.window.width = CurWindowW;
			WindowUtil.set_opacity(CurWindowAlpha);
			WindowUtil.setWindowPosition(CurWindowX, CurWindowY);
		}
	}
}


function onDestroy(){

	enabled = false;
	FlxG.scaleMode = new FunkinRatioScaleMode();
	if (ClientPrefs.windowEffects){
		WindowUtil.resetWindow();
		WindowUtil.set_opacity(1);
	}
}

function onEndSong(){
	FlxG.scaleMode = new FunkinRatioScaleMode();
}