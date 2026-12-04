//
//  DYPlusGlassTabBar.xm
//  一体式玻璃 UITabBar：保留抖音原有文字与拍摄图标，拍摄入口位于中间。
//  内容全部镜像自抖音自己的按钮：标题、顺序、拍摄图标、未读角标，抖音改什么这里跟着变。
//
//  两条不可回退的结论：
//
//  · 不能复活抖音自带的 AWEFakeTabBar。它与自建 UITabBar 的 appearance、platter 子树、
//    layer 属性完全一致，却只有自建的渲染出玻璃——它自创建起即隐藏，UIKit 从未为它建过
//    玻璃背景层，事后改可见性不会补建。
//
//  · 两块玻璃都做成抖音底栏的【子视图】。显隐、透明度、位置、生命周期由 UIKit 沿视图树
//    继承，无需任何同步代码，也就不会出现「抖音不布局就不更新」。驱动点放在抖音底栏自己的
//    layoutSubviews，冷启动首帧即可挂上。Clear 的前景对比度通过 UIKit 兼容桥交给合成器。
//

#import "Features/Glass/DYPlusGlassTabBar.h"
#import "Audio/UI/DYPlusAudioVisualizer.h"
#import "Features/Live/DYPlusLiveBottomAvoidance.h"
#import "Integration/Headers/DYPlusAwemeHeaders.h"
#import "Core/UI/DYPlusGlass.h"
#import "Core/UI/DYPlusTheme.h"
#import "Core/UI/DYPlusUIContext.h"
#import "Core/Utilities/DYPlusUtils.h"

#import <QuartzCore/QuartzCore.h>
#import <math.h>
#import <objc/message.h>
#import "Diagnostics/DYPlusUILog.h"
#import <objc/runtime.h>

// 依赖的抖音/UIKit 私有符号集中在此，抖音改名时只改这里。
static NSString *const kDYPlusBadgeContainerClass = @"AWENormalModeTabBarBadgeContainerView";
static NSString *const kDYPlusBadgeClass = @"DUXBadge";
static NSString *const kDYPlusPlatterClass = @"_UITabBarItemPlatterView";
static NSString *const kDYPlusPlusClickSelector = @"plusTabBarButtonDidClick:";
static NSString *const kDYPlusTabClickSelector = @"tabBarButtonDidTouchUpInside:gestureRecognizer:";

// 拍摄仍是动作，不参与 selectedIndex；中间用禁用的占位 item 给它留出独立点击区。
static const long long kDYPlusPlusButtonType = 2;
static const CGFloat kDYPlusTitleFontSize = 15.0;
static const NSInteger kDYPlusPlusItemKind = -1;
static const CGFloat kDYPlusPlusIconInset = 10.0;
// platter 还没建起来时的兜底几何（beta7 实测值），次帧即被真实值取代。
static const CGFloat kDYPlusPlatterFallbackHeight = 62.0;
static const CGFloat kDYPlusPlatterFallbackInset = 21.0;

#pragma mark - 状态

static UITabBar *gBar = nil;
static id gProxy = nil;
// 每个 item 对应的 tab 序号（validIndex）。与 items 同序等长。
static NSArray<NSNumber *> *gItemKinds = nil;
// 每个 item 对应的抖音按钮，转发点击与读取角标都用它。与 items 同序等长。
static NSArray *gItemButtons = nil;
// 上次构建 items 用的签名，变了才重建，避免每次布局都换 items。
static NSString *gSignature = nil;
// 最近一次见到的抖音底栏，供开关变化时立即生效。
static __weak AWENormalModeTabBar *gDouyinBar = nil;
// 已挂上深浅色监听的场景，避免重复注册。
static __weak UIWindowScene *gObservedScene = nil;

// 独立拍摄动作按钮及其内容，不叠加第二层玻璃。
static UIView *gPlusKey = nil;
static UIImageView *gPlusIcon = nil;
static UIButton *gPlusHit = nil;
// 抖音的拍摄按钮；被其他插件移除时为 nil，圆键随之隐藏。
static __weak UIView *gPlusButton = nil;
// 上次裁过的图标源图，按指针比对，变了才重裁。
static UIImage *gPlusSourceIcon = nil;

UITabBar *DYPlusGlassTabBarCurrent(void) {
    return gBar;
}

UIView *DYPlusGlassPlusKeyCurrent(void) {
    return gPlusKey;
}

// 每次布局由 DYYYGlassLayoutGlass 刷新。弱引用：UIKit 换掉 platter 时这里自动变 nil。
static __weak UIView *gPlatter = nil;

UIView *DYPlusGlassPlatterCurrent(void) {
    return gPlatter;
}

#pragma mark - 小工具

static id DYPlusGlassValue(id object, NSString *key) {
    if (!object || key.length == 0) return nil;
    @try {
        return [object valueForKey:key];
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

static NSString *DYPlusGlassButtonTitle(id button) {
    id inner = DYPlusGlassValue(button, @"innerView");
    NSString *text = DYPlusGlassValue(DYPlusGlassValue(inner, @"label"), @"text");
    if (text.length > 0) return text;

    NSString *current = DYPlusGlassValue(inner, @"currentTitleText");
    if (current.length > 0) return current;

    NSString *label = [button isKindOfClass:UIView.class] ? [(UIView *)button accessibilityLabel] : nil;
    return label.length > 0 ? label : nil;
}

static UITabBarController *DYPlusGlassControllerForView(UIView *view) {
    for (UIResponder *responder = view.nextResponder; responder; responder = responder.nextResponder) {
        if ([responder isKindOfClass:UITabBarController.class]) return (UITabBarController *)responder;
    }
    return nil;
}

#pragma mark - 开关

static BOOL DYPlusGlassTabBarEnabled(void) {
    return DYPlusGlassOSAvailable() && DYPlusPrefBool(DYPlusKeyGlassTabBar);
}

// 唯一材质恢复为原来用于深色媒体页的 Clear。系统没有公开的 Clear/Tinted 查询 API；
// 仅在 UIKit 的原生色调偏好可读时使用兼容桥，读不到时保留 Clear。
static CGFloat gGlassSystemTintAmount;
static BOOL gGlassSystemTintReadable;
static id gInstalledClearEffect;
static __weak UIView *gInstalledClearPlatter;
static CGFloat gInstalledSystemTint=-1;
static BOOL gInstalledAdaptiveForeground;
static BOOL gAdaptiveArgumentIsChar;
static BOOL DYPlusGlassInstallPlatterHook(UIView *platter);
static BOOL gPlatterSetterHookInstalled;
static char kForegroundBaseImage, kForegroundTintCache;
static NSUInteger gTabImageWrites;
static void DYPlusGlassSyncForegroundSamples(UIView *platter);
static void DYPlusGlassRemoveForegroundSamples(void);
static NSString *DYPlusGlassForegroundStatus(void);
static UIView *DYPlusGlassFindPlatter(UIView *root);

// 公开 Clear 不启用 Regular 的背景自适应。保留 Clear 的折射/透明度，只启用
// UIKit 原生 glass 对象的 adaptive 内容；不采集视频像素、不逐帧赋色、不增加玻璃层。
// 两个接口均为私有兼容入口，集中探测；缺失时仍保留 Clear 的亮色前景兜底。
@interface UIGlassEffect (DYPlusAdaptiveForegroundBridge)
- (id)glass;
@end

static BOOL DYPlusGlassAdaptiveForegroundAvailable(void) API_AVAILABLE(ios(26.0)) {
    static BOOL available;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        if (![UIGlassEffect instancesRespondToSelector:@selector(glass)]) return;
        id glass=DYPlusGlassValue([UIGlassEffect effectWithStyle:UIGlassEffectStyleClear],@"glass");
        NSMethodSignature *signature=[glass methodSignatureForSelector:NSSelectorFromString(@"setAdaptive:")];
        const char *argument=signature.numberOfArguments==3 ? [signature getArgumentTypeAtIndex:2] : "";
        gAdaptiveArgumentIsChar=strcmp(argument,@encode(signed char))==0;
        available=signature && signature.numberOfArguments==3 && strcmp(signature.methodReturnType,@encode(void))==0
            && (strcmp(argument,@encode(BOOL))==0 || gAdaptiveArgumentIsChar);
    });
    return available;
}

API_AVAILABLE(ios(26.0))
@interface DYPlusAdaptiveClearEffect : UIGlassEffect
@end

@implementation DYPlusAdaptiveClearEffect
- (id)glass {
    id glass=[super glass];
    SEL selector=NSSelectorFromString(@"setAdaptive:");
    // 旧 UIKit 的 ObjC BOOL 编码可为 c；分别使用实际 ABI，不把未知参数当 BOOL。
    if ([glass respondsToSelector:selector]) {
        if (gAdaptiveArgumentIsChar) ((void (*)(id,SEL,signed char))objc_msgSend)(glass,selector,1);
        else ((void (*)(id,SEL,BOOL))objc_msgSend)(glass,selector,YES);
    }
    return glass;
}
@end

static void DYPlusGlassReadSystemTint(void) {
    id value=CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR("UIViewGlassTintAmount"),CFSTR("com.apple.UIKit")));
    gGlassSystemTintReadable=[value isKindOfClass:NSNumber.class] && isfinite([value doubleValue]);
    gGlassSystemTintAmount=gGlassSystemTintReadable ? MIN(1,MAX(0,[value doubleValue])) : 0;
}

static UIGlassEffect *DYPlusGlassTabClearEffect(BOOL interactive) API_AVAILABLE(ios(26.0)) {
    UIGlassEffect *effect=DYPlusGlassAdaptiveForegroundAvailable()
        ? [DYPlusAdaptiveClearEffect effectWithStyle:UIGlassEffectStyleClear]
        : [UIGlassEffect effectWithStyle:UIGlassEffectStyleClear];
    effect.interactive=interactive;
    // 自适应内容不再需要固定白字的压暗底；压暗会降低灰色视频上黑字的对比。
    // 默认完全使用 Clear 原色；系统色调兼容采用中性灰，避免额外强制深色。
    effect.tintColor=DYPlusGlassAdaptiveForegroundAvailable()
        ? (gGlassSystemTintAmount>0 ? [UIColor colorWithWhite:0.5 alpha:0.30*gGlassSystemTintAmount] : nil)
        : [UIColor colorWithWhite:0 alpha:0.30+0.30*gGlassSystemTintAmount];
    return effect;
}

static id DYPlusGlassEffectForOwnedPlatter(UIView *platter,id effect) API_AVAILABLE(ios(26.0)) {
    if (!gBar || ![platter isDescendantOfView:gBar] || ![effect isKindOfClass:UIGlassEffect.class]
        || [effect isKindOfClass:DYPlusAdaptiveClearEffect.class]) return effect;
    // UIKit 后续重新生成的普通 Clear 不含插件的 adaptive 内容。
    // 在所属 platter 的原生写入点补齐，覆盖布局完成后的延迟材质更新。
    return DYPlusGlassTabClearEffect(((UIGlassEffect *)effect).interactive);
}

static BOOL DYPlusGlassApplyClearMaterial(UIView *platter) API_AVAILABLE(ios(26.0)) {
    if (!platter) return NO;
    DYPlusGlassInstallPlatterHook(platter);
    id current=DYPlusGlassValue(platter,@"glassEffect");
    if (![current isKindOfClass:UIGlassEffect.class]) return NO;
    // 原生 getter 每次都可能返回新的归一化 effect。比较值与 platter 所有权，避免
    // 每次宿主布局都重新提交玻璃、重启前景过渡；不按临时对象地址判断变化。
    if (platter==gInstalledClearPlatter && [current isEqual:gInstalledClearEffect]
        && fabs(gInstalledSystemTint-gGlassSystemTintAmount)<0.001) return NO;
    BOOL interactive=[current isKindOfClass:UIGlassEffect.class] ? ((UIGlassEffect *)current).interactive : YES;
    @try {
        UIGlassEffect *effect=DYPlusGlassTabClearEffect(interactive);
        [platter setValue:effect forKey:@"glassEffect"];
        gInstalledClearEffect=[platter valueForKey:@"glassEffect"];
        gInstalledClearPlatter=platter;
        // platter 会把 effect 归一化为 UIGlassEffect；已交付的 native glass 保留 adaptive。
        // 不通过 getter 返回对象的类名判断桥是否启用。
        gInstalledAdaptiveForeground=[effect isKindOfClass:DYPlusAdaptiveClearEffect.class];
        gInstalledSystemTint=gGlassSystemTintAmount;
        return YES;
    } @catch (__unused NSException *exception) { return NO; }
}

NSString *DYPlusGlassPlatterGlassStatus(void) {
    if (!gPlatter) return @"玻璃尚未建立";
    if (!gInstalledClearEffect || gPlatter!=gInstalledClearPlatter) return @"Clear 接口不可用，保持 UIKit 原生材质";
    NSString *foreground=DYPlusGlassForegroundStatus() ?: (gInstalledAdaptiveForeground
        ? (gPlatterSetterHookInstalled ? @"原生背景自适应前景 · 布局回写已保护" : @"原生背景自适应前景 · 回写接口不可用")
        : @"自适应接口不可用，亮色前景兜底");
    NSString *tone=gGlassSystemTintReadable ? @"UIKit 系统色调兼容" : @"系统色调偏好不可读，保持默认清透";
    return [NSString stringWithFormat:@"Clear · %@ · %@",foreground,tone];
}

#pragma mark - 深浅色

// Core Animation 在合成器内统计真实后景亮度；不截屏、不读取视频帧。
// 每个按钮使用隐藏的 capture-only layer，在实际字形两侧采样最终材质，避免文字颜色反馈。
@interface DYPlusTabForegroundSampler : NSObject <CALayerDelegate>
@property(nonatomic,weak) UITabBar *bar;
@property(nonatomic,weak) UITabBarItem *item;
@property(nonatomic,strong) CALayer *probe;
@property(nonatomic,strong) CALayer *secondProbe;
@property(nonatomic) CGFloat luma;
@property(nonatomic) CGFloat secondLuma;
@property(nonatomic) CGFloat tone;
@property(nonatomic) BOOL hasTone;
@property(nonatomic) BOOL lightText;
@property(nonatomic) BOOL protectedContent;
@property(nonatomic) BOOL secondProtected;
@property(nonatomic) BOOL pendingApply;
@property(nonatomic,weak) UIImageView *glyph;
@property(nonatomic) CFTimeInterval lastLog;
@property(nonatomic) CFTimeInterval candidateSince;
@property(nonatomic) BOOL candidateLight;
@property(nonatomic) CFTimeInterval lastPaint;
@property(nonatomic) NSUInteger sampleCount;
@property(nonatomic) NSUInteger paintCount;
- (void)applyLuma;
- (void)scheduleApply;
@end
static NSArray<DYPlusTabForegroundSampler *> *gForegroundSamples;

static NSString *DYPlusGlassForegroundStatus(void) {
    if (!gForegroundSamples.count) return nil;
    NSUInteger ready=0;
    for (DYPlusTabForegroundSampler *sample in gForegroundSamples) if (sample.hasTone && !sample.protectedContent && !sample.secondProtected) ready++;
    return [NSString stringWithFormat:@"原生后景亮度 · %lu/%lu 项已更新",(unsigned long)ready,(unsigned long)gForegroundSamples.count];
}

static BOOL DYPlusGlassLumaAvailable(void) {
    static BOOL available;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        Class cls=NSClassFromString(@"CABackdropLayer");
        if (!cls || ![cls isSubclassOfClass:CALayer.class]) return;
        for (NSString *name in @[@"setCaptureOnly:",@"setTracksLuma:",@"setTracksLumaWhileHidden:",@"setLumaUpdateRate:"]) {
            NSMethodSignature *signature=[cls instanceMethodSignatureForSelector:NSSelectorFromString(name)];
            if (signature.numberOfArguments!=3 || strcmp(signature.methodReturnType,@encode(void))) return;
            const char *argument=[signature getArgumentTypeAtIndex:2];
            BOOL valid=[name isEqualToString:@"setLumaUpdateRate:"] ? strcmp(argument,@encode(double))==0
                : (strcmp(argument,@encode(BOOL))==0 || strcmp(argument,@encode(signed char))==0);
            if (!valid) return;
        }
        available=YES;
    });
    return available;
}

static UIImageView *DYPlusGlassItemGlyph(UITabBarItem *item) {
    UIView *root=DYPlusGlassValue(item,@"view");
    if (![root isKindOfClass:UIView.class] || ![root isDescendantOfView:gBar]) return nil;
    NSMutableArray *pending=[NSMutableArray arrayWithObject:root];NSUInteger budget=40;
    while (pending.count && budget--) {
        UIView *view=pending.lastObject;[pending removeLastObject];
        if (view.hidden || view.alpha<0.01 || [NSStringFromClass(view.class) containsString:@"Badge"]) continue;
        if ([view isKindOfClass:UIImageView.class] && ((UIImageView *)view).image
            && view.bounds.size.width>=10 && view.bounds.size.height>=10) return (id)view;
        [pending addObjectsFromArray:view.subviews];
    }
    return nil;
}

static void DYPlusGlassPaintItem(UITabBarItem *item, CGFloat tone) {
    UIImage *base=objc_getAssociatedObject(item,&kForegroundBaseImage);
    if (!base) {base=item.image;objc_setAssociatedObject(item,&kForegroundBaseImage,base,OBJC_ASSOCIATION_RETAIN_NONATOMIC);}
    if (!base) return;
    NSUInteger activity=DYPlusUILogBeginActivity("tab.paint");
    @try {
        NSMutableDictionary *cache=objc_getAssociatedObject(item,&kForegroundTintCache);
        if (cache[@"source"]!=base) {cache=[@{@"source":base} mutableCopy];objc_setAssociatedObject(item,&kForegroundTintCache,cache,OBJC_ASSOCIATION_RETAIN_NONATOMIC);}
        UIImage *image=cache[@(tone)];
        if (!image) {
            CGFloat alpha=item.tag==kDYPlusPlusItemKind ? 0.65 : 1;
            image=[base imageWithTintColor:[UIColor colorWithWhite:tone alpha:alpha] renderingMode:UIImageRenderingModeAlwaysOriginal];
            cache[@(tone)]=image;
        }
        if (item.image==image && item.selectedImage==image) return;
        UIImageView *glyph=DYPlusGlassItemGlyph(item);
        item.image=image;item.selectedImage=image;gTabImageWrites++;
        if (glyph.window && !UIAccessibilityIsReduceMotionEnabled()) {
            CATransition *fade=[CATransition animation];fade.type=kCATransitionFade;fade.duration=0.18;
            fade.timingFunction=[CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
            [glyph.layer addAnimation:fade forKey:@"transition"];
        }
    } @finally {DYPlusUILogEndActivity(activity);}
}

static BOOL gContrastBatchPending;
static CFTimeInterval gContrastLastBatch;
static void DYPlusGlassQueueContrastBatch(void) {
    if (gContrastBatchPending || !NSThread.isMainThread) return;
    gContrastBatchPending=YES;
    // 同一时间窗合并两侧及全部按钮的回调，避免旧/新样本在几毫秒内交替着色。
    NSTimeInterval delay=MAX(0.05,0.125-(CACurrentMediaTime()-gContrastLastBatch));
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(NSEC_PER_SEC*delay)),dispatch_get_main_queue(),^{
        gContrastBatchPending=NO;gContrastLastBatch=CACurrentMediaTime();
        for (DYPlusTabForegroundSampler *sample in gForegroundSamples) {
            if (!sample.pendingApply) continue;
            sample.pendingApply=NO;
            if (sample.probe.delegate==sample) [sample applyLuma];
        }
    });
}

@implementation DYPlusTabForegroundSampler
- (void)scheduleApply {
    self.pendingApply=YES;DYPlusGlassQueueContrastBatch();
}
- (void)applyLuma {
    UITabBar *bar=self.bar;UITabBarItem *item=self.item;
    if (!bar.window || !item || ![bar.items containsObject:item] || self.protectedContent || self.secondProtected
        || (!isfinite(self.luma) && !isfinite(self.secondLuma))) return;
    for (UIView *view=bar;view;view=view.superview) if (view.hidden || view.alpha<0.01) return;
    CGFloat first=isfinite(self.luma)?self.luma:self.secondLuma;
    CGFloat second=isfinite(self.secondLuma)?self.secondLuma:first;
    CGFloat values[]={MIN(1,MAX(0,first)),MIN(1,MAX(0,second))};
    CGFloat white=CGFLOAT_MAX,black=CGFLOAT_MAX;
    for (NSUInteger i=0;i<2;i++) {
        CGFloat value=values[i],linear=value<=0.04045?value/12.92:pow((value+0.055)/1.055,2.4);
        white=MIN(white,1.05/(linear+0.05));black=MIN(black,(linear+0.05)/0.05);
    }
    BOOL wanted=white>black;
    // 亮暗混杂且两种颜色都不理想时保持当前方向，不用平均值频繁翻转。
    if (self.hasTone && MAX(white,black)<MIN(white,black)*1.15) wanted=self.lightText;
    CGFloat tone=wanted?0.96:0.06;CFTimeInterval now=CACurrentMediaTime();
    if (now-self.lastLog>2) {
        self.lastLog=now;
        DYPlusUILogEvent(@"tab_contrast",@{@"index":@([bar.items indexOfObject:item]),@"selected":@(bar.selectedItem==item),
            @"luma":@(self.luma),@"second":@(second),@"requested_tone":@(tone),@"tone":@(self.hasTone?self.tone:1),
            @"samples":@(self.sampleCount),@"paints":@(self.paintCount),@"total_image_writes":@(gTabImageWrites),@"probe":NSStringFromCGRect(self.probe.frame)});
    }
    if (self.hasTone && self.lightText==wanted) {self.candidateSince=0;return;}
    if (self.hasTone) {
        if (self.candidateSince<=0 || self.candidateLight!=wanted) {self.candidateSince=now;self.candidateLight=wanted;}
        CGFloat currentContrast=self.lightText?white:black;
        if (now-self.lastPaint<0.30 || (currentContrast>=2 && now-self.candidateSince<0.20)) {[self scheduleApply];return;}
    }
    self.hasTone=YES;self.lightText=wanted;self.tone=tone;self.lastPaint=now;self.paintCount++;self.candidateSince=0;
    DYPlusGlassPaintItem(item,tone);
}
- (void)backdropLayer:(CALayer *)layer didChangeLuma:(double)luma {
    if (layer!=self.probe && layer!=self.secondProbe) return;
    if (!NSThread.isMainThread) {__weak DYPlusTabForegroundSampler *weakSelf=self;dispatch_async(dispatch_get_main_queue(),^{[weakSelf backdropLayer:layer didChangeLuma:luma];});return;}
    self.sampleCount++;
    if (layer==self.probe) self.luma=luma;else self.secondLuma=luma;
    [self scheduleApply];
}
- (void)backdropLayer:(CALayer *)layer didSampleProtectedLuma:(BOOL)protectedContent {
    if (layer!=self.probe && layer!=self.secondProbe) return;
    if (!NSThread.isMainThread) {__weak DYPlusTabForegroundSampler *weakSelf=self;dispatch_async(dispatch_get_main_queue(),^{[weakSelf backdropLayer:layer didSampleProtectedLuma:protectedContent];});return;}
    if (layer==self.probe) self.protectedContent=protectedContent;else self.secondProtected=protectedContent;
    if (!protectedContent) [self scheduleApply];
}
@end

static void DYPlusGlassRemoveForegroundSamples(void) {
    for (DYPlusTabForegroundSampler *sample in gForegroundSamples) {
        sample.probe.delegate=nil;[sample.probe removeFromSuperlayer];
        sample.secondProbe.delegate=nil;[sample.secondProbe removeFromSuperlayer];
    }
    gForegroundSamples=nil;
}

static void DYPlusGlassSyncForegroundSamples(UIView *platter) {
    if (!platter || !gBar.items.count || !DYPlusGlassLumaAvailable()) return;
    BOOL rebuild=gForegroundSamples.count!=gBar.items.count;
    if (!rebuild) for (NSUInteger i=0;i<gBar.items.count;i++) if (gForegroundSamples[i].item!=gBar.items[i]) {rebuild=YES;break;}
    if (rebuild) {
        DYPlusGlassRemoveForegroundSamples();NSMutableArray *samples=[NSMutableArray array];
        for (UITabBarItem *item in gBar.items) {
            DYPlusTabForegroundSampler *sample=[DYPlusTabForegroundSampler new];sample.item=item;sample.bar=gBar;sample.luma=NAN;sample.secondLuma=NAN;
            sample.probe=[NSClassFromString(@"CABackdropLayer") layer];sample.secondProbe=[NSClassFromString(@"CABackdropLayer") layer];
            for (CALayer *probe in @[sample.probe,sample.secondProbe]) {
                probe.delegate=sample;[probe setValue:@YES forKey:@"captureOnly"];
                [probe setValue:@YES forKey:@"tracksLuma"];[probe setValue:@YES forKey:@"tracksLumaWhileHidden"];
                [probe setValue:@0.125 forKey:@"lumaUpdateRate"];probe.hidden=YES;
            }
            [samples addObject:sample];DYPlusGlassPaintItem(item,1);
        }
        gForegroundSamples=samples;
    }
    CGFloat slot=platter.bounds.size.width/gBar.items.count;
    for (NSUInteger i=0;i<gForegroundSamples.count;i++) {
        DYPlusTabForegroundSampler *sample=gForegroundSamples[i];
        UIImageView *glyph=DYPlusGlassItemGlyph(sample.item);sample.glyph=glyph;
        CGRect fallback=CGRectMake(platter.bounds.origin.x+i*slot+8,platter.bounds.origin.y+platter.bounds.size.height*0.79,MAX(1,slot-16),3);
        CGRect frame=glyph ? [glyph convertRect:glyph.bounds toView:gBar] : [platter convertRect:fallback toView:gBar];
        // 捕获最终玻璃/选中胶囊，取文字左右两条空白带，避开文字本身的反馈。
        CGRect left=glyph ? CGRectMake(CGRectGetMinX(frame)-4,frame.origin.y+2,2,MAX(1,frame.size.height-4)) : frame;
        CGRect right=glyph ? CGRectMake(CGRectGetMaxX(frame)+2,frame.origin.y+2,2,MAX(1,frame.size.height-4)) : frame;
        NSArray *probes=@[sample.probe,sample.secondProbe];CGRect frames[]={left,right};
        BOOL geometryChanged=NO;
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        for (NSUInteger j=0;j<2;j++) {
            CALayer *probe=probes[j];
            if (probe.superlayer!=gBar.layer) {
                [probe removeFromSuperlayer];[gBar.layer addSublayer:probe];geometryChanged=YES;
            }
            if (!CGRectEqualToRect(probe.frame,frames[j])) {probe.frame=frames[j];geometryChanged=YES;}
        }
        [CATransaction commit];
        if (geometryChanged) {
            // 原生只在亮度变化时回调；坐标更新后若亮度相同，不可清掉最后的有效样本。
            DYPlusUILogEvent(@"tab_probe",@{@"index":@(i),@"glyph":glyph ? NSStringFromClass(glyph.class) : @"unresolved",@"left":NSStringFromCGRect(left),@"right":NSStringFromCGRect(right)});
        }
        [sample scheduleApply]; // 脱离布局/合成回调后使用最新亮度，避免同步改写 UITabBarItem。
    }
}

static void DYPlusGlassConfigureForeground(UITabBar *bar) API_AVAILABLE(ios(26.0)) {
    // 原生亮度回调可用时，Original 图像负责对比度；语义色仅用于接口缺失时的模板回退。
    // 不提供 backgroundEffect/backgroundColor，否则会干扰系统的背景适配。
    UIColor *foreground=DYPlusGlassAdaptiveForegroundAvailable() ? UIColor.labelColor : UIColor.whiteColor;
    UITabBarAppearance *appearance = [bar.standardAppearance copy];
    for (UITabBarItemAppearance *items in @[appearance.stackedLayoutAppearance, appearance.inlineLayoutAppearance, appearance.compactInlineLayoutAppearance]) {
        items.normal.iconColor = foreground;
        items.selected.iconColor = foreground;
        items.disabled.iconColor = [foreground colorWithAlphaComponent:0.65];
    }
    bar.standardAppearance = appearance;
    bar.scrollEdgeAppearance = appearance;
    bar.tintColor = foreground;
    bar.unselectedItemTintColor = foreground;
}

static void DYPlusGlassApplyStyle(__unused UIUserInterfaceStyle style) API_AVAILABLE(ios(26.0)) {
    UIUserInterfaceStyle foregroundStyle=DYPlusGlassAdaptiveForegroundAvailable()
        ? UIUserInterfaceStyleUnspecified : UIUserInterfaceStyleDark;
    if (gBar.overrideUserInterfaceStyle != foregroundStyle) {
        gBar.overrideUserInterfaceStyle = foregroundStyle;
        [gBar updateTraitsIfNeeded];
    }
    if (gPlusKey.overrideUserInterfaceStyle != foregroundStyle) {
        gPlusKey.overrideUserInterfaceStyle = foregroundStyle;
        [gPlusKey updateTraitsIfNeeded];
    }
}

// 挂在场景上监听，系统一切深浅色即刻改；否则只能等抖音下次布局，就是 beta3 那种「切一下页才变」。
static void DYPlusGlassObserveStyle(UIView *host) API_AVAILABLE(ios(26.0)) {
    UIWindowScene *scene = host.window.windowScene;
    if (!scene || scene == gObservedScene) return;
    gObservedScene = scene;
    [scene registerForTraitChanges:@[ UITraitUserInterfaceStyle.class, UITraitAccessibilityContrast.class ]
                       withHandler:^(UIWindowScene *changed, __unused UITraitCollection *previous) {
        if (gBar) {
            DYPlusGlassReadSystemTint();
            DYPlusGlassApplyStyle(changed.traitCollection.userInterfaceStyle);
            gInstalledClearPlatter=nil;
            DYPlusGlassApplyClearMaterial(gPlatter);
        }
    }];
}

#pragma mark - 标题图

// iOS 26 悬浮底栏按「图标在上、标签在下」排版，只给标题时图标槽空着、标题落到按钮底部；
// titlePositionAdjustment 属于旧版层叠布局，悬浮 provider 完全忽略（实测给到 -168 仍纹丝
// 不动）。故把标题渲染成模板图当图标用、标题置空，由系统把它当图标居中。
// 模板图只取 alpha，着色仍归系统，选中态与深浅色都自动跟上。
// 字重取 Semibold：玻璃胶囊上压着的内容要够重，太细在半透明底上会发糊。
static UIImage *DYPlusGlassTitleImage(NSString *title) {
    NSDictionary *attributes = @{
        NSFontAttributeName: [UIFont systemFontOfSize:kDYPlusTitleFontSize weight:UIFontWeightSemibold],
        NSForegroundColorAttributeName: UIColor.blackColor
    };
    CGSize size = [title sizeWithAttributes:attributes];
    size.width = ceil(size.width);
    size.height = ceil(size.height);
    UIGraphicsImageRendererFormat *format = UIGraphicsImageRendererFormat.preferredFormat;
    format.opaque = NO;
    UIImage *image = [[[UIGraphicsImageRenderer alloc] initWithSize:size format:format]
        imageWithActions:^(__unused UIGraphicsImageRendererContext *context) {
            [title drawAtPoint:CGPointZero withAttributes:attributes];
        }];
    return [image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
}

#pragma mark - 拍摄图标

// 取抖音当前真实显示的拍摄图标。别的插件替换图标改的正是这个 image view，故天然跟随
//（UIButton 自己的 state image 也经 imageView 渲染，同样命中）。
static UIImage *DYPlusGlassPlusSourceIcon(UIView *button) {
    for (UIView *subview in button.subviews) {
        if (![subview isKindOfClass:UIImageView.class]) continue;
        UIImage *image = ((UIImageView *)subview).image;
        if (image) return image;
    }
    return nil;
}

// 按 alpha 裁掉四周透明留白。抖音给的图是 75×49 而字形只有约 33×30，直接缩进圆键会小到看不清；
// 裁完再排版，换了图标也自适应，不必写死内缩。
static UIImage *DYPlusGlassTrimTransparent(UIImage *image) {
    CGImageRef source = image.CGImage;
    if (!source) return image;

    size_t width = CGImageGetWidth(source);
    size_t height = CGImageGetHeight(source);
    if (width == 0 || height == 0) return image;

    uint8_t *alpha = (uint8_t *)calloc(width * height, sizeof(uint8_t));
    if (!alpha) return image;

    CGContextRef context = CGBitmapContextCreate(alpha, width, height, 8, width, NULL,
                                                 (CGBitmapInfo)kCGImageAlphaOnly);
    if (!context) {
        free(alpha);
        return image;
    }
    CGContextDrawImage(context, CGRectMake(0.0, 0.0, width, height), source);
    CGContextRelease(context);

    size_t minX = width, minY = height, maxX = 0, maxY = 0;
    for (size_t y = 0; y < height; y++) {
        for (size_t x = 0; x < width; x++) {
            if (alpha[y * width + x] == 0) continue;
            if (x < minX) minX = x;
            if (x > maxX) maxX = x;
            if (y < minY) minY = y;
            if (y > maxY) maxY = y;
        }
    }
    free(alpha);
    if (minX > maxX || minY > maxY) return image;   // 整张全透明，原样返回

    CGImageRef cropped = CGImageCreateWithImageInRect(
        source, CGRectMake(minX, minY, maxX - minX + 1, maxY - minY + 1));
    if (!cropped) return image;

    UIImage *result = [UIImage imageWithCGImage:cropped
                                          scale:image.scale
                                    orientation:image.imageOrientation];
    CGImageRelease(cropped);
    return result;
}

// 抖音白/黑两版图标只取 alpha，着色与所在槽位的文字共用原生亮度回调。
static void DYPlusGlassSyncPlusIcon(UIView *button) {
    UIImage *source = DYPlusGlassPlusSourceIcon(button);
    if (!source) return;
    if (source != gPlusSourceIcon) {
        gPlusSourceIcon = source;
        gPlusIcon.image = [DYPlusGlassTrimTransparent(source) imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    }
    // 图标进入与文字相同的原生玻璃内容层；外部只保留透明点击区。
    for (UITabBarItem *item in gBar.items) {
        if (item.tag != kDYPlusPlusItemKind) continue;
        if (DYPlusGlassLumaAvailable()) {
            if (objc_getAssociatedObject(item,&kForegroundBaseImage)!=gPlusIcon.image) {
                objc_setAssociatedObject(item,&kForegroundBaseImage,gPlusIcon.image,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                CGFloat tone=1;
                for (DYPlusTabForegroundSampler *sample in gForegroundSamples) if (sample.item==item && sample.hasTone) tone=sample.tone;
                DYPlusGlassPaintItem(item,tone);
            }
        } else if (item.image != gPlusIcon.image) item.image = gPlusIcon.image;
        gPlusIcon.hidden = item.image != nil;
        break;
    }
}

#pragma mark - 点击转发

// 拍摄占位仅占几何槽，不允许成为页面选中项（包括系统拖动选中路径）。
@interface DYPlusNavigationTabBar : UITabBar
@end
@implementation DYPlusNavigationTabBar
- (void)layoutSubviews {
    [super layoutSubviews];
    if (self!=gBar) return;
    static BOOL pending;
    if (pending) return;
    pending=YES;
    dispatch_async(dispatch_get_main_queue(),^{
        pending=NO;
        if (gBar==self && self.window) DYPlusGlassSyncForegroundSamples(DYPlusGlassFindPlatter(self));
    });
}
- (void)setSelectedItem:(UITabBarItem *)item {
    if (item && item.tag == kDYPlusPlusItemKind) {
        // 重新落回当前页面，交给 UIKit 保留原生回弹动画。
        UITabBarItem *current = self.selectedItem;
        if (current && current.tag != kDYPlusPlusItemKind) [super setSelectedItem:current];
        return;
    }
    [super setSelectedItem:item];
}
@end

@interface DYPlusGlassTabBarProxy : NSObject <UITabBarDelegate>
- (void)plusKeyDidTap;
@end

@implementation DYPlusGlassTabBarProxy

// 拍摄不是页面，走抖音自己的拍摄回调，传它自己的按钮。
- (void)plusKeyDidTap {
    UITabBarController *controller = DYPlusGlassControllerForView(gPlusKey);
    SEL selector = NSSelectorFromString(kDYPlusPlusClickSelector);
    if (controller && gPlusButton && [controller respondsToSelector:selector]) {
        ((void (*)(id, SEL, id))objc_msgSend)(controller, selector, gPlusButton);
    }
}

- (void)tabBar:(UITabBar *)tabBar didSelectItem:(UITabBarItem *)item {
    UITabBarController *controller = DYPlusGlassControllerForView(tabBar);
    NSUInteger index = [tabBar.items indexOfObjectIdenticalTo:item];
    if (!controller || index == NSNotFound || index >= gItemButtons.count) return;

    if ([gItemKinds[index] integerValue] == kDYPlusPlusItemKind) {
        NSUInteger selected = [gItemKinds indexOfObject:@((NSInteger)controller.selectedIndex)];
        if (selected != NSNotFound) tabBar.selectedItem = tabBar.items[selected];
        return;
    }

    id button = gItemButtons[index];
    // 切页必须走抖音自己的按钮点击回调。直接写 selectedIndex 会被它的 override 吞掉——
    // 实测底栏选中态变了、抖音的 selectedIndex 仍是 0、页面也没换，只是「看着切了」。
    // 连手势一并原样回传，抖音据此构造点击上下文，与真实点按走完全相同的路径。
    SEL selector = NSSelectorFromString(kDYPlusTabClickSelector);
    if ([controller respondsToSelector:selector]) {
        ((void (*)(id, SEL, id, id))objc_msgSend)(controller, selector, button,
                                                  DYPlusGlassValue(button, @"singleTapGes"));
    }
}

@end

#pragma mark - 未读角标镜像

// 读抖音按钮当前的角标。走子视图扫描而不是 badge / badgeContainerView 属性：那两个 getter
// 可能懒建对象，而这里是逐帧路径，只读不建才安全。
static NSString *DYPlusGlassBadgeValue(id button) {
    if (![button isKindOfClass:UIView.class]) return nil;

    UIView *badge = nil;
    for (UIView *container in ((UIView *)button).subviews) {
        if (![NSStringFromClass(container.class) isEqualToString:kDYPlusBadgeContainerClass]
            || container.isHidden || container.alpha < 0.01) {
            continue;
        }
        for (UIView *candidate in container.subviews) {
            // 尺寸也要判：抖音会把角标留在树里收成零尺寸，那不算「有角标」。
            if ([NSStringFromClass(candidate.class) isEqualToString:kDYPlusBadgeClass]
                && !candidate.isHidden && candidate.alpha >= 0.01
                && !CGRectIsEmpty(candidate.bounds)) {
                badge = candidate;
                break;
            }
        }
        if (badge) break;
    }
    if (!badge) return nil;

    NSString *text = DYPlusGlassValue(badge, @"badgeText");
    if (text.length > 0) return text;                      // 抖音自己给的文案，如 "99+"
    unsigned long long count = [DYPlusGlassValue(badge, @"badgeNumber") unsignedLongLongValue];
    if (count > 0) return @(count).stringValue;
    return @"";                                            // 有角标但无数字 → 纯红点
}

// badgeValue 交给系统渲染即得 iOS 26 悬浮胶囊里的原生红点，badgeColor 留 nil 用系统默认色。
static void DYPlusGlassSyncBadges(void) {
    NSUInteger count = MIN(gItemButtons.count, gBar.items.count);
    for (NSUInteger i = 0; i < count; i++) {
        UITabBarItem *item = gBar.items[i];
        NSString *value = [gItemKinds[i] integerValue] == kDYPlusPlusItemKind
            ? nil : DYPlusGlassBadgeValue(gItemButtons[i]);
        NSString *current = item.badgeValue;
        if (current != value && ![current isEqualToString:value]) item.badgeValue = value;
    }
}

#pragma mark - 内容镜像

// 普通页标题和顺序镜像原按钮；拍摄入口按 type 识别，插在中间占位。
// 其余按 validIndex 映射到 tab，拍摄不参与页面选择与角标同步。
//
// 分两段走：先用一轮廉价循环算出内容签名，签名没变就不碰 items。渲染标题图并不便宜，
// 而这个函数每次底栏布局都会跑一遍。返回值表示 items 是否真的重建过。
static BOOL DYPlusGlassSyncItems(UITabBarController *controller, NSArray *buttons) {
    NSMutableArray<NSString *> *titles = [NSMutableArray array];
    NSMutableArray<NSNumber *> *kinds = [NSMutableArray array];
    NSMutableArray *mirrored = [NSMutableArray array];
    NSMutableString *signature = [NSMutableString string];
    UIView *plus = nil;

    for (id button in buttons) {
        UIView *view = [button isKindOfClass:UIView.class] ? button : nil;
        // 源按钮的 opacity 会被本功能置零，不能作为存在性信号；显隐与父视图关系保留原始语义。
        if (!view || view.isHidden || !view.superview) continue;

        if ([DYPlusGlassValue(button, @"type") longLongValue] == kDYPlusPlusButtonType) {
            plus = view;
            continue;
        }

        NSString *title = DYPlusGlassButtonTitle(button);
        if (title.length == 0) continue;

        NSInteger kind = [DYPlusGlassValue(button, @"validIndex") integerValue];
        [titles addObject:title];
        [kinds addObject:@(kind)];
        [mirrored addObject:button];
        [signature appendFormat:@"%@:%ld|", title, (long)kind];
    }

    gPlusButton = plus;

    if (mirrored.count == 0) return NO;
    if (plus) {
        NSUInteger center = titles.count / 2;
        [titles insertObject:@"" atIndex:center];
        [kinds insertObject:@(kDYPlusPlusItemKind) atIndex:center];
        [mirrored insertObject:plus atIndex:center];
        [signature appendFormat:@"plus:%lu|", (unsigned long)center];
    }
    // 按钮引用每次都刷新：抖音可能重建出标题相同的新按钮，签名察觉不到，
    // 拿着旧对象转发点击就会落空。items 与它同序等长，只在签名变化时才重建。
    gItemButtons = mirrored;

    BOOL rebuilt = ![signature isEqualToString:gSignature];
    if (rebuilt) {
        NSMutableArray<UITabBarItem *> *items = [NSMutableArray arrayWithCapacity:titles.count];
        [titles enumerateObjectsUsingBlock:^(NSString *title, NSUInteger index, __unused BOOL *stop) {
            BOOL capture = kinds[index].integerValue == kDYPlusPlusItemKind;
            UITabBarItem *item = [[UITabBarItem alloc] initWithTitle:nil
                                                               image:capture ? nil : DYPlusGlassTitleImage(title)
                                                                 tag:capture ? kDYPlusPlusItemKind : (NSInteger)index];
            item.enabled = !capture;
            item.isAccessibilityElement = !capture;
            item.accessibilityLabel = capture ? nil : title;
            [items addObject:item];
        }];
        gBar.items = items;
        gItemKinds = kinds;
        gSignature = [signature copy];
    }

    NSUInteger current = [gItemKinds indexOfObject:@((NSInteger)controller.selectedIndex)];
    if (current != NSNotFound && current < gBar.items.count) {
        UITabBarItem *item = gBar.items[current];
        if (gBar.selectedItem != item) gBar.selectedItem = item;
    }

    DYPlusGlassSyncBadges();
    return rebuilt;
}

// 其他插件（DYYY 等）改标题、隐红点都发生在按钮的子视图里，而 UIKit 的布局遍历是父先子后，
// 抖音底栏那一轮读到的必然是它们改写前的旧值；改标题本身又不会让底栏重新布局，不补这一次
// 就会一直停在旧内容。
//
// 延到主队列再读，而不是在子视图的 hook 里直接读：谁的 hook 在外层取决于插件加载顺序，
// 只有等整轮布局结束才保证读到最终值。gPendingMirror 让一轮布局最多排一次。
static BOOL gPendingMirror = NO;

static void DYPlusGlassScheduleMirror(void) {
    if (gPendingMirror || !gBar) return;
    gPendingMirror = YES;
    dispatch_async(dispatch_get_main_queue(), ^{
        gPendingMirror = NO;
        AWENormalModeTabBar *bar = gDouyinBar;
        UITabBarController *controller = bar ? DYPlusGlassControllerForView(bar) : nil;
        if (!gBar || !controller) return;
        // 内容没变时纯空转；变了才重建 items，并要求底栏重排一次几何——胶囊宽度归 UIKit 算，
        // 圆键位置得跟着它走。签名收敛后不再标脏，不会形成布局环。
        if (DYPlusGlassSyncItems(controller, DYPlusGlassValue(bar, @"tabBarButtons"))) [bar setNeedsLayout];
    });
}

#pragma mark - 独立拍摄按钮

// 只显示宿主原图标，65% 不透明度；透明 UIButton 保留至少 44pt 命中区。
// 拍摄仅由 touchUpInside 触发，滑动页面选中态不会触发动作或选中占位。
static UIView *DYPlusGlassMakePlusKey(id target) {
    UIView *key = [UIView new];
    key.backgroundColor = UIColor.clearColor;

    gPlusIcon = [[UIImageView alloc] init];
    gPlusIcon.contentMode = UIViewContentModeScaleAspectFit;
    gPlusIcon.tintColor = UIColor.labelColor;
    gPlusIcon.alpha = 0.65;
    [key addSubview:gPlusIcon];

    gPlusHit = [UIButton buttonWithType:UIButtonTypeCustom];
    gPlusHit.accessibilityLabel = @"拍摄";
    gPlusHit.accessibilityHint = @"打开抖音拍摄";
    [gPlusHit addTarget:target action:@selector(plusKeyDidTap)
       forControlEvents:UIControlEventTouchUpInside];
    [key addSubview:gPlusHit];
    return key;
}

static UIView *DYPlusGlassFindPlatter(UIView *root) {
    for (UIView *subview in root.subviews) {
        if ([NSStringFromClass(subview.class) containsString:kDYPlusPlatterClass]) return subview;
        UIView *found = DYPlusGlassFindPlatter(subview);
        if (found) return found;
    }
    return nil;
}

// 整条胶囊铺满可用宽度，拍摄按钮落在中间占位 item 内，与左右文字一起组成一体式底栏。
// platter 首帧还不存在时用兜底值，次帧即被真实值取代；写入先比较，不会形成布局环。
static void DYPlusGlassLayoutGlass(AWENormalModeTabBar *douyinBar) API_AVAILABLE(ios(26.0)) {
    CGRect barFrame = douyinBar.bounds;
    if (!CGRectEqualToRect(gBar.frame, barFrame)) gBar.frame = barFrame;
    [gBar layoutIfNeeded];
    UIView *platterView = DYPlusGlassFindPlatter(gBar);
    gPlatter = platterView;
    DYPlusGlassApplyClearMaterial(platterView);
    DYPlusGlassSyncForegroundSamples(platterView);
    DYPlusSetFeedBottomOverlay(platterView ?: gBar);

    CGRect platter = platterView ? [platterView convertRect:platterView.bounds toView:gBar] : CGRectZero;
    BOOL measured = CGRectGetHeight(platter) > 0.0;
    CGFloat height = measured ? CGRectGetHeight(platter) : kDYPlusPlatterFallbackHeight;
    CGFloat inset = measured ? CGRectGetMinX(platter) : kDYPlusPlatterFallbackInset;
    CGFloat top = measured ? CGRectGetMinY(platter) : 0.0;

    // 拍摄按钮被其他插件移除时圆键一并隐藏，胶囊占回整条宽度。
    BOOL available = gPlusButton != nil;
    if (gPlusKey.isHidden == available) gPlusKey.hidden = !available;

    if (!available) return;

    NSUInteger index = [gItemKinds indexOfObject:@(kDYPlusPlusItemKind)];
    if (index == NSNotFound || gBar.items.count == 0) return;
    CGFloat width = measured ? CGRectGetWidth(platter) : CGRectGetWidth(barFrame) - inset * 2.0;
    CGFloat slotWidth = width / gBar.items.count;
    CGFloat diameter = MIN(height - 12.0, slotWidth - 8.0);
    diameter = MAX(44.0, diameter);
    CGRect keyFrame = CGRectMake(inset + slotWidth * (index + 0.5) - diameter / 2.0,
                                 top + (height - diameter) / 2.0, diameter, diameter);
    if (!CGRectEqualToRect(gPlusKey.frame, keyFrame)) gPlusKey.frame = keyFrame;

    CGRect bounds = gPlusKey.bounds;
    CGRect iconFrame = CGRectInset(bounds, kDYPlusPlusIconInset, kDYPlusPlusIconInset);
    if (!CGRectEqualToRect(gPlusIcon.frame, iconFrame)) gPlusIcon.frame = iconFrame;
    if (!CGRectEqualToRect(gPlusHit.frame, bounds)) gPlusHit.frame = bounds;

    DYPlusGlassSyncPlusIcon(gPlusButton);
}

// 抖音自绘底栏的内容隐去：背景层与按钮都不可见、不接收触摸，交互交给覆盖其上的玻璃底栏。
// 只动内容，不动底栏自身的 hidden/alpha——那是抖音的显隐状态，玻璃底栏靠继承跟随它。
//
// 驱动点是抖音底栏的 layoutSubviews，每帧都会走到这里，因此所有写入都必须先比较：
// 值没变还照写会让 UITabBar 反复重新布局，把系统的选中状态与长按拖动手势冲掉。
static void DYPlusGlassSetDouyinContentVisible(AWENormalModeTabBar *douyinBar, NSArray *buttons, BOOL visible) {
    float opacity = visible ? 1.0f : 0.0f;
    NSArray *backdrops = @[ DYPlusGlassValue(douyinBar, @"backgroundView") ?: NSNull.null,
                            DYPlusGlassValue(douyinBar, @"awe_blurView") ?: NSNull.null,
                            DYPlusGlassValue(douyinBar, @"separatorLine") ?: NSNull.null,
                            DYPlusGlassValue(douyinBar, @"skinContainerView") ?: NSNull.null ];
    for (id backdrop in backdrops) {
        if (![backdrop isKindOfClass:UIView.class]) continue;
        CALayer *layer = ((UIView *)backdrop).layer;
        if (layer.opacity != opacity) layer.opacity = opacity;
    }
    for (id button in buttons) {
        if (![button isKindOfClass:UIView.class]) continue;
        UIView *view = button;
        if (view.layer.opacity != opacity) view.layer.opacity = opacity;
        if (view.userInteractionEnabled != visible) view.userInteractionEnabled = visible;
    }
}

#pragma mark - 挂载与拆除

// 整个功能只在 iOS 26 及以上成立——低版本没有 UIGlassEffect，装上去只是一条没有玻璃的
// UITabBar 盖住抖音底栏，比原生还差。故在此一处挡住，各 helper 用 API_AVAILABLE 标注。
static void DYPlusGlassUpdatePass(AWENormalModeTabBar *douyinBar) API_AVAILABLE(ios(26.0)) {
    // 抖音换过底栏实例时，先把旧那条的内容还原——玻璃底栏只会跟着新实例走，
    // 旧实例的按钮若停在 opacity=0，它再次出现时就是一条空底栏。
    AWENormalModeTabBar *previousBar = gDouyinBar;
    if (previousBar && previousBar != douyinBar && gBar) {
        DYPlusGlassSetDouyinContentVisible(
            previousBar, DYPlusGlassValue(previousBar, @"tabBarButtons"), YES);
    }
    gDouyinBar = douyinBar;

    NSArray *buttons = DYPlusGlassValue(douyinBar, @"tabBarButtons");
    if (!DYPlusGlassTabBarEnabled()) {
        if (!gBar) return;
        DYPlusGlassSetDouyinContentVisible(douyinBar, buttons, YES);
        DYPlusSetFeedBottomOverlay(nil);
        DYPlusGlassRemoveForegroundSamples();
        [gBar removeFromSuperview];
        [gPlusKey removeFromSuperview];
        gBar = nil;
        gPlatter=nil;
        gInstalledClearPlatter=nil;
        gInstalledClearEffect=nil;
        gInstalledAdaptiveForeground=NO;
        gPlusKey = nil;
        gPlusIcon = nil;
        gPlusHit = nil;
        gPlusButton = nil;
        gPlusSourceIcon = nil;
        gProxy = nil;
        gItemKinds = nil;
        gItemButtons = nil;
        gSignature = nil;
        // 玻璃底栏是可视化的落位基准，它一撤可视化必须跟着撤，否则会留下一层孤儿视图。
        DYPlusAudioVisualizerLayout(douyinBar);
        DYPlusLiveRefreshBottomAvoidance();
        DYPlusRefreshFeedInformationOverlays();
        return;
    }
    // 场景监听不撤：handler 只在 gBar 存在时才动手，重新开启开关后照旧生效。

    UITabBarController *controller = DYPlusGlassControllerForView(douyinBar);
    if (!controller) return;

    if (!gBar) {
        DYPlusGlassReadSystemTint();
        gProxy = [[DYPlusGlassTabBarProxy alloc] init];
        // 只设置前景语义色；不改 appearance 的背景材质，材质由 platter 管理。
        gBar = [[DYPlusNavigationTabBar alloc] initWithFrame:douyinBar.bounds];
        DYPlusGlassConfigureForeground(gBar);
        gBar.delegate = gProxy;
        gPlusKey = DYPlusGlassMakePlusKey(gProxy);
    }

    // 作为子视图挂在抖音底栏内：显隐/透明度/位置全部随父视图继承。
    if (gBar.superview != douyinBar) [douyinBar addSubview:gBar];
    if (gPlusKey.superview != douyinBar) [douyinBar addSubview:gPlusKey];
    // 置顶兜底——其他插件遍历底栏子视图后可能改动层级。圆键在胶囊之上。
    if (douyinBar.subviews.lastObject != gPlusKey) {
        [douyinBar bringSubviewToFront:gBar];
        [douyinBar bringSubviewToFront:gPlusKey];
    }

    DYPlusGlassObserveStyle(douyinBar);
    // 监听之外再逐帧比对一次：冷启动首帧与刚挂上时都没有 trait 变化事件可等。
    DYPlusGlassApplyStyle(douyinBar.window.windowScene.traitCollection.userInterfaceStyle);
    DYPlusGlassSyncItems(controller, buttons);
    DYPlusGlassLayoutGlass(douyinBar);
    DYPlusGlassSetDouyinContentVisible(douyinBar, buttons, NO);
    // 放在最后：可视化的环绕轮廓要用 DYYYGlassLayoutGlass 刚算完的胶囊与圆键几何。
    DYPlusAudioVisualizerLayout(douyinBar);
}

static void DYPlusGlassUpdate(AWENormalModeTabBar *douyinBar) API_AVAILABLE(ios(26.0)) {
    static BOOL updating;
    if (updating || !NSThread.isMainThread) return;
    updating=YES;NSUInteger activity=DYPlusUILogBeginActivity("tab.layout");
    @try { DYPlusGlassUpdatePass(douyinBar); }
    @finally { updating=NO;DYPlusUILogEndActivity(activity); }
}

#pragma mark - Hook

static void DYPlusGlassScheduleAvoidance(void) {
    static BOOL pending;
    if (pending || !NSThread.isMainThread) return;
    pending=YES;
    dispatch_async(dispatch_get_main_queue(),^{
        // 执行期间也保持 pending，布局写入不能重新排入相同刷新。
        @try {
            DYPlusRefreshFeedInformationOverlays();
            DYPlusLiveRefreshBottomAvoidance();
        } @finally { pending=NO; }
    });
}

#ifndef DYPLUS_GLASS_TABBAR_TEST
@interface DYPlusAdaptivePlatter : UIView
@end
%group DYPlusAdaptivePlatterWrites
%hook DYPlusAdaptivePlatter
- (void)_setGlassEffect:(id)effect {
    id adapted=effect;
    if (@available(iOS 26.0,*)) adapted=DYPlusGlassEffectForOwnedPlatter((UIView *)self,effect);
    %orig(adapted);
}
%end
%end
#else
// 隔离模拟器没有 Substrate；使用同一包装函数验证真实 UIKit setter 的回写行为。
static IMP gTestNativePlatterSetter;
static void DYPlusTestPlatterSetter(UIView *view,SEL selector,id effect) {
    if (@available(iOS 26.0,*)) effect=DYPlusGlassEffectForOwnedPlatter(view,effect);
    ((void (*)(id,SEL,id))gTestNativePlatterSetter)(view,selector,effect);
}
#endif

static BOOL DYPlusGlassInstallPlatterHook(UIView *platter) {
    if (gPlatterSetterHookInstalled) return YES;
    Class cls=object_getClass(platter);
    SEL setter=NSSelectorFromString(@"_setGlassEffect:");
    Method method=class_getInstanceMethod(cls,setter);
    if (!method || strcmp(method_getTypeEncoding(method),"v24@0:8@16")!=0) return NO;
#ifndef DYPLUS_GLASS_TABBAR_TEST
    %init(DYPlusAdaptivePlatterWrites,DYPlusAdaptivePlatter=cls);
#else
    gTestNativePlatterSetter=method_getImplementation(method);
    if (!class_addMethod(cls,setter,(IMP)DYPlusTestPlatterSetter,method_getTypeEncoding(method)))
        method_setImplementation(class_getInstanceMethod(cls,setter),(IMP)DYPlusTestPlatterSetter);
#endif
    gPlatterSetterHookInstalled=YES;
    return YES;
}

#ifndef DYPLUS_GLASS_TABBAR_TEST
%group DYPlusFeedBottomBarHooks

%hook AWENormalModeTabBar

- (void)layoutSubviews {
    %orig;
    DYPlusSetFeedNativeBottomBar(self);
    if (@available(iOS 26.0, *)) DYPlusGlassUpdate(self);
    DYPlusGlassScheduleAvoidance();
}
- (void)didMoveToWindow {
    %orig;
    DYPlusSetFeedNativeBottomBar(self);
    DYPlusRefreshFullscreenFeeds();
    if (@available(iOS 26.0, *)) DYPlusGlassUpdate(self);
    DYPlusGlassScheduleAvoidance();
}
- (void)setHidden:(BOOL)hidden {
    BOOL changed=self.hidden!=hidden;
    if (hidden) DYPlusRememberFeedBottomBoundary(self);
    %orig(hidden);
    if (changed) DYPlusGlassScheduleAvoidance();
}
- (void)setAlpha:(CGFloat)alpha {
    BOOL changed=self.alpha!=alpha;
    if (alpha < 0.01) DYPlusRememberFeedBottomBoundary(self);
    %orig(alpha);
    if (changed) DYPlusGlassScheduleAvoidance();
}
- (void)setFrame:(CGRect)frame {
    BOOL changed=!CGRectEqualToRect(self.frame,frame);
    %orig(frame);
    if (changed) DYPlusGlassScheduleAvoidance();
}

%end
%end

%group DYPlusGlassTabBarHooks

// 角标变化不一定伴随底栏重新布局（收到推送时就不会），故在抖音写入角标的两个入口上
// 立即重跑一次同步。逐帧同步只兜稳态。
%hook AWENormalModeTabBarGeneralButton

- (id)p_showBadgeWithStyle:(unsigned long long)style count:(long long)count text:(id)text config:(id)config {
    id result = %orig;
    if (gBar) DYPlusGlassSyncBadges();
    return result;
}

- (void)hideBadge {
    %orig;
    if (gBar) DYPlusGlassSyncBadges();
}

%end

// 这两个子视图是其他插件改底栏内容的落点：DYYY 在 TextView 里写 label.text 改标题，
// 在 BadgeContainerView 里把 DUXBadge 隐掉。见 DYYYGlassScheduleMirror。
%hook AWENormalModeTabBarTextView

- (void)layoutSubviews {
    %orig;
    DYPlusGlassScheduleMirror();
}

%end

%hook AWENormalModeTabBarBadgeContainerView

- (void)layoutSubviews {
    %orig;
    DYPlusGlassScheduleMirror();
}

%end

%end

#pragma mark - 设置项注册

%ctor {
    if (NSClassFromString(@"AWENormalModeTabBar")) %init(DYPlusFeedBottomBarHooks);
    if (DYPlusGlassOSAvailable()) {
        %init(DYPlusGlassTabBarHooks);
        for (NSNotificationName name in @[DYPlusHostThemeDidChangeNotification, @"DYYYSettingChanged", UIApplicationDidBecomeActiveNotification]) {
            [NSNotificationCenter.defaultCenter addObserverForName:name object:nil queue:NSOperationQueue.mainQueue
                usingBlock:^(__unused NSNotification *note) {
                    if (@available(iOS 26.0, *)) {
                        DYPlusGlassReadSystemTint();
                        if (gDouyinBar) { DYPlusGlassUpdate(gDouyinBar); DYPlusGlassScheduleAvoidance(); }
                    }
                }];
        }
    }
}
#endif
