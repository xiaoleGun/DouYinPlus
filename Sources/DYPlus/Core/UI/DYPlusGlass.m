#import "Core/UI/DYPlusGlass.h"
#import "Core/Utilities/DYPlusUtils.h"
#import <objc/runtime.h>

static char kDYPlusGlassClearKey;
static char kDYPlusGlassStyleKey;

static const CGFloat kDYPlusGlassAnimationDuration = 0.25;
UIColor *DYPlusGlassTintForStyle(__unused UIUserInterfaceStyle style) {
    // 透明度/色调交给 iOS 的 Liquid Glass 偏好，不按宿主主题再压暗一层。
    return nil;
}

UIGlassEffect *DYPlusGlassMakeEffect(__unused BOOL clear,
                                   __unused UIUserInterfaceStyle style,
                                   BOOL interactive)
    API_AVAILABLE(ios(26.0)) {
    // regular 是系统自适应材质，包含 iOS 26.1+ 的清透/色调设置。
    // UIGlassEffectStyleClear 是开发者专用固定变体，不等于系统的“清透”偏好。
    UIGlassEffect *effect = [UIGlassEffect effectWithStyle:UIGlassEffectStyleRegular];
    effect.interactive = interactive;
    return effect;
}

BOOL DYPlusGlassNeedsUpdate(UIVisualEffectView *glass,
                          BOOL clear,
                          UIUserInterfaceStyle style)
    API_AVAILABLE(ios(26.0)) {
    if (!glass) return NO;
    if (glass.overrideUserInterfaceStyle != DYPlusGlassOverrideStyle(clear, style)) {
        return YES;
    }

    UIGlassEffect *current = [glass.effect isKindOfClass:UIGlassEffect.class]
        ? (UIGlassEffect *)glass.effect : nil;
    if (!current) return glass.effect != nil;

    NSNumber *installedClear = objc_getAssociatedObject(glass, &kDYPlusGlassClearKey);
    NSNumber *installedStyle = objc_getAssociatedObject(glass, &kDYPlusGlassStyleKey);
    if (!installedClear || installedClear.boolValue != clear) return YES;
    if (!installedStyle || installedStyle.integerValue != style) return YES;
    if (!current.interactive) return YES;

    UIColor *wanted = DYPlusGlassTintForStyle(clear ? style : UIUserInterfaceStyleUnspecified);
    UIColor *actual = current.tintColor;
    return !(actual == wanted || [actual isEqual:wanted]);
}

void DYPlusGlassInstallEffect(UIVisualEffectView *glass,
                            UIGlassEffect *effect,
                            BOOL clear,
                            UIUserInterfaceStyle style)
    API_AVAILABLE(ios(26.0)) {
    if (!glass) return;
    glass.effect = effect;
    objc_setAssociatedObject(glass, &kDYPlusGlassClearKey, @(clear),
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(glass, &kDYPlusGlassStyleKey, @(style),
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

void DYPlusGlassRunAnimation(UIViewController *controller,
                           BOOL animated,
                           dispatch_block_t changes) {
    if (!changes) return;
    if (!animated || UIAccessibilityIsReduceMotionEnabled()) {
        [UIView performWithoutAnimation:changes];
        return;
    }

    id<UIViewControllerTransitionCoordinator> coordinator = controller.transitionCoordinator;
    if (coordinator && coordinator.isAnimated) {
        BOOL accepted = [coordinator
            animateAlongsideTransition:^(__unused id<UIViewControllerTransitionCoordinatorContext> context) {
                changes();
            }
            completion:nil];
        if (accepted) return;
    }

    [UIView animateWithDuration:kDYPlusGlassAnimationDuration
                          delay:0.0
                        options:UIViewAnimationOptionBeginFromCurrentState
                              | UIViewAnimationOptionAllowUserInteraction
                              | UIViewAnimationOptionCurveEaseInOut
                     animations:changes
                     completion:nil];
}

UIVisualEffectView *DYPlusGlassMakeShell(void) {
    DYPlusGlassFlexView *glass = [[DYPlusGlassFlexView alloc] initWithEffect:nil];
    glass.userInteractionEnabled = NO;
    glass.alpha = 1.0;
    glass.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    return glass;
}

void DYPlusGlassEnsureBackmost(UIView *slot, UIView *glass) {
    if (!slot || !glass) return;
    if (slot.subviews.firstObject == glass) return;
    [slot insertSubview:glass atIndex:0];
}

void DYPlusGlassPlaceShell(UIVisualEffectView *glass, UIView *slot) {
    if (!glass || !slot) return;
    if (!CGRectEqualToRect(glass.frame, slot.bounds)) {
        glass.frame = slot.bounds;
    }
    DYPlusGlassEnsureBackmost(slot, glass);
}

UIUserInterfaceStyle DYPlusGlassStyleForView(UIView *view) {
    if (!view) return UIUserInterfaceStyleLight;

    UIUserInterfaceStyle style = view.window.windowScene.traitCollection.userInterfaceStyle;
    if (style == UIUserInterfaceStyleUnspecified) {
        style = view.traitCollection.userInterfaceStyle;
    }
    if (style == UIUserInterfaceStyleUnspecified) {
        style = UITraitCollection.currentTraitCollection.userInterfaceStyle;
    }
    return style == UIUserInterfaceStyleUnspecified ? UIUserInterfaceStyleLight : style;
}

UIUserInterfaceStyle DYPlusGlassOverrideStyle(BOOL clear,
                                             UIUserInterfaceStyle style) {
    return clear ? UIUserInterfaceStyleUnspecified : style;
}
