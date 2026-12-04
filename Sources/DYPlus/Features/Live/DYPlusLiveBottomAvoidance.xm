// 直播预览文字与底部水印避让；不移动视频层或整块控制层。
#import "Integration/Headers/DYPlusAwemeHeaders.h"
#import "Features/Glass/DYPlusGlassTabBar.h"
#import "Features/Live/DYPlusLiveBottomAvoidance.h"
#import "Core/Utilities/DYPlusUtils.h"
#import "Core/UI/DYPlusUIContext.h"
#import "Diagnostics/DYPlusUILog.h"
#import <objc/runtime.h>
#import <objc/message.h>
#import <math.h>

static char kOriginalTransformKey;
static char kAppliedTransformKey;
static char kAppliedCenterKey;
static char kDocumentedFooterKey, kLiveLogTimeKey, kLiveScanLogTimeKey, kLiveDetailTimeKey, kLivePlacementLogKey, kLiveHostWriteLogKey;
static NSHashTable<UIView *> *gLiveContainers;
static NSHashTable<UIView *> *gLiveTextStacks;
static NSHashTable<UIView *> *gLivePreviewRoots;
static NSMapTable<UIView *, UIView *> *gLiveLinkedRoots;
static BOOL gSyncing;
static BOOL gLivePassActive;
static NSUInteger gLiveWorkRemaining;
static const NSUInteger kLiveWorkLimit=4096;
static BOOL DYPlusLiveTakeWalkStep(NSUInteger *remaining) {
    if (!*remaining || (gLivePassActive && !gLiveWorkRemaining)) return NO;
    --*remaining;
    if (gLivePassActive) --gLiveWorkRemaining;
    return YES;
}
static void DYPlusLiveRestoreTarget(UIView *target);
static void DYPlusLiveSyncInformation(UIView *root);
static CGRect DYPlusLiveContentRect(UIView *view, UIView *root, NSUInteger depth);
static void DYPlusLiveScheduleNativeLayout(UIView *view);

@interface DYPlusLiveDeferredContent : NSObject
@property(nonatomic,weak) id model;
@property(nonatomic) NSUInteger attempts;
@property(nonatomic) BOOL pending;
@end
@implementation DYPlusLiveDeferredContent @end
static char kLiveDeferredContent;

// 直播模板可在首轮布局后才填入文字；每个模型最多补查三次，不常驻轮询。
static void DYPlusLiveRetryMissingContent(UIView *root) {
    id model=DYPlusObjectProperty([DYPlusUtils findViewControllerFromView:root],@"model");
    DYPlusLiveDeferredContent *state=objc_getAssociatedObject(root,&kLiveDeferredContent);
    if (!state || state.model!=model) {
        state=[DYPlusLiveDeferredContent new];state.model=model;
        objc_setAssociatedObject(root,&kLiveDeferredContent,state,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (state.pending || state.attempts>=3) return;
    const NSTimeInterval delays[]={0.1,0.3,0.7};
    NSTimeInterval delay=delays[state.attempts++];state.pending=YES;
    __weak UIView *weak=root;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(delay*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
        state.pending=NO;UIView *target=weak;
        if (!target.window || objc_getAssociatedObject(target,&kLiveDeferredContent)!=state) return;
        DYPlusUILogEvent(@"live_content_retry",@{@"attempt":@(state.attempts),@"root":NSStringFromClass(target.class)});
        DYPlusLiveSyncInformation(target);
    });
}

static BOOL DYPlusLiveModelInHomeFeed(UIViewController *controller) {
    UIView *view=controller.viewIfLoaded;
    if (!view || DYPlusUsesNativeVideoDetailLayout(view)) return NO;
    NSString *ownerName=NSStringFromClass(controller.class);
    if (![ownerName containsString:@"PlayInteraction"] && ![ownerName containsString:@"Cell"]
        && ![ownerName containsString:@"PlayVideo"]) return NO;
    BOOL home=NO;
    for (UIView *node=view;node;node=node.superview) {
        NSString *name=NSStringFromClass(node.class);
        if ([name isEqualToString:@"AWEFeedTableView"] || [name isEqualToString:@"AWEStoryContainerCollectionView"]) {home=YES;break;}
    }
    if (!home) return NO;
    id model=DYPlusObjectProperty(controller,@"model");
    // isLive 本身不足以证明这个通用交互页是直播预览；避免接管普通视频/动态照片。
    id room=DYPlusObjectProperty(model,@"room") ?: DYPlusObjectProperty(model,@"rawDataRoomModel") ?: DYPlusObjectProperty(model,@"rawHTSLiveRoomModel");
    if (!room || room==NSNull.null) return NO;
    SEL selector=@selector(isLive);
    Method method=class_getInstanceMethod([model class],selector);
    if (!method || method_getNumberOfArguments(method)!=2) return NO;
    char type[8]={0};method_getReturnType(method,type,sizeof(type));
    if (strcmp(type,@encode(BOOL))==0) return ((BOOL (*)(id,SEL))objc_msgSend)(model,selector);
    if (strcmp(type,@encode(signed char))==0) return ((signed char (*)(id,SEL))objc_msgSend)(model,selector)!=0;
    return NO;
}

static UIView *DYPlusLiveLayerContainer(UIView *view) {
    Class containerClass = NSClassFromString(@"AWELivePreStream4LayerContainerView");
    Class legacyClass = NSClassFromString(@"AWELivePreStreamView");
    for (UIView *node = view; node; node = node.superview) {
        if ((containerClass && [node isKindOfClass:containerClass]) || (legacyClass && [node isKindOfClass:legacyClass])) return node;
    }
    return nil;
}

static UIView *DYPlusLivePreviewRoot(UIView *view) {
    // 作者栈可能位于四层容器外，整张预览页必须共享同一个信息栏定位根。
    Class previewClass = NSClassFromString(@"AWELiveNewPreStreamViewController");
    UIViewController *controller = [DYPlusUtils findViewControllerFromView:view];
    UIView *modelRoot=nil;
    for (NSUInteger depth = 0; controller && depth < 12; depth++, controller = controller.parentViewController) {
        if (previewClass && [controller isKindOfClass:previewClass]) return controller.viewIfLoaded;
        if (!modelRoot && DYPlusLiveModelInHomeFeed(controller)) modelRoot=controller.viewIfLoaded;
    }
    for (UIView *node = view; node; node = node.superview) {
        UIView *linked = [gLiveLinkedRoots objectForKey:node];
        if (linked.window && linked.window == view.window) return linked;
    }
    if (modelRoot) return modelRoot;
    return DYPlusLiveLayerContainer(view);
}

BOOL DYPlusLivePreviewOwnsView(UIView *view) { return view && DYPlusLivePreviewRoot(view)!=nil; }

static BOOL DYPlusLiveViewVisible(UIView *view) {
    if (!view.window || CGRectIsEmpty(view.bounds)) return NO;
    for (UIView *node = view; node; node = node.superview) {
        if (node.hidden || node.alpha < 0.01 || node.layer.opacity < 0.01) return NO;
    }
    CGRect rect = [view convertRect:view.bounds toView:view.window];
    return !CGRectIsEmpty(CGRectIntersection(rect, view.window.bounds));
}

static BOOL DYPlusLiveContentOnActivePage(UIView *view) {
    UIView *root=DYPlusLivePreviewRoot(view);
    if (!root || !DYPlusLiveViewVisible(root) || !view.window) return NO;
    CGRect page=[root convertRect:root.bounds toView:root.window];
    CGRect visible=CGRectIntersection(page,root.window.bounds);
    if (CGRectIsNull(visible) || visible.size.width*visible.size.height<page.size.width*page.size.height*0.5) return NO;
    CGRect content=DYPlusLiveContentRect(view,root,8);
    if (CGRectIsNull(content)) return NO;
    CGRect canvas=root.bounds;canvas.size.height=MAX(canvas.size.height,root.window.bounds.size.height);
    // 当前页的末行可能已落到屏幕下方，也必须参与整组避让；下一页预加载内容不参与。
    return CGRectContainsPoint(canvas,CGPointMake(CGRectGetMidX(content),CGRectGetMidY(content)));
}

static BOOL DYPlusLiveInPreview(UIView *view) {
    return DYPlusLivePreviewRoot(view) != nil;
}

static UIView *DYPlusLiveBottomBar(UIView *target) {
    UIView *bar = DYPlusFeedBottomBoundaryView(target);
    return target.window && bar.window == target.window && DYPlusLiveViewVisible(bar) ? bar : nil;
}

static CGFloat DYPlusLiveNativeBottomOffset(id plugin,CGFloat native) {
    if (!NSThread.isMainThread || (!DYPlusCachedBool(@"DYYYisEnableFullScreen") && !DYPlusCachedBool(@"DYYYGlassTabBar"))) return native;
    id candidate=DYPlusObjectProperty(plugin,@"roomContainerView");
    UIView *room=[candidate isKindOfClass:UIView.class]?candidate:nil;
    if (room && !room.window && DYPlusUsesNativeVideoDetailLayout(room)) return native;
    UIWindow *window=room.window ?: DYPlusActiveWindow();
    UIView *bar=DYPlusFeedBottomBoundaryView(room.window ? room : window.rootViewController.viewIfLoaded);
    if (!bar || !window) return native;
    CGFloat required=CGRectGetMaxY(window.bounds)-CGRectGetMinY([bar convertRect:bar.bounds toView:window])+DYPlusBottomInformationTopInset;
    // 预加载页也按分页静止坐标预留，不能把下一页的 contentOffset 当成额外高度；
    // 初始建约束时 room.bounds 可能为 CGRectZero，此时保留由 window 计算的 required。
    if (room.window && !CGRectIsEmpty(room.bounds) && DYPlusLivePreviewOwnsView(room)) {
        CGFloat roomRequired=CGRectGetMaxY(room.bounds)-DYPlusFeedBottomBoundaryY(room,bar)+DYPlusBottomInformationTopInset;
        if (isfinite(roomRequired)) required=roomRequired;
    }
    // 原生 bottomOffset: 返回 tabBar 高度（40.7.0 已核对），此处仍返回底部预留量。
    if (!isfinite(required) || required<0 || required>window.bounds.size.height*0.3) return native;
    static char lastLogKey;
    CFTimeInterval now=CACurrentMediaTime();
    if (required>native+0.5 && now-[objc_getAssociatedObject(plugin,&lastLogKey) doubleValue]>2) {
        objc_setAssociatedObject(plugin,&lastLogKey,@(now),OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        DYPlusUILogEvent(@"live_native_inset",@{@"native":@(native),@"required":@(required),@"room_attached":@(room.window!=nil)});
    }
    return MAX(native,required);
}

void DYPlusLivePrepareTextBottomAvoidance(UIView *view) {
    if (!DYPlusInformationGeometryManaged(view)) DYPlusLiveRestoreTarget(view);
}
void DYPlusLiveInformationDidWriteGeometry(UIView *view) {
    if (!DYPlusInformationGeometryManaged(view) || !objc_getAssociatedObject(view,&kOriginalTransformKey)) return;
    NSValue *previous=objc_getAssociatedObject(view,&kAppliedCenterKey);
    CFTimeInterval now=CACurrentMediaTime();
    if (previous && !CGPointEqualToPoint(previous.CGPointValue,view.center)
        && now-[objc_getAssociatedObject(view,&kLiveHostWriteLogKey) doubleValue]>2) {
        objc_setAssociatedObject(view,&kLiveHostWriteLogKey,@(now),OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        DYPlusUILogEvent(@"live_host_write",@{@"id":[NSString stringWithFormat:@"%p",view],@"class":NSStringFromClass(view.class),@"old_center":NSStringFromCGPoint(previous.CGPointValue),@"new_center":NSStringFromCGPoint(view.center),@"frame":NSStringFromCGRect(view.frame)});
    }
    objc_setAssociatedObject(view,&kOriginalTransformKey,[NSValue valueWithCGAffineTransform:DYPlusInformationOriginalTransform(view)],OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(view,&kAppliedTransformKey,[NSValue valueWithCGAffineTransform:view.transform],OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(view,&kAppliedCenterKey,[NSValue valueWithCGPoint:view.center],OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static BOOL DYPlusLiveHostRepositioned(UIView *target) {
    NSValue *center = objc_getAssociatedObject(target, &kAppliedCenterKey);
    NSValue *applied = objc_getAssociatedObject(target, &kAppliedTransformKey);
    return center && applied && CGAffineTransformEqualToTransform(target.transform, applied.CGAffineTransformValue)
        && (fabs(target.center.x - center.CGPointValue.x) > 0.5
            || fabs(target.center.y - center.CGPointValue.y) > 0.5);
}

static void DYPlusLiveRestoreTarget(UIView *target) {
    NSValue *original = objc_getAssociatedObject(target, &kOriginalTransformKey);
    NSValue *applied = objc_getAssociatedObject(target, &kAppliedTransformKey);
    if (!original) return;
    DYPlusForgetExternalInformationGeometry(target);
    BOOL hostRepositioned = DYPlusLiveHostRepositioned(target);
    objc_setAssociatedObject(target, &kOriginalTransformKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(target, &kAppliedTransformKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(target, &kAppliedCenterKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    // 宿主已写入新 transform 时，不能用旧基线覆盖它。
    if (applied && CGAffineTransformEqualToTransform(target.transform, applied.CGAffineTransformValue)) {
        if (hostRepositioned) {
            target.center = CGPointMake(target.center.x + target.transform.tx - original.CGAffineTransformValue.tx,
                                        target.center.y + target.transform.ty - original.CGAffineTransformValue.ty);
        }
        target.transform = original.CGAffineTransformValue;
    }
}

static CGAffineTransform DYPlusLiveBaseline(UIView *target) {
    NSValue *original = objc_getAssociatedObject(target, &kOriginalTransformKey);
    NSValue *applied = objc_getAssociatedObject(target, &kAppliedTransformKey);
    return original && applied && CGAffineTransformEqualToTransform(target.transform, applied.CGAffineTransformValue)
        ? original.CGAffineTransformValue : target.transform;
}

static CGRect DYPlusLiveBaselineRect(UIView *target) {
    CGAffineTransform baseline = DYPlusLiveBaseline(target);
    CGRect rect = [target convertRect:target.bounds toView:target.window];
    // 宿主在保留 transform 时重写 frame：当前显示矩形就是新的宿主布局，
    // 不能再把上一轮位移加回去，否则每次 layout 都会累计上移。
    if (DYPlusLiveHostRepositioned(target)) return rect;
    // 在窗口坐标下扣除自身上次平移，保留父层缩放、宿主新 frame 和字号缩放。
    CGPoint origin = [target.superview convertPoint:CGPointZero toView:target.window];
    CGPoint shifted = [target.superview convertPoint:CGPointMake(target.transform.tx - baseline.tx,
                                                                target.transform.ty - baseline.ty) toView:target.window];
    return CGRectOffset(rect, origin.x - shifted.x, origin.y - shifted.y);
}

static id DYPlusLiveTextValue(UIView *view) {
    for (NSString *key in @[@"text",@"attributedText",@"currentTitle"]) {
        id text=DYPlusObjectProperty(view,key);
        if (([text isKindOfClass:NSString.class] || [text isKindOfClass:NSAttributedString.class]) && [text length]) return text;
    }
    return nil;
}
static BOOL DYPlusLiveHasTextWalk(UIView *root, NSUInteger depth, NSUInteger *remaining) {
    if (!DYPlusLiveTakeWalkStep(remaining)) return NO;
    if (root.hidden || root.alpha<0.01 || root.layer.opacity<0.01) return NO;
    if (DYPlusLiveTextValue(root)) return YES;
    if (!depth || [root isKindOfClass:UIImageView.class] || [root isKindOfClass:UIVisualEffectView.class]) return NO;
    for (UIView *child in root.subviews) {
        if (!*remaining || (gLivePassActive && !gLiveWorkRemaining)) break;
        if (DYPlusLiveHasTextWalk(child,depth-1,remaining)) return YES;
    }
    return NO;
}
static BOOL DYPlusLiveHasText(UIView *root, NSUInteger depth) {
    NSUInteger remaining=256;return DYPlusLiveHasTextWalk(root,depth,&remaining);
}
static BOOL DYPlusLiveContainsMediaWalk(UIView *view, UIView *root, NSUInteger depth, NSUInteger *remaining) {
    if (!DYPlusLiveTakeWalkStep(remaining)) return YES; // 未能证明是纯文字时不移动整个容器。
    if ([NSStringFromClass(view.class) hasPrefix:@"TTMetalView"]) return YES;
    if ([view isKindOfClass:UIImageView.class] && view.bounds.size.width*view.bounds.size.height>root.bounds.size.width*root.bounds.size.height*0.3) return YES;
    if (!depth) return NO;
    for (UIView *child in view.subviews) if (DYPlusLiveContainsMediaWalk(child,root,depth-1,remaining)) return YES;
    return NO;
}
static BOOL DYPlusLiveContainsMedia(UIView *view, UIView *root, NSUInteger depth) {
    NSUInteger remaining=256;return DYPlusLiveContainsMediaWalk(view,root,depth,&remaining);
}

static BOOL DYPlusLiveMuteControl(UIView *view);
static BOOL DYPlusLiveRightInformation(UIView *view) {
    if ([view.accessibilityLabel isEqualToString:@"right"]
        || DYPlusLiveMuteControl(view)) return YES;
    UIViewController *controller = [DYPlusUtils findViewControllerFromView:view];
    return view == DYPlusNamedSubview(controller,@"rightContainerView",controller.viewIfLoaded);
}
static BOOL DYPlusLiveMuteControl(UIView *view) {
    for (NSString *name in @[@"AWELiveCancelMuteAwemeView",@"AFDCancelMuteAwemeView"]) {
        Class cls=NSClassFromString(name);if (cls && [view isKindOfClass:cls]) return YES;
    }
    return NO;
}

static NSMutableArray *gLiveCandidateRows;
static __weak UIView *gLiveDiagnosticRoot;
static BOOL DYPlusLiveReject(NSString **reason,NSString *value) { if (reason) *reason=value;return NO; }
static void DYPlusLiveRecordCandidate(UIView *view,NSString *reason,BOOL accepted) {
    UIView *root=gLiveDiagnosticRoot;
    if (!gLiveCandidateRows || gLiveCandidateRows.count>=20 || !root || view==root) return;
    CGRect rect=[view convertRect:view.bounds toView:root];
    if (CGRectGetMaxY(rect)<root.bounds.size.height*0.5 && ![NSStringFromClass(view.class) containsString:@"LiveStack"]) return;
    [gLiveCandidateRows addObject:@{@"id":[NSString stringWithFormat:@"%p",view],@"class":NSStringFromClass(view.class),
        @"rect":NSStringFromCGRect(rect),@"bounds":NSStringFromCGRect(view.bounds),@"alpha":@(view.alpha),@"hidden":@(view.hidden),
        @"parent":NSStringFromClass(view.superview.class) ?: @"none",@"opacity":@(view.layer.opacity),
        @"accepted":@(accepted),@"reason":reason ?: @"accepted"}];
}
static BOOL DYPlusLiveClassifyView(UIView *view,NSString **reason) {
    if (!view.window || !DYPlusLiveInPreview(view)) return DYPlusLiveReject(reason,@"outside_preview");
    UIView *root=DYPlusLivePreviewRoot(view),*layerContainer=DYPlusLiveLayerContainer(view);
    if (DYPlusLiveMuteControl(view)) return view.bounds.size.height>0 && view.bounds.size.height<root.bounds.size.height*0.25;
    if (CGRectIsEmpty(view.bounds)) return DYPlusLiveReject(reason,@"zero_size_container");
    if (view==root || view==layerContainer || view==DYPlusNamedSubview(layerContainer,@"controlContainer",root)) return DYPlusLiveReject(reason,@"page_or_control_layer");
    if (DYPlusLiveContainsMedia(view,root,7)) return DYPlusLiveReject(reason,@"media_or_walk_limit");
    if (objc_getAssociatedObject(view,&kOriginalTransformKey)) return YES;
    UIViewController *controller=[DYPlusUtils findViewControllerFromView:view];
    BOOL documented=[objc_getAssociatedObject(view,&kDocumentedFooterKey) boolValue]
        || view==DYPlusNamedSubview(layerContainer,@"leftContainer",root) || view==DYPlusNamedSubview(layerContainer,@"bottomContainer",root)
        || view==DYPlusNamedSubview(controller,@"leftContainerView",controller.viewIfLoaded)
        || view==DYPlusNamedSubview(controller,@"bottomContainerView",controller.viewIfLoaded);
    if (documented) objc_setAssociatedObject(view,&kDocumentedFooterKey,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    CGRect rect=DYPlusLiveContentRect(view,root,8);
    if (CGRectIsNull(rect)) return DYPlusLiveReject(reason,@"no_visible_content");
    CGFloat height=root.bounds.size.height,width=root.bounds.size.width;
    Class stackClass=NSClassFromString(@"AWEElementStackView"),liveStackClass=NSClassFromString(@"IESLiveStackView");
    BOOL namedStack=stackClass && [view isKindOfClass:stackClass];
    // 真机的作者/标题信息使用 UIStackView 子类，起点可高于原先 78% 的兜底线。
    // 只认底部靠左的信息栈，中心“进入直播间”等控件不纳入整组上移。
    BOOL nativeLiveStack=liveStackClass && [view isKindOfClass:liveStackClass]
        && CGRectGetMinX(rect)<width*0.2 && CGRectGetMaxY(rect)>height*0.65;
    BOOL plain=![view isKindOfClass:UILabel.class] && ![view isKindOfClass:UITextView.class]
        && ![view isKindOfClass:UIImageView.class] && ![view isKindOfClass:UIControl.class]
        && ![view isKindOfClass:UIVisualEffectView.class] && ![NSStringFromClass(view.class) containsString:@"Label"];
    BOOL bottom=CGRectGetMinY(rect)>=height*0.78 && CGRectGetHeight(rect)<height*0.25;
    BOOL bottomPlain=plain && bottom && CGRectGetWidth(rect)>width*0.35;
    if (DYPlusLiveRightInformation(view)) return !CGRectIsEmpty(view.bounds) && ([view isKindOfClass:UIControl.class] || DYPlusLiveHasText(view,6));
    BOOL textLeaf=DYPlusLiveTextValue(view)!=nil && bottom;
    BOOL textControl=[view isKindOfClass:UIControl.class] && bottom && DYPlusLiveHasText(view,6);
    if (!namedStack && !nativeLiveStack && !documented && !bottomPlain && !textLeaf && !textControl) return DYPlusLiveReject(reason,@"unrecognized_footer");
    if (height<=0 || CGRectGetMinY(rect)<height*0.45 || CGRectGetHeight(rect)>=height*0.45) return DYPlusLiveReject(reason,@"outside_footer_geometry");
    return documented || DYPlusLiveHasText(view,8) || DYPlusLiveReject(reason,@"no_text");
}
static BOOL DYPlusLiveIsTextStack(UIView *view) {
    NSString *reason=nil;BOOL accepted=DYPlusLiveClassifyView(view,&reason);
    DYPlusLiveRecordCandidate(view,reason,accepted);return accepted;
}

BOOL DYPlusLiveBottomAvoidanceHandlesView(UIView *view) {
    // 不能仅因祖先是四层容器就声称文字已处理；标题栈也可能位于控制层之外。
    for (UIView *node = view; node; node = node.superview) {
        if (objc_getAssociatedObject(node, &kOriginalTransformKey)) return YES;
    }
    return DYPlusLiveIsTextStack(view) && DYPlusLiveBottomBar(view) != nil;
}

static void DYPlusLiveAvoidBottom(UIView *target, UIView *bar, CGFloat lift) {
    if (!target.superview || !bar || (!DYPlusLiveViewVisible(target) && !DYPlusLiveContentOnActivePage(target))) {
        DYPlusLiveRestoreTarget(target);
        return;
    }
    CGRect rect = DYPlusLiveBaselineRect(target);
    if (CGRectIsEmpty(CGRectIntersection(rect, target.window.bounds)) && !DYPlusLiveContentOnActivePage(target)) {
        DYPlusLiveRestoreTarget(target);
        return;
    }
    CGRect barRect = [bar convertRect:bar.bounds toView:target.window];
    if (CGRectGetMaxX(rect) <= CGRectGetMinX(barRect) || CGRectGetMinX(rect) >= CGRectGetMaxX(barRect)) {
        DYPlusLiveRestoreTarget(target);
        return;
    }
    if (fabs(lift) < 0.5 || !isfinite(lift)) {
        DYPlusLiveRestoreTarget(target);
        return;
    }
    CGAffineTransform baseline = DYPlusLiveBaseline(target);
    DYPlusBeginExternalInformationWrite();
    if (DYPlusLiveHostRepositioned(target)) {
        target.center = CGPointMake(target.center.x + target.transform.tx - baseline.tx,
                                    target.center.y + target.transform.ty - baseline.ty);
    }
    CGPoint origin = [target.window convertPoint:CGPointZero toView:target.superview];
    CGPoint shifted = [target.window convertPoint:CGPointMake(0, -lift) toView:target.superview];
    CGAffineTransform wanted = baseline;
    wanted.tx += shifted.x - origin.x;
    wanted.ty += shifted.y - origin.y;
    NSValue *lastCenter = objc_getAssociatedObject(target, &kAppliedCenterKey);
    NSValue *lastApplied = objc_getAssociatedObject(target, &kAppliedTransformKey);
    if (lastCenter && lastApplied && CGPointEqualToPoint(target.center, lastCenter.CGPointValue)
        && CGAffineTransformEqualToTransform(target.transform, wanted)
        && CGAffineTransformEqualToTransform(lastApplied.CGAffineTransformValue, wanted)) {
        DYPlusEndExternalInformationWrite(); return;
    }
    objc_setAssociatedObject(target, &kOriginalTransformKey, [NSValue valueWithCGAffineTransform:baseline], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(target, &kAppliedTransformKey, [NSValue valueWithCGAffineTransform:wanted], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [UIView performWithoutAnimation:^{
        if (!CGAffineTransformEqualToTransform(target.transform, wanted)) target.transform = wanted;
    }];
    objc_setAssociatedObject(target, &kAppliedCenterKey, [NSValue valueWithCGPoint:target.center], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    DYPlusTrackExternalInformationGeometry(target,baseline,wanted);
    DYPlusEndExternalInformationWrite();
}

void DYPlusLiveApplyTextBottomAvoidance(UIView *view) {
    if (!DYPlusLiveIsTextStack(view)) {
        DYPlusLiveRestoreTarget(view);
        return;
    }
    if (!gLiveTextStacks) gLiveTextStacks = [NSHashTable weakObjectsHashTable];
    [gLiveTextStacks addObject:view];
    DYPlusLiveSyncInformation(DYPlusLivePreviewRoot(view));
}

static void DYPlusLiveCollectTextStacks(UIView *root, NSUInteger depth, NSUInteger *budget, NSMutableArray<UIView *> *members) {
    if (!root || !*budget || (gLivePassActive && !gLiveWorkRemaining)) return;
    if (root.hidden || root.alpha<0.01 || root.layer.opacity<0.01
        || [root isKindOfClass:UIImageView.class] || [root isKindOfClass:UIVisualEffectView.class]
        || [NSStringFromClass(root.class) hasPrefix:@"TTMetalView"]) {
        DYPlusLiveRecordCandidate(root,@"hidden_or_render_layer",NO);return;
    }
    --*budget;
    if (DYPlusLiveIsTextStack(root)) {
        [members addObject:root];
        return;
    }
    if (!depth) return;
    for (UIView *child in root.subviews.reverseObjectEnumerator) DYPlusLiveCollectTextStacks(child, depth - 1, budget, members);
}

static CGRect DYPlusLiveContentRectWalk(UIView *view, UIView *root, NSUInteger depth, NSUInteger *remaining) {
    if (!DYPlusLiveTakeWalkStep(remaining)) return CGRectNull;
    if (view.hidden || view.alpha < 0.01 || view.layer.opacity < 0.01 || (CGRectIsEmpty(view.bounds) && !view.subviews.count)) return CGRectNull;
    // 具名 footer 的紧凑原生框包含自绘文字/图标；无须猜测每个内部 label 的实现。
    if ([objc_getAssociatedObject(view,&kDocumentedFooterKey) boolValue]
        && view.bounds.size.height<root.bounds.size.height*0.35 && !DYPlusLiveHasText(view,6))
        return [view convertRect:view.bounds toView:root];
    if (DYPlusLiveTextValue(view) || DYPlusLiveRightInformation(view)) return [view convertRect:view.bounds toView:root];
    if ([view isKindOfClass:UIImageView.class]) {
        return view.bounds.size.width<root.bounds.size.width*0.5 && view.bounds.size.height<root.bounds.size.height*0.2
            ? [view convertRect:view.bounds toView:root] : CGRectNull;
    }
    if (!depth || [view isKindOfClass:UILabel.class] || [view isKindOfClass:UITextView.class]
        || [view isKindOfClass:UIVisualEffectView.class] || [NSStringFromClass(view.class) hasPrefix:@"TTMetalView"]) return CGRectNull;
    CGRect content = CGRectNull;
    for (UIView *child in view.subviews) {
        if (!*remaining || (gLivePassActive && !gLiveWorkRemaining)) break;
        CGRect rect = DYPlusLiveContentRectWalk(child, root, depth - 1, remaining);
        if (!CGRectIsNull(rect)) content = CGRectIsNull(content) ? rect : CGRectUnion(content, rect);
    }
    return content;
}
static CGRect DYPlusLiveContentRect(UIView *view, UIView *root, NSUInteger depth) {
    NSUInteger remaining=512;
    CGRect content=DYPlusLiveContentRectWalk(view,root,depth,&remaining);
    return remaining ? content : CGRectNull; // 部分测量不能作为最终底边。
}

static void DYPlusLiveSyncInformationPass(UIView *root) {
    if (!gLivePreviewRoots) gLivePreviewRoots = [NSHashTable weakObjectsHashTable];
    [gLivePreviewRoots addObject:root];
    if (DYPlusMediaLayoutSuspended()) return;
    UIViewController *owner=[DYPlusUtils findViewControllerFromView:root];
    id interaction = DYPlusObjectProperty(owner,@"interactionController");
    UIView *interactionView=DYPlusObjectProperty(interaction,@"viewIfLoaded");
    if (![interactionView isKindOfClass:UIView.class]) interactionView=nil;
    if (interactionView && interactionView != root && interactionView.window == root.window) {
        if (!gLiveLinkedRoots) gLiveLinkedRoots = [NSMapTable weakToWeakObjectsMapTable];
        [gLiveLinkedRoots setObject:root forKey:interactionView];
    }
    NSMutableArray<UIView *> *members = [NSMutableArray array];
    NSUInteger budget = 240;
    // 先走已知信息容器，视频/装饰树不能消耗完底部文字的扫描预算。
    UIView *stream=DYPlusObjectProperty(owner,@"streamView");
    if (![stream isKindOfClass:UIView.class]) stream=nil;
    id plugin=DYPlusObjectProperty(owner,@"containerPlugin");
    for (id source in @[stream ?: NSNull.null, root, owner ?: NSNull.null, interaction ?: NSNull.null,plugin ?: NSNull.null]) {
        for (NSString *key in @[@"leftContainer",@"bottomContainer",@"leftContainerView",@"bottomContainerView",@"interactBottomContainer"]) {
            id candidate=DYPlusObjectProperty(source,key);
            if (![candidate isKindOfClass:UIView.class] || candidate==root
                || (![(UIView *)candidate isDescendantOfView:root] && ![(UIView *)candidate isDescendantOfView:interactionView])) continue;
            objc_setAssociatedObject(candidate,&kDocumentedFooterKey,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            NSUInteger seedBudget=100;
            DYPlusLiveCollectTextStacks(candidate,8,&seedBudget,members);
        }
    }
    DYPlusLiveCollectTextStacks(root, 8, &budget, members);
    if (interactionView && ![interactionView isDescendantOfView:root] && interactionView.window == root.window) {
        DYPlusLiveCollectTextStacks(interactionView,8,&budget,members);
    }
    if (!gLiveWorkRemaining) return; // 预算耗尽时保留已应用的稳定布局。
    NSMutableArray *unique=[NSMutableArray array];
    for (UIView *candidate in members) if (![unique containsObject:candidate]) [unique addObject:candidate];
    NSIndexSet *nested=[unique indexesOfObjectsPassingTest:^BOOL(UIView *candidate,NSUInteger index,BOOL *stop) {
        for (UIView *other in unique) if (candidate!=other && [candidate isDescendantOfView:other]) return YES;
        return NO;
    }];
    [unique removeObjectsAtIndexes:nested];members=unique;
    UIView *bar = DYPlusLiveBottomBar(root);
    CGFloat boundary = DYPlusFeedBottomBoundaryY(root, bar);
    for (UIView *member in gLiveTextStacks.allObjects) {
        if ([member isDescendantOfView:root] && ![members containsObject:member]) DYPlusLiveRestoreTarget(member);
    }
    CGFloat bottom = -CGFLOAT_MAX;
    NSMutableArray<UIView *> *visible = [NSMutableArray array];
    // 作者和标题/附加信息共享一次位移，保留字号、原生间距以及两块容器之间的关系。
    for (UIView *member in members) {
        if (!gLiveTextStacks) gLiveTextStacks = [NSHashTable weakObjectsHashTable];
        [gLiveTextStacks addObject:member];
        CGRect content = DYPlusLiveContentRect(member, root, 6);
        CGRect current = [member convertRect:member.bounds toView:root];
        CGRect baseline = [member.window convertRect:DYPlusLiveBaselineRect(member) toView:root];
        if (!CGRectIsNull(content) && (DYPlusLiveViewVisible(member) || DYPlusLiveContentOnActivePage(member))) {
            content = CGRectOffset(content, baseline.origin.x-current.origin.x, baseline.origin.y-current.origin.y);
            if (!DYPlusLiveRightInformation(member)) bottom = MAX(bottom, CGRectGetMaxY(content));
            [visible addObject:member];
        } else {
            CGRect windowRect = [member convertRect:member.bounds toView:member.window];
            BOOL offscreen = !member.window || CGRectIsEmpty(CGRectIntersection(windowRect,member.window.bounds));
            if (offscreen || !DYPlusInformationGeometryManaged(member)) DYPlusLiveRestoreTarget(member);
        }
    }
    CGFloat delta = isfinite(boundary) && bottom > -CGFLOAT_MAX && !DYPlusMediaLayoutSuspended()
        && CGAffineTransformIsIdentity(root.transform) ? MIN(0.0,boundary-DYPlusBottomInformationTopInset-bottom) : NAN;
    if (!gLiveWorkRemaining) return;
    if (bottom == -CGFLOAT_MAX && isfinite(boundary)) DYPlusLiveRetryMissingContent(root);
    for (UIView *member in visible) {
        CGFloat memberDelta = delta;
        if (DYPlusLiveRightInformation(member)) {
            CGRect content = DYPlusLiveContentRect(member,root,6);
            if (CGRectIsNull(content)) continue;
            CGRect current = [member convertRect:member.bounds toView:root];
            CGRect baseline = [member.window convertRect:DYPlusLiveBaselineRect(member) toView:root];
            memberDelta = MIN(0.0,boundary-DYPlusRightInteractionTopInset-CGRectGetMaxY(CGRectOffset(content,baseline.origin.x-current.origin.x,baseline.origin.y-current.origin.y)));
        }
        if (!isfinite(memberDelta)) { DYPlusLiveRestoreTarget(member); continue; }
        CGPoint origin = [root convertPoint:CGPointZero toView:root.window];
        CGPoint shifted = [root convertPoint:CGPointMake(0, memberDelta) toView:root.window];
        CGRect before=[member convertRect:member.bounds toView:root];
        DYPlusLiveAvoidBottom(member, bar, origin.y-shifted.y);
        CFTimeInterval now=CACurrentMediaTime();
        if (now-[objc_getAssociatedObject(member,&kLivePlacementLogKey) doubleValue]>2) {
            objc_setAssociatedObject(member,&kLivePlacementLogKey,@(now),OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            CALayer *presentation=member.layer.presentationLayer,*rootPresentation=root.layer.presentationLayer;
            NSString *shown=(presentation && rootPresentation)?NSStringFromCGRect([presentation convertRect:presentation.bounds toLayer:rootPresentation]):@"unavailable";
            DYPlusUILogEvent(@"live_placement",@{@"id":[NSString stringWithFormat:@"%p",member],@"class":NSStringFromClass(member.class),@"before":NSStringFromCGRect(before),@"after":NSStringFromCGRect([member convertRect:member.bounds toView:root]),@"presentation":shown,@"delta":@(memberDelta),@"boundary":@(boundary)});
        }
    }
    CFTimeInterval now=CACurrentMediaTime();
    if (now-[objc_getAssociatedObject(root,&kLiveLogTimeKey) doubleValue]>2) {
        objc_setAssociatedObject(root,&kLiveLogTimeKey,@(now),OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        NSMutableArray *targets=[NSMutableArray array];
        for (UIView *member in visible) {
            if (targets.count==6) break;
            [targets addObject:@{@"class":NSStringFromClass(member.class),@"rect":NSStringFromCGRect([member convertRect:member.bounds toView:root]),@"mute":@(DYPlusLiveMuteControl(member))}];
        }
        DYPlusUILogEvent(@"live_layout",@{@"owner":NSStringFromClass(owner.class) ?: @"none",@"root":NSStringFromCGRect(root.bounds),@"boundary":isfinite(boundary)?@(boundary):NSNull.null,@"lift":isfinite(delta)?@(delta):NSNull.null,@"remaining":@(gLiveWorkRemaining),@"targets":targets});
    }
}

static void DYPlusLiveSyncInformation(UIView *root) {
    // 缓存页与隐藏页不能随底栏每次布局整棵重扫；重新出现时原生布局入口补齐。
    if (!root || !NSThread.isMainThread || gLivePassActive || !DYPlusLiveViewVisible(root)) return;
    gLivePassActive=YES;gLiveWorkRemaining=kLiveWorkLimit;
    CFTimeInterval start=CACurrentMediaTime();
    NSUInteger activity=DYPlusUILogBeginActivity("live.sync");
    if (start-[objc_getAssociatedObject(root,&kLiveDetailTimeKey) doubleValue]>5) {
        objc_setAssociatedObject(root,&kLiveDetailTimeKey,@(start),OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        gLiveCandidateRows=[NSMutableArray array];gLiveDiagnosticRoot=root;
    }
    @try { DYPlusLiveSyncInformationPass(root); }
    @finally {
        gLivePassActive=NO;
        DYPlusUILogEndActivity(activity);
        for (NSUInteger i=0;i<gLiveCandidateRows.count;i+=3) {
            DYPlusUILogEvent(@"live_candidates",@{@"root":[NSString stringWithFormat:@"%p",root],@"batch":@(i/3),@"rows":[gLiveCandidateRows subarrayWithRange:NSMakeRange(i,MIN(3,gLiveCandidateRows.count-i))]});
        }
        gLiveCandidateRows=nil;gLiveDiagnosticRoot=nil;
        if (start-[objc_getAssociatedObject(root,&kLiveScanLogTimeKey) doubleValue]>3) {
            objc_setAssociatedObject(root,&kLiveScanLogTimeKey,@(start),OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            DYPlusUILogEvent(@"live_scan",@{@"root":NSStringFromClass(root.class),@"owner":NSStringFromClass([DYPlusUtils findViewControllerFromView:root].class) ?: @"none",@"remaining":@(gLiveWorkRemaining),@"duration_ms":@((CACurrentMediaTime()-start)*1000),@"bar_found":@(DYPlusLiveBottomBar(root)!=nil)});
        }
    }
}

void DYPlusLiveRefreshBottomAvoidance(void) {
    if (gSyncing) return;
    gSyncing = YES;
    @try {
        NSHashTable<UIView *> *roots = [NSHashTable hashTableWithOptions:NSPointerFunctionsObjectPointerPersonality];
        for (UIView *root in gLivePreviewRoots.allObjects) [roots addObject:root];
        for (UIView *container in gLiveContainers.allObjects) {
            UIView *root = DYPlusLivePreviewRoot(container);
            if (root) [roots addObject:root];
        }
        for (UIView *stack in gLiveTextStacks.allObjects) {
            UIView *root = DYPlusLivePreviewRoot(stack);
            if (root) [roots addObject:root];
            else DYPlusLiveRestoreTarget(stack);
        }
        for (UIView *root in roots) DYPlusLiveSyncInformation(root);
    } @finally { gSyncing = NO; }
}

void DYPlusLiveRefreshForInteractionView(UIView *view) {
    if (!view || !NSThread.isMainThread) return;
    UIView *root=DYPlusLivePreviewRoot(view);
    if (root) DYPlusLiveSyncInformation(root);
    else {
        for (UIView *member in gLiveTextStacks.allObjects) if ([member isDescendantOfView:view]) DYPlusLiveRestoreTarget(member);
        if (DYPlusLiveMuteControl(view) && CACurrentMediaTime()-[objc_getAssociatedObject(view,&kLiveLogTimeKey) doubleValue]>3) {
            objc_setAssociatedObject(view,&kLiveLogTimeKey,@(CACurrentMediaTime()),OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            NSMutableArray *chain=[NSMutableArray array];
            for (UIView *node=view;node && chain.count<8;node=node.superview) [chain addObject:NSStringFromClass(node.class)];
            DYPlusUILogEvent(@"live_root_missing",@{@"chain":chain,@"frame":NSStringFromCGRect(view.frame)});
        }
    }
}

static void DYPlusLiveScheduleNativeLayout(UIView *view);

void DYPlusLiveScheduleForView(UIView *view) {
    if (!view || !NSThread.isMainThread) return;
    if (DYPlusLivePreviewRoot(view)) {
        DYPlusLiveScheduleNativeLayout(view);
    } else {
        for (UIView *member in gLiveTextStacks.allObjects) {
            if ([member isDescendantOfView:view]) DYPlusLiveRestoreTarget(member);
        }
    }
}

static void DYPlusLiveRegisterFooter(id component) {
    UIView *view=DYPlusObjectProperty(component,@"containerView");
    if (![view isKindOfClass:UIView.class]) return;
    objc_setAssociatedObject(view,&kDocumentedFooterKey,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    DYPlusLiveScheduleNativeLayout(view);
}

static void DYPlusLiveScheduleNativeLayout(UIView *view) {
    if (!NSThread.isMainThread || gLivePassActive) return;
    UIView *root=DYPlusLivePreviewRoot(view);
    if (!root) {if (objc_getAssociatedObject(view,&kOriginalTransformKey)) DYPlusLiveRestoreTarget(view);return;}
    static NSHashTable *pendingRoots;static BOOL pending;
    if (!pendingRoots) pendingRoots=[NSHashTable weakObjectsHashTable];
    [pendingRoots addObject:root];
    if (pending) return;
    pending=YES;
    dispatch_async(dispatch_get_main_queue(),^{
        NSArray *roots=pendingRoots.allObjects;[pendingRoots removeAllObjects];
        @try {for (UIView *candidate in roots) DYPlusLiveSyncInformation(candidate);}
        @finally {pending=NO;}
    });
}

#ifndef DYPLUS_LIVE_AVOIDANCE_TEST
@interface DYPlusNativeLiveContainerPlugin : NSObject @end
%group DYPlusNativeLiveBottomInset
%hook DYPlusNativeLiveContainerPlugin
- (CGFloat)bottomOffset:(id)context {
    CGFloat native=%orig(context);
    return DYPlusLiveNativeBottomOffset(self,native);
}
%end
%end
@interface DYPlusLiveLayoutContainer : UIView @end
%group DYPlusLiveLayoutContainerUpdates
%hook DYPlusLiveLayoutContainer
- (void)layoutSubviews {
    %orig;
    DYPlusLiveScheduleNativeLayout(self);
}
- (void)didMoveToWindow {
    %orig;
    DYPlusLiveScheduleNativeLayout(self);
}
%end
%end
@interface DYPlusLiveInformationStack : UIStackView @end
%group DYPlusLiveInformationStackUpdates
%hook DYPlusLiveInformationStack
- (void)layoutSubviews {
    %orig;
    DYPlusLiveScheduleNativeLayout(self);
}
- (void)updateConstraints {
    %orig;
    DYPlusLiveScheduleNativeLayout(self);
}
- (void)didMoveToWindow {
    %orig;
    DYPlusLiveScheduleNativeLayout(self);
}
- (void)setHidden:(BOOL)hidden {
    BOOL changed=((UIView *)self).hidden!=hidden;
    %orig(hidden);
    if (changed) DYPlusLiveScheduleNativeLayout(self);
}
- (void)setAlpha:(CGFloat)alpha {
    BOOL changed=((UIView *)self).alpha!=alpha;
    %orig(alpha);
    if (changed) DYPlusLiveScheduleNativeLayout(self);
}
%end
%end
@interface AWELivePreStreamLeftContainer : NSObject @end
@interface AWELivePreStreamBottomContainer : NSObject @end
@interface AWELiveCancelMuteAwemeView : UIView @end
%group DYPlusLiveFooterSetup
%hook AWELivePreStreamLeftContainer
- (void)setupLeftContainer {
    %orig;
    DYPlusLiveRegisterFooter(self);
}
- (void)updateContainerViewAlpha {
    %orig;
    DYPlusLiveRegisterFooter(self);
}
%end
%hook AWELivePreStreamBottomContainer
- (void)setupBottomContainer {
    %orig;
    DYPlusLiveRegisterFooter(self);
}
- (void)updateContainerViewAlpha {
    %orig;
    DYPlusLiveRegisterFooter(self);
}
%end
%end
%group DYPlusLiveMuteLayout
%hook AWELiveCancelMuteAwemeView
- (void)layoutSubviews {
    %orig;
    DYPlusLiveScheduleNativeLayout(self);
}
- (void)didMoveToWindow {
    %orig;
    if (self.window) DYPlusLiveScheduleNativeLayout(self);
}
%end
%end
@interface AWELivePreStreamView : UIView
@end
%group DYPlusLegacyLivePreview
%hook AWELivePreStreamView
- (void)layoutSubviews {
    %orig;
    [gLiveContainers addObject:self];
    DYPlusLiveScheduleNativeLayout(self);
}
- (void)didMoveToWindow {
    %orig;
    if (self.window) [gLiveContainers addObject:self];
    DYPlusLiveScheduleNativeLayout(self);
}
%end
%end

%group DYPlusLiveNativeRefresh
%hook AWELivePreStream4LayerContainerView
- (void)refreshLayout:(NSInteger)reason {
    %orig(reason);
    DYPlusLiveScheduleNativeLayout(self);
}
%end
%end

%hook AWELivePreStream4LayerContainerView
- (void)layoutSubviews {
    %orig;
    [gLiveContainers addObject:self];
    DYPlusLiveScheduleNativeLayout(self);
}
- (void)didMoveToWindow {
    %orig;
    if (self.window) [gLiveContainers addObject:self];
    else [gLiveContainers removeObject:self];
    DYPlusLiveScheduleNativeLayout(self);
}
%end

// 新版标题/作者栈可能是四层容器的兄弟节点；在直播预览控制器完成布局后补齐。
%hook AWELiveNewPreStreamViewController
- (void)viewDidAppear:(BOOL)animated {
    %orig(animated);
    DYPlusLiveScheduleNativeLayout(self.viewIfLoaded);
}
- (void)viewWillLayoutSubviews {
    %orig;
}
- (void)viewDidLayoutSubviews {
    %orig;
    DYPlusLiveScheduleNativeLayout(self.viewIfLoaded);
}
%end

%ctor {
    gLiveContainers = [NSHashTable weakObjectsHashTable];
    gLiveTextStacks = [NSHashTable weakObjectsHashTable];
    %init;
    Class plugin=NSClassFromString(@"AWELivePreStreamContainerPlugin");
    Method offset=class_getInstanceMethod(plugin,@selector(bottomOffset:));
    if (offset && strcmp(method_getTypeEncoding(offset),"d24@0:8@16")==0) %init(DYPlusNativeLiveBottomInset,DYPlusNativeLiveContainerPlugin=plugin);
    Class liveLayout=NSClassFromString(@"IESLiveLayoutContainerView");
    if (liveLayout && [liveLayout isSubclassOfClass:UIView.class]) %init(DYPlusLiveLayoutContainerUpdates,DYPlusLiveLayoutContainer=liveLayout);
    Class infoStack=NSClassFromString(@"IESLiveStackView");
    if (infoStack && [infoStack isSubclassOfClass:UIStackView.class]) %init(DYPlusLiveInformationStackUpdates,DYPlusLiveInformationStack=infoStack);
    Method left=class_getInstanceMethod(NSClassFromString(@"AWELivePreStreamLeftContainer"),@selector(setupLeftContainer));
    Method bottom=class_getInstanceMethod(NSClassFromString(@"AWELivePreStreamBottomContainer"),@selector(setupBottomContainer));
    Method leftAlpha=class_getInstanceMethod(NSClassFromString(@"AWELivePreStreamLeftContainer"),@selector(updateContainerViewAlpha));
    Method bottomAlpha=class_getInstanceMethod(NSClassFromString(@"AWELivePreStreamBottomContainer"),@selector(updateContainerViewAlpha));
    if (left && bottom && leftAlpha && bottomAlpha && strcmp(method_getTypeEncoding(left),"v16@0:8")==0
        && strcmp(method_getTypeEncoding(bottom),"v16@0:8")==0 && strcmp(method_getTypeEncoding(leftAlpha),"v16@0:8")==0
        && strcmp(method_getTypeEncoding(bottomAlpha),"v16@0:8")==0) %init(DYPlusLiveFooterSetup);
    Class mute=NSClassFromString(@"AWELiveCancelMuteAwemeView");
    if (mute && [mute isSubclassOfClass:UIView.class]) %init(DYPlusLiveMuteLayout);
    Class legacy = NSClassFromString(@"AWELivePreStreamView");
    if (legacy && [legacy isSubclassOfClass:UIView.class]) %init(DYPlusLegacyLivePreview);
    Method refresh = class_getInstanceMethod(NSClassFromString(@"AWELivePreStream4LayerContainerView"), @selector(refreshLayout:));
    if (refresh && strcmp(method_getTypeEncoding(refresh), "v24@0:8q16") == 0) %init(DYPlusLiveNativeRefresh);
    [[NSNotificationCenter defaultCenter] addObserverForName:@"DYYYSettingChanged"
        object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *note) {
            DYPlusLiveRefreshBottomAvoidance();
        }];
}
#endif
