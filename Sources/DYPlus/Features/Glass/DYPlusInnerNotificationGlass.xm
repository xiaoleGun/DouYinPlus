//
//  DYPlusInnerNotificationGlass.xm
//  应用内通知横幅：白卡片换成系统液态玻璃，回复键走官方玻璃按钮，角标改成正圆玻璃。
//  只藏私信副标题里的「私信了你:」；其它文字不接管。
//

#import "Integration/Headers/DYPlusAwemeHeaders.h"
#import "Core/UI/DYPlusGlass.h"
#import "Core/Utilities/DYPlusUtils.h"

#import <objc/runtime.h>

static const CGFloat kDYPlusNotiNativeCorner = 12.0;
static const NSInteger kDYPlusNotiCornerDefault = 100;
static NSString *const kDYPlusNotiHintPrefix = @"私信了你";

static char kSlotColorKey;
static char kSlotGlassKey;
static char kSlotMarkedKey;
static char kSlotSelfKey;
static char kSurfaceListKey;
static char kSurfaceColorKey;
static char kSurfaceHiddenKey;
static char kGlassMaterializingKey;
static char kCornerRadiusKey;
static char kCornerConfigKey;
static char kAppliedCornerKey;
static char kActionConfigKey;
static char kActionColorKey;
static char kActionTitleKey;
static char kActionAttrTitleKey;
static char kActionForegroundKey;
static char kActionClearKey;
static char kBadgeColorKey;
static char kBadgeGlassKey;
static char kHintHiddenKey;
static char kInkOriginalKey;
static char kInkAppliedKey;

static NSHashTable *gGlassCarriers;
static NSHashTable<AWEInnerNotificationContainerView *> *gContainers;
static NSHashTable<AWEInnerPushCommonView *> *gCommonViews;
static BOOL gEverAttached = NO;
static BOOL gInkReapplying = NO;
static __weak UIWindowScene *gObservedScene = nil;
static UIUserInterfaceStyle gGlassStyle = UIUserInterfaceStyleUnspecified;

static UIView *DYPlusNotiSlot(AWEInnerNotificationContainerView *container);
static void DYPlusNotiApplyInkText(UIView *root, BOOL clear, UIUserInterfaceStyle style);
static void DYPlusNotiRestoreInkText(UIView *root);

#pragma mark - 开关与材质

static BOOL DYPlusNotiEnabled(void) {
    return DYPlusGlassOSAvailable() && DYPlusPrefBool(DYPlusKeyInnerNotiGlass);
}

static BOOL DYPlusNotiUsesClear(void) {
    return NO; // 透明度/色调交给系统，不读取旧 Clear 覆盖键。
}

// 未写过键时保持胶囊（100），与 beta7 观感一致。
static CGFloat DYPlusNotiCornerProgress(void) {
    NSNumber *stored = [NSUserDefaults.standardUserDefaults objectForKey:DYPlusKeyInnerNotiCorner];
    NSInteger percent = stored ? stored.integerValue : kDYPlusNotiCornerDefault;
    if (percent < 0) percent = 0;
    if (percent > 100) percent = 100;
    return percent / 100.0;
}

static BOOL DYPlusNotiColorOpaque(UIColor *color) {
    return color && CGColorGetAlpha(color.CGColor) >= 0.99;
}

static void DYPlusNotiApplyStyle(UIUserInterfaceStyle style, BOOL animated) API_AVAILABLE(ios(26.0)) {
    if (style == UIUserInterfaceStyleUnspecified) return;
    gGlassStyle = style;
    if (!DYPlusNotiEnabled()) return;
    BOOL clear = DYPlusNotiUsesClear();
    for (AWEInnerPushCommonView *common in gCommonViews.allObjects) {
        DYPlusNotiApplyInkText(common, clear, style);
    }
    for (AWEInnerNotificationContainerView *container in gContainers.allObjects) {
        DYPlusNotiApplyInkText(DYPlusNotiSlot(container), clear, style);
    }
    BOOL needs = NO;
    for (UIVisualEffectView *glass in gGlassCarriers.allObjects) {
        if (DYPlusGlassNeedsUpdate(glass, clear, style)) {
            needs = YES;
            break;
        }
    }
    if (!needs) return;

    DYPlusGlassRunAnimation(nil, animated, ^{
        for (UIVisualEffectView *glass in gGlassCarriers.allObjects) {
            glass.overrideUserInterfaceStyle = DYPlusGlassOverrideStyle(clear, style);
            if (!glass.effect || !DYPlusGlassNeedsUpdate(glass, clear, style)) continue;
            DYPlusGlassInstallEffect(glass, DYPlusGlassMakeEffect(clear, style, YES), clear, style);
        }
    });
}

static void DYPlusNotiObserveStyle(UIView *host) API_AVAILABLE(ios(26.0)) {
    UIWindowScene *scene = host.window.windowScene;
    if (!scene || scene == gObservedScene) return;
    gObservedScene = scene;
    [scene registerForTraitChanges:@[ UITraitUserInterfaceStyle.class ]
                       withHandler:^(UIWindowScene *changed, __unused UITraitCollection *previous) {
        DYPlusNotiApplyStyle(changed.traitCollection.userInterfaceStyle, YES);
    }];
}

static BOOL DYPlusNotiRectUsable(CGRect rect) {
    return CGRectGetWidth(rect) >= 8.0 && CGRectGetHeight(rect) >= 8.0;
}

// 0 尺寸写入 UIGlassEffect 不会建材质层，之后只改 frame 补不回来。
static void DYPlusNotiPlaceGlass(UIVisualEffectView *glass, UIView *slot) {
    if (!glass || !slot) return;
    BOOL wasEmpty = !DYPlusNotiRectUsable(glass.bounds);
    if (!CGRectEqualToRect(glass.frame, slot.bounds)) glass.frame = slot.bounds;
    DYPlusGlassEnsureBackmost(slot, glass);
    if (wasEmpty && DYPlusNotiRectUsable(glass.bounds) && glass.effect) {
        glass.effect = nil;
        objc_setAssociatedObject(glass, &kGlassMaterializingKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

static void DYPlusNotiMaterialize(UIVisualEffectView *glass) API_AVAILABLE(ios(26.0)) {
    if (!glass || !DYPlusNotiRectUsable(glass.bounds) || glass.effect
        || [objc_getAssociatedObject(glass, &kGlassMaterializingKey) boolValue]) {
        return;
    }
    objc_setAssociatedObject(glass, &kGlassMaterializingKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    DYPlusGlassRunAnimation(nil, YES, ^{
        if (!glass.superview || !DYPlusNotiEnabled()) {
            objc_setAssociatedObject(glass, &kGlassMaterializingKey,
                                     nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            return;
        }
        UIUserInterfaceStyle style = gGlassStyle;
        if (style == UIUserInterfaceStyleUnspecified) style = DYPlusGlassStyleForView(glass);
        BOOL clear = DYPlusNotiUsesClear();
        glass.overrideUserInterfaceStyle = DYPlusGlassOverrideStyle(clear, style);
        DYPlusGlassInstallEffect(glass, DYPlusGlassMakeEffect(clear, style, YES), clear, style);
        objc_setAssociatedObject(glass, &kGlassMaterializingKey,
                                 nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    });
}

#pragma mark - 圆角

static void DYPlusNotiRememberCorners(UIView *view) {
    if (!view || objc_getAssociatedObject(view, &kCornerRadiusKey)) return;
    objc_setAssociatedObject(view, &kCornerRadiusKey,
                             @(view.layer.cornerRadius), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if ([view respondsToSelector:@selector(cornerConfiguration)]) {
        objc_setAssociatedObject(view, &kCornerConfigKey,
                                 view.cornerConfiguration, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

static CGFloat DYPlusNotiCardCornerRadius(UIView *view) {
    DYPlusNotiRememberCorners(view);
    CGFloat native = kDYPlusNotiNativeCorner;
    NSNumber *remembered = objc_getAssociatedObject(view, &kCornerRadiusKey);
    if (remembered && remembered.doubleValue > 0.0) native = remembered.doubleValue;
    CGFloat capsule = MIN(CGRectGetWidth(view.bounds), CGRectGetHeight(view.bounds)) * 0.5;
    if (capsule < native) capsule = native;
    CGFloat radius = native + (capsule - native) * DYPlusNotiCornerProgress();
    return radius;
}

static void DYPlusNotiWriteCardRadius(UIView *view, CGFloat radius) API_AVAILABLE(ios(26.0)) {
    if (!view) return;
    NSNumber *applied = objc_getAssociatedObject(view, &kAppliedCornerKey);
    if (applied && fabs(applied.doubleValue - radius) <= 0.5
        && fabs(view.layer.cornerRadius - radius) <= 0.5) return;
    UICornerConfiguration *config = [UICornerConfiguration configurationWithUniformRadius:[UICornerRadius fixedRadius:radius]];
    if ([view respondsToSelector:@selector(setCornerConfiguration:)]) view.cornerConfiguration = config;
    if (fabs(view.layer.cornerRadius - radius) > 0.5) view.layer.cornerRadius = radius;
    objc_setAssociatedObject(view, &kAppliedCornerKey, @(radius), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static void DYPlusNotiApplyCardShape(UIView *view, UIVisualEffectView *glass) API_AVAILABLE(ios(26.0)) {
    if (!view) return;
    CGFloat radius = DYPlusNotiCardCornerRadius(view);
    DYPlusNotiWriteCardRadius(view, radius);
    DYPlusNotiWriteCardRadius(glass, radius);
}

static void DYPlusNotiApplyCapsule(UIView *view) API_AVAILABLE(ios(26.0)) {
    if (!view) return;
    DYPlusNotiRememberCorners(view);
    if ([view respondsToSelector:@selector(setCornerConfiguration:)]) {
        view.cornerConfiguration = [UICornerConfiguration capsuleConfiguration];
    }
    CGFloat height = CGRectGetHeight(view.bounds);
    if (height >= 1.0) view.layer.cornerRadius = height * 0.5;
}

static void DYPlusNotiRestoreCorners(UIView *view) {
    NSNumber *radius = objc_getAssociatedObject(view, &kCornerRadiusKey);
    if (!view || !radius) return;
    if ([view respondsToSelector:@selector(setCornerConfiguration:)]) {
        view.cornerConfiguration = objc_getAssociatedObject(view, &kCornerConfigKey);
    }
    view.layer.cornerRadius = radius.doubleValue;
    objc_setAssociatedObject(view, &kCornerRadiusKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(view, &kCornerConfigKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(view, &kAppliedCornerKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

#pragma mark - 查找

static AWEInnerNotificationContainerView *DYPlusNotiContainerOf(UIView *view) {
    while (view) {
        if ([view isKindOfClass:NSClassFromString(@"AWEInnerNotificationContainerView")]) {
            return (AWEInnerNotificationContainerView *)view;
        }
        view = view.superview;
    }
    return nil;
}

static UIView *DYPlusNotiSlot(AWEInnerNotificationContainerView *container) {
    if ([objc_getAssociatedObject(container, &kSlotSelfKey) boolValue]
        || DYPlusNotiColorOpaque(container.backgroundColor)) return container;
    if ([container respondsToSelector:@selector(containerView)]) {
        UIView *candidate = container.containerView;
        if ([candidate isKindOfClass:UIView.class] && candidate.superview == container) {
            return candidate;
        }
    }
    UIView *marked = objc_getAssociatedObject(container, &kSlotMarkedKey);
    if (marked == container || marked.superview == container) return marked;
    for (UIView *child in container.subviews) {
        if (child.hidden) continue;
        if (DYPlusNotiColorOpaque(child.backgroundColor)
            || objc_getAssociatedObject(child, &kSlotColorKey)) {
            return child;
        }
    }
    return DYPlusNotiColorOpaque(container.backgroundColor) ? container : nil;
}

static AWEInnerPushCommonView *DYPlusNotiCommonIn(UIView *view, NSUInteger depth) {
    if (!view || depth > 6) return nil;
    if ([view isKindOfClass:NSClassFromString(@"AWEInnerPushCommonView")]) return (AWEInnerPushCommonView *)view;
    for (UIView *child in view.subviews) {
        AWEInnerPushCommonView *found = DYPlusNotiCommonIn(child, depth + 1);
        if (found) return found;
    }
    return nil;
}

#pragma mark - 卡片

static BOOL DYPlusNotiClearSlot(UIView *slot) {
    if (!slot) return NO;
    UIColor *current = slot.backgroundColor;
    // 具名容器可能首帧透明、下一帧才写白底，不能以“不透明”作为接管条件。
    if (!objc_getAssociatedObject(slot, &kSlotColorKey)) {
        objc_setAssociatedObject(slot, &kSlotColorKey, current ?: UIColor.clearColor, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (current && CGColorGetAlpha(current.CGColor) > 0) slot.backgroundColor = UIColor.clearColor;
    gEverAttached = YES;
    return YES;
}

static UIColor *DYPlusNotiBackgroundForWrite(UIView *view, UIColor *color) {
    if (!gEverAttached || !NSThread.isMainThread || !DYPlusNotiEnabled()) return color;
    const void *key = objc_getAssociatedObject(view, &kSurfaceColorKey) ? &kSurfaceColorKey
        : objc_getAssociatedObject(view, &kSlotColorKey) ? &kSlotColorKey
        : objc_getAssociatedObject(view, &kBadgeColorKey) ? &kBadgeColorKey
        : objc_getAssociatedObject(view, &kActionClearKey) ? &kActionColorKey : NULL;
    if (!key) return color;
    if (color && CGColorGetAlpha(color.CGColor) > 0.01) {
        objc_setAssociatedObject(view, key, color, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return UIColor.clearColor;
}

static BOOL DYPlusNotiHiddenForWrite(UIView *view, BOOL hidden) {
    if (!gEverAttached || !NSThread.isMainThread) return hidden;
    return !hidden && DYPlusNotiEnabled() && objc_getAssociatedObject(view, &kSurfaceHiddenKey) ? YES : hidden;
}

// 仅接管覆盖整张卡片的背景表面，不清头像、标签或按钮的背景。
static void DYPlusNotiClearSurfaces(UIView *view, UIView *slot, NSUInteger depth, NSHashTable *surfaces) {
    if (!view || depth > 4 || view == objc_getAssociatedObject(slot, &kSlotGlassKey)) return;
    CGRect rect = [view convertRect:view.bounds toView:slot];
    BOOL fills = CGRectGetWidth(slot.bounds) > 0 && CGRectGetHeight(slot.bounds) > 0
        && fabs(CGRectGetMinX(rect) - CGRectGetMinX(slot.bounds)) <= MAX(1.0, CGRectGetWidth(slot.bounds) * 0.1)
        && fabs(CGRectGetMinY(rect) - CGRectGetMinY(slot.bounds)) <= MAX(1.0, CGRectGetHeight(slot.bounds) * 0.1)
        && CGRectGetWidth(rect) >= CGRectGetWidth(slot.bounds) * 0.85
        && CGRectGetHeight(rect) >= CGRectGetHeight(slot.bounds) * 0.85;
    if (fills && view != slot && [view isKindOfClass:UIVisualEffectView.class]) {
        if (!objc_getAssociatedObject(view, &kSurfaceHiddenKey))
            objc_setAssociatedObject(view, &kSurfaceHiddenKey, @(view.hidden), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [surfaces addObject:view];
        if (!view.hidden) view.hidden = YES;
        return;
    }
    if (fills && view != slot && ![view isKindOfClass:UIControl.class]
        && ![view isKindOfClass:UILabel.class] && ![view isKindOfClass:UIImageView.class]
        && DYPlusNotiColorOpaque(view.backgroundColor)) {
        if (!objc_getAssociatedObject(view, &kSurfaceColorKey))
            objc_setAssociatedObject(view, &kSurfaceColorKey, view.backgroundColor, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [surfaces addObject:view];
        view.backgroundColor = UIColor.clearColor;
    }
    for (UIView *child in view.subviews) DYPlusNotiClearSurfaces(child, slot, depth + 1, surfaces);
}

static void DYPlusNotiDetachSlot(UIView *slot) {
    NSHashTable *surfaces = objc_getAssociatedObject(slot, &kSurfaceListKey);
    for (UIView *surface in surfaces.allObjects) {
        UIColor *color = objc_getAssociatedObject(surface, &kSurfaceColorKey);
        NSNumber *hidden = objc_getAssociatedObject(surface, &kSurfaceHiddenKey);
        objc_setAssociatedObject(surface, &kSurfaceColorKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(surface, &kSurfaceHiddenKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (color) surface.backgroundColor = color;
        if (hidden) surface.hidden = hidden.boolValue;
    }
    UIVisualEffectView *glass = objc_getAssociatedObject(slot, &kSlotGlassKey);
    [gGlassCarriers removeObject:glass];
    [glass removeFromSuperview];
    UIColor *original = objc_getAssociatedObject(slot, &kSlotColorKey);
    objc_setAssociatedObject(slot, &kSlotColorKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (original) slot.backgroundColor = original;
    DYPlusNotiRestoreCorners(slot);
    objc_setAssociatedObject(slot, &kSlotGlassKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(slot, &kSurfaceListKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static UIVisualEffectView *DYPlusNotiAttachCard(AWEInnerNotificationContainerView *container,
                                            UIView *slot)
    API_AVAILABLE(ios(26.0)) {
    UIView *previous = [objc_getAssociatedObject(container, &kSlotSelfKey) boolValue]
        ? container : objc_getAssociatedObject(container, &kSlotMarkedKey);
    if (previous && previous != slot) DYPlusNotiDetachSlot(previous);
    if (!DYPlusNotiClearSlot(slot)) return nil;
    NSHashTable *surfaces = objc_getAssociatedObject(slot, &kSurfaceListKey);
    if (!surfaces) {
        surfaces = [NSHashTable weakObjectsHashTable];
        objc_setAssociatedObject(slot, &kSurfaceListKey, surfaces, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    DYPlusNotiClearSurfaces(container, slot, 0, surfaces);

    UIVisualEffectView *glass = objc_getAssociatedObject(slot, &kSlotGlassKey);
    if (!glass) {
        glass = DYPlusGlassMakeShell();
        ((DYPlusGlassFlexView *)glass).flexSourceView = container;
        objc_setAssociatedObject(slot, &kSlotGlassKey, glass, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [gGlassCarriers addObject:glass];
        gEverAttached = YES;
    }
    objc_setAssociatedObject(container, &kSlotMarkedKey, slot == container ? nil : slot, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(container, &kSlotSelfKey, slot == container ? @YES : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    DYPlusNotiApplyCardShape(container, nil);
    DYPlusNotiApplyCardShape(slot, glass);
    DYPlusNotiPlaceGlass(glass, slot);
    return glass;
}

static void DYPlusNotiDetachCard(AWEInnerNotificationContainerView *container) {
    UIView *slot = [objc_getAssociatedObject(container, &kSlotSelfKey) boolValue]
        ? container : objc_getAssociatedObject(container, &kSlotMarkedKey) ?: DYPlusNotiSlot(container);
    if (!slot) return;
    DYPlusNotiDetachSlot(slot);
    DYPlusNotiRestoreCorners(container);
    objc_setAssociatedObject(container, &kSlotMarkedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(container, &kSlotSelfKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

#pragma mark - 回复键

static BOOL DYPlusNotiActionHasGlass(UIButton *button) {
    return button.configuration && objc_getAssociatedObject(button, &kActionClearKey);
}

static void DYPlusNotiRememberAction(UIButton *button) {
    if (!button || DYPlusNotiActionHasGlass(button)) return;
    if (button.configuration && !objc_getAssociatedObject(button, &kActionConfigKey)) {
        objc_setAssociatedObject(button, &kActionConfigKey,
                                 button.configuration, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (button.backgroundColor) {
        objc_setAssociatedObject(button, &kActionColorKey,
                                 button.backgroundColor, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    NSAttributedString *attributed = button.currentAttributedTitle;
    if (attributed.length) {
        objc_setAssociatedObject(button, &kActionAttrTitleKey,
                                 attributed, OBJC_ASSOCIATION_COPY_NONATOMIC);
    }
    NSString *title = button.currentTitle.length ? button.currentTitle : attributed.string;
    if (title.length) {
        objc_setAssociatedObject(button, &kActionTitleKey,
                                 title, OBJC_ASSOCIATION_COPY_NONATOMIC);
    }
    UIColor *foreground = nil;
    if (attributed.length) {
        foreground = [attributed attribute:NSForegroundColorAttributeName
                                   atIndex:0
                            effectiveRange:NULL];
    }
    if (!foreground) foreground = [button titleColorForState:UIControlStateNormal];
    if (foreground) {
        objc_setAssociatedObject(button, &kActionForegroundKey,
                                 foreground, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

static UIButtonConfiguration *DYPlusNotiMakeActionConfig(__unused BOOL clear) API_AVAILABLE(ios(26.0)) {
    UIButtonConfiguration *config = nil;
    if ([UIButtonConfiguration respondsToSelector:@selector(glassButtonConfiguration)]) {
        config = [UIButtonConfiguration glassButtonConfiguration];
    }
    if (!config) return nil;
    config.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    return config;
}

static void DYPlusNotiWriteActionTitle(UIButton *button, UIButtonConfiguration *config) {
    NSAttributedString *attributed = objc_getAssociatedObject(button, &kActionAttrTitleKey);
    NSString *title = objc_getAssociatedObject(button, &kActionTitleKey);
    UIColor *foreground = objc_getAssociatedObject(button, &kActionForegroundKey);
    if (attributed.length) {
        config.attributedTitle = attributed;
    } else if (title.length) {
        config.title = title;
    }
    if (foreground) config.baseForegroundColor = foreground;
}

static void DYPlusNotiRestoreAction(UIButton *button) {
    if (!button || (!objc_getAssociatedObject(button, &kActionForegroundKey) &&
                    !objc_getAssociatedObject(button, &kActionClearKey) &&
                    !objc_getAssociatedObject(button, &kActionColorKey) &&
                    !objc_getAssociatedObject(button, &kActionConfigKey))) return;
    UIButtonConfiguration *original = objc_getAssociatedObject(button, &kActionConfigKey);
    UIColor *color = objc_getAssociatedObject(button, &kActionColorKey);
    NSAttributedString *attributed = objc_getAssociatedObject(button, &kActionAttrTitleKey);
    NSString *title = objc_getAssociatedObject(button, &kActionTitleKey);
    UIColor *foreground = objc_getAssociatedObject(button, &kActionForegroundKey);
    objc_setAssociatedObject(button, &kActionConfigKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(button, &kActionColorKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(button, &kActionTitleKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(button, &kActionAttrTitleKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(button, &kActionForegroundKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(button, &kActionClearKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    button.configuration = original;
    if (color) button.backgroundColor = color;
    if (!original) {
        if (attributed) {
            [button setAttributedTitle:attributed forState:UIControlStateNormal];
        } else if (title) {
            [button setTitle:title forState:UIControlStateNormal];
        }
        if (foreground) [button setTitleColor:foreground forState:UIControlStateNormal];
    }
}

static void DYPlusNotiApplyAction(UIButton *button) API_AVAILABLE(ios(26.0)) {
    if (!button || button.hidden || button.alpha < 0.01) {
        if (button) DYPlusNotiRestoreAction(button);
        return;
    }

    DYPlusNotiRememberAction(button);
    if (objc_getAssociatedObject(button, &kActionColorKey)) {
        button.backgroundColor = UIColor.clearColor;
    }

    BOOL clear = DYPlusNotiUsesClear();
    NSNumber *installed = objc_getAssociatedObject(button, &kActionClearKey);
    if (DYPlusNotiActionHasGlass(button) && installed.boolValue == clear) return;

    UIButtonConfiguration *config = DYPlusNotiMakeActionConfig(clear);
    if (!config) return;
    DYPlusNotiWriteActionTitle(button, config);
    button.configuration = config;
    objc_setAssociatedObject(button, &kActionClearKey, @(clear), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    gEverAttached = YES;
}

#pragma mark - 角标

static void DYPlusNotiRestoreBadge(UIView *badge) {
    if (!badge) return;
    UIView *glass = objc_getAssociatedObject(badge, &kBadgeGlassKey);
    [gGlassCarriers removeObject:glass];
    [glass removeFromSuperview];
    UIColor *original = objc_getAssociatedObject(badge, &kBadgeColorKey);
    objc_setAssociatedObject(badge, &kBadgeColorKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(badge, &kBadgeGlassKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (original) badge.backgroundColor = original;
    DYPlusNotiRestoreCorners(badge);
}

static void DYPlusNotiApplyBadge(UIView *badge) API_AVAILABLE(ios(26.0)) {
    if (!badge || badge.hidden || badge.alpha < 0.01) {
        if (badge) DYPlusNotiRestoreBadge(badge);
        return;
    }

    UIColor *current = badge.backgroundColor;
    if (DYPlusNotiColorOpaque(current)) {
        if (!objc_getAssociatedObject(badge, &kBadgeColorKey)) {
            objc_setAssociatedObject(badge, &kBadgeColorKey, current, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        badge.backgroundColor = UIColor.clearColor;
    } else if (!objc_getAssociatedObject(badge, &kBadgeColorKey)) {
        return;
    }

    UIVisualEffectView *glass = objc_getAssociatedObject(badge, &kBadgeGlassKey);
    if (!glass) {
        glass = DYPlusGlassMakeShell();
        glass.cornerConfiguration = [UICornerConfiguration capsuleConfiguration];
        ((DYPlusGlassFlexView *)glass).flexSourceView = badge;
        objc_setAssociatedObject(badge, &kBadgeGlassKey, glass, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [gGlassCarriers addObject:glass];
        gEverAttached = YES;
    }
    DYPlusNotiApplyCapsule(badge);
    DYPlusNotiPlaceGlass(glass, badge);
    DYPlusNotiMaterialize(glass);
}

#pragma mark - 「私信了你」

static BOOL DYPlusNotiIsHintText(NSString *text) {
    if (text.length < kDYPlusNotiHintPrefix.length) return NO;
    NSString *trimmed = [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (![trimmed hasPrefix:kDYPlusNotiHintPrefix]) return NO;
    NSString *rest = [trimmed substringFromIndex:kDYPlusNotiHintPrefix.length];
    static NSCharacterSet *junk;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        junk = [NSCharacterSet characterSetWithCharactersInString:@":： "];
    });
    return [rest stringByTrimmingCharactersInSet:junk].length == 0;
}

static void DYPlusNotiWalkLabels(UIView *view, NSUInteger depth, void (^block)(UILabel *label)) {
    if (!view || depth > 8 || !block) return;
    if ([view isKindOfClass:UIControl.class]) return;
    if ([view isKindOfClass:UILabel.class]) block((UILabel *)view);
    for (UIView *child in view.subviews) DYPlusNotiWalkLabels(child, depth + 1, block);
}

static BOOL DYPlusNotiColorIsInk(UIColor *color, UIUserInterfaceStyle style) {
    if (!color) return NO;
    UIColor *resolved = [color resolvedColorWithTraitCollection:
                        [UITraitCollection traitCollectionWithUserInterfaceStyle:style]];
    CGFloat hue = 0.0, saturation = 0.0, brightness = 0.0, alpha = 0.0;
    if (![resolved getHue:&hue saturation:&saturation brightness:&brightness alpha:&alpha]) {
        CGFloat white = 0.0;
        if (![resolved getWhite:&white alpha:&alpha]) return NO;
        brightness = white;
    }
    return alpha >= 0.5 && brightness <= 0.35 && saturation <= 0.50;
}

static void DYPlusNotiApplyInkText(UIView *root, BOOL clear, UIUserInterfaceStyle style) {
    DYPlusNotiWalkLabels(root, 0, ^(UILabel *label) {
        UIColor *current = label.textColor;
        UIColor *original = objc_getAssociatedObject(label, &kInkOriginalKey);
        UIColor *applied = objc_getAssociatedObject(label, &kInkAppliedKey);
        if (!original || (![current isEqual:original] && ![current isEqual:applied])) {
            original = current;
            objc_setAssociatedObject(label, &kInkOriginalKey, original, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        UIColor *want = DYPlusNotiColorIsInk(original, style) && (clear || style == UIUserInterfaceStyleDark)
            ? [UIColor colorWithWhite:1.0 alpha:CGColorGetAlpha(original.CGColor)] : original;
        if (want && ![current isEqual:want]) label.textColor = want;
        objc_setAssociatedObject(label, &kInkAppliedKey, want, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    });
}

static void DYPlusNotiRestoreInkText(UIView *root) {
    DYPlusNotiWalkLabels(root, 0, ^(UILabel *label) {
        UIColor *original = objc_getAssociatedObject(label, &kInkOriginalKey);
        if (!original) return;
        label.textColor = original;
        objc_setAssociatedObject(label, &kInkOriginalKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(label, &kInkAppliedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    });
}

static void DYPlusNotiRestoreHint(AWEInnerPushCommonView *common) {
    UIView *root = ([common respondsToSelector:@selector(middleContentTextStackView)]
                    && common.middleContentTextStackView)
        ? common.middleContentTextStackView : common;
    DYPlusNotiWalkLabels(root, 0, ^(UILabel *label) {
        NSNumber *hidden = objc_getAssociatedObject(label, &kHintHiddenKey);
        if (!hidden) return;
        label.hidden = hidden.boolValue;
        objc_setAssociatedObject(label, &kHintHiddenKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    });
}

static AWEInnerPushCommonView *DYPlusNotiCommonOf(UIView *view) {
    while (view) {
        if ([view isKindOfClass:NSClassFromString(@"AWEInnerPushCommonView")]) return (AWEInnerPushCommonView *)view;
        view = view.superview;
    }
    return nil;
}

static void DYPlusNotiHideHintLabel(UILabel *label) {
    if (!label) return;
    if (!objc_getAssociatedObject(label, &kHintHiddenKey)) {
        objc_setAssociatedObject(label, &kHintHiddenKey,
                                 @(label.hidden), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (!label.hidden) label.hidden = YES;
    gEverAttached = YES;
}

static void DYPlusNotiApplyHint(AWEInnerPushCommonView *common) {
    UIView *root = ([common respondsToSelector:@selector(middleContentTextStackView)]
                    && common.middleContentTextStackView)
        ? common.middleContentTextStackView : common;
    DYPlusNotiWalkLabels(root, 0, ^(UILabel *label) {
        NSString *text = label.text.length ? label.text : label.attributedText.string;
        BOOL hint = DYPlusNotiIsHintText(text);
        NSNumber *marked = objc_getAssociatedObject(label, &kHintHiddenKey);
        if (hint) {
            DYPlusNotiHideHintLabel(label);
        } else if (marked) {
            label.hidden = marked.boolValue;
            objc_setAssociatedObject(label, &kHintHiddenKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    });
}

#pragma mark - 同步

static void DYPlusNotiRestoreCommon(AWEInnerPushCommonView *common) {
    if ([common respondsToSelector:@selector(rightActionButton)]) {
        DYPlusNotiRestoreAction(common.rightActionButton);
    }
    if ([common respondsToSelector:@selector(leftExtraIconBackgroundView)]) {
        DYPlusNotiRestoreBadge(common.leftExtraIconBackgroundView);
    }
    DYPlusNotiRestoreHint(common);
    DYPlusNotiRestoreInkText(common);
    [gCommonViews removeObject:common];
}

static void DYPlusNotiRestoreContainer(AWEInnerNotificationContainerView *container) {
    AWEInnerPushCommonView *common = DYPlusNotiCommonIn(container, 0);
    if (common) DYPlusNotiRestoreCommon(common);
    DYPlusNotiRestoreInkText(DYPlusNotiSlot(container));
    DYPlusNotiDetachCard(container);
    [gContainers removeObject:container];
}

static void DYPlusNotiRestoreAll(void) {
    for (AWEInnerPushCommonView *common in gCommonViews.allObjects) {
        DYPlusNotiRestoreCommon(common);
    }
    for (AWEInnerNotificationContainerView *container in gContainers.allObjects) {
        DYPlusNotiRestoreInkText(DYPlusNotiSlot(container));
        DYPlusNotiDetachCard(container);
    }
    [gContainers removeAllObjects];
}

static void DYPlusNotiSyncCommon(AWEInnerPushCommonView *common) API_AVAILABLE(ios(26.0)) {
    if (!common) return;
    BOOL enabled = DYPlusNotiEnabled();
    if (!enabled && !gEverAttached) return;
    if (!enabled) {
        DYPlusNotiRestoreCommon(common);
        return;
    }

    [gCommonViews addObject:common];
    DYPlusNotiApplyHint(common);
    DYPlusNotiApplyInkText(common, DYPlusNotiUsesClear(), DYPlusGlassStyleForView(common));
    if ([common respondsToSelector:@selector(rightActionButton)]) {
        DYPlusNotiApplyAction(common.rightActionButton);
    }
    if ([common respondsToSelector:@selector(leftExtraIconBackgroundView)]) {
        DYPlusNotiApplyBadge(common.leftExtraIconBackgroundView);
    }
}

static void DYPlusNotiSyncContainer(AWEInnerNotificationContainerView *container)
    API_AVAILABLE(ios(26.0)) {
    if (!container) return;
    BOOL enabled = DYPlusNotiEnabled();
    if (!enabled && !gEverAttached) return;
    if (!enabled) {
        DYPlusNotiRestoreContainer(container);
        return;
    }

    UIView *slot = DYPlusNotiSlot(container);
    if (!slot) return;

    [gContainers addObject:container];
    DYPlusNotiObserveStyle(container);
    UIUserInterfaceStyle style = DYPlusGlassStyleForView(container);

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    UIVisualEffectView *card = DYPlusNotiAttachCard(container, slot);
    DYPlusNotiSyncCommon(DYPlusNotiCommonIn(container, 0));
    DYPlusNotiApplyInkText(slot, DYPlusNotiUsesClear(), style);
    [CATransaction commit];

    if (card) {
        DYPlusNotiApplyStyle(style, YES);
        DYPlusNotiMaterialize(card);
    }
}

static void DYPlusNotiRefreshVisible(void) {
    BOOL enabled = DYPlusNotiEnabled();
    if (!enabled) {
        DYPlusNotiRestoreAll();
        return;
    }
    if (@available(iOS 26.0, *)) {
        for (AWEInnerNotificationContainerView *container in gContainers.allObjects) {
            DYPlusNotiSyncContainer(container);
        }
        for (AWEInnerPushCommonView *common in gCommonViews.allObjects) {
            DYPlusNotiSyncCommon(common);
        }
    }
}

// 文案会在横幅首次同步之后才落到 UILabel；在写入点立即重涂，避免首帧文字颜色滞后。
static void DYPlusNotiReapplyInk(UILabel *label) {
    if (!NSThread.isMainThread || gInkReapplying || !label || !DYPlusNotiEnabled()) return;
    if (!DYPlusNotiContainerOf(label)) return;
    gInkReapplying = YES;
    DYPlusNotiApplyInkText(label, DYPlusNotiUsesClear(), DYPlusGlassStyleForView(label));
    gInkReapplying = NO;
}

#pragma mark - Hook

#ifndef DYPLUS_NOTIFICATION_TEST
%group DYPlusInnerNotificationGlassHooks

%hook AWEInnerNotificationContainerView

- (void)renderModel:(id)model context:(id)context {
    %orig;
    if (@available(iOS 26.0, *)) DYPlusNotiSyncContainer(self);
}

- (void)layoutSubviews {
    %orig;
    if (@available(iOS 26.0, *)) DYPlusNotiSyncContainer(self);
}

- (void)viewDidDisappear:(BOOL)animated reason:(long long)reason {
    %orig;
    if (self.window) return;
    DYPlusNotiRestoreContainer(self);
}

%end

// 宿主会在布局后重写白底：仅保护已经接管的表面，不影响应用其他 UIView。
%hook UIView
- (void)setBackgroundColor:(UIColor *)color {
    %orig(DYPlusNotiBackgroundForWrite(self, color));
}
- (void)setHidden:(BOOL)hidden {
    %orig(DYPlusNotiHiddenForWrite(self, hidden));
}
%end

%hook AWEInnerPushCommonView

- (void)updateViewWithRequest:(id)request notificationContent:(id)content viewModel:(id)viewModel {
    %orig;
    if (@available(iOS 26.0, *)) {
        DYPlusNotiSyncCommon(self);
        AWEInnerNotificationContainerView *container = DYPlusNotiContainerOf(self);
        if (container) DYPlusNotiSyncContainer(container);
    }
}

- (void)layoutSubviews {
    %orig;
    if (@available(iOS 26.0, *)) {
        DYPlusNotiSyncCommon(self);
        AWEInnerNotificationContainerView *container = DYPlusNotiContainerOf(self);
        if (container) DYPlusNotiSyncContainer(container);
    }
}

%end

// 文案在布局之后才写入；只靠 layoutSubviews 会首帧漏藏，拖一下才消失。
%hook UILabel

- (void)setText:(NSString *)text {
    %orig;
    if (DYPlusNotiEnabled() && DYPlusNotiIsHintText(text) && DYPlusNotiCommonOf(self)) {
        DYPlusNotiHideHintLabel(self);
    }
    DYPlusNotiReapplyInk(self);
}

- (void)setAttributedText:(NSAttributedString *)text {
    %orig;
    if (DYPlusNotiEnabled() && DYPlusNotiIsHintText(text.string) && DYPlusNotiCommonOf(self)) {
        DYPlusNotiHideHintLabel(self);
    }
    DYPlusNotiReapplyInk(self);
}

- (void)setTextColor:(UIColor *)color {
    %orig;
    DYPlusNotiReapplyInk(self);
}

- (void)setHidden:(BOOL)hidden {
    if (!hidden && DYPlusNotiEnabled() && objc_getAssociatedObject(self, &kHintHiddenKey)) {
        NSString *text = self.text.length ? self.text : self.attributedText.string;
        if (DYPlusNotiIsHintText(text)) {
            %orig(YES);
            return;
        }
    }
    %orig;
}

%end

%end

#pragma mark - 设置

%ctor {
    gGlassCarriers = [NSHashTable weakObjectsHashTable];
    gContainers = [NSHashTable weakObjectsHashTable];
    gCommonViews = [NSHashTable weakObjectsHashTable];

    if (DYPlusGlassOSAvailable()) {
        %init(DYPlusInnerNotificationGlassHooks);
        [[NSNotificationCenter defaultCenter] addObserverForName:@"DYYYSettingChanged"
                                                          object:nil
                                                           queue:NSOperationQueue.mainQueue
                                                      usingBlock:^(NSNotification *note) {
            NSString *changedKey = note.userInfo[@"key"];
            if ([changedKey isEqualToString:DYPlusKeyInnerNotiGlass] ||
                [changedKey isEqualToString:DYPlusKeyInnerNotiGlassClear] ||
                [changedKey isEqualToString:DYPlusKeyInnerNotiCorner]) {
                DYPlusNotiRefreshVisible();
            }
        }];
    }
}
#endif
