#define DYPLUS_NOTIFICATION_TEST 1
#import "../../Sources/DYPlus/Features/Glass/DYPlusInnerNotificationGlass.xm"
@implementation AWEInnerNotificationContainerView
@end
@implementation AWEInnerPushCommonView
@end
static NSUInteger notificationChecks;
static void NotiCheck(NSString *name, BOOL passed) {
    notificationChecks++;
    printf("notification-%s: %s\n", name.UTF8String, passed ? "PASS" : "FAIL");
    fflush(stdout);
    if (!passed) exit(1);
}
void DYPlusRunNotificationRegression(UIWindow *window) API_AVAILABLE(ios(26.0)) {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    id saved = [defaults objectForKey:DYPlusKeyInnerNotiGlass];
    [defaults setBool:YES forKey:DYPlusKeyInnerNotiGlass];
    DYPlusConfigCacheInvalidate();
    gGlassCarriers = [NSHashTable weakObjectsHashTable];
    gContainers = [NSHashTable weakObjectsHashTable];
    gCommonViews = [NSHashTable weakObjectsHashTable];
    AWEInnerNotificationContainerView *container = [[AWEInnerNotificationContainerView alloc] initWithFrame:CGRectMake(16, 64, 340, 80)];
    UIView *slot = [[UIView alloc] initWithFrame:container.bounds];
    container.containerView = slot;
    [container addSubview:slot];
    [window addSubview:container];
    UIVisualEffectView *nativeBlur = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleLight]];
    nativeBlur.frame = slot.bounds;
    [slot addSubview:nativeBlur];
    UIView *fill = [[UIView alloc] initWithFrame:slot.bounds];
    fill.backgroundColor = UIColor.whiteColor;
    [slot addSubview:fill];
    UILabel *label = [[UILabel alloc] initWithFrame:CGRectMake(48, 10, 160, 24)];
    label.text = @"通知内容";
    label.backgroundColor = UIColor.whiteColor;
    [slot addSubview:label];
    NotiCheck(@"transparent-named-slot-found", DYPlusNotiSlot(container) == slot);
    UIVisualEffectView *glass = DYPlusNotiAttachCard(container, slot);
    NotiCheck(@"native-blur-does-not-block-glass", glass && glass.superview == slot);
    NotiCheck(@"native-background-hidden", nativeBlur.hidden);
    NotiCheck(@"full-card-fill-cleared", CGColorGetAlpha(fill.backgroundColor.CGColor) == 0);
    NotiCheck(@"foreground-label-not-cleared", [label.backgroundColor isEqual:UIColor.whiteColor]);
    slot.backgroundColor = DYPlusNotiBackgroundForWrite(slot, UIColor.whiteColor);
    fill.backgroundColor = DYPlusNotiBackgroundForWrite(fill, UIColor.whiteColor);
    NotiCheck(@"late-host-white-background-rejected", CGColorGetAlpha(slot.backgroundColor.CGColor) == 0
        && CGColorGetAlpha(fill.backgroundColor.CGColor) == 0);
    NotiCheck(@"late-native-background-unhide-rejected", DYPlusNotiHiddenForWrite(nativeBlur, NO));
    NotiCheck(@"ordinary-view-unaffected", [DYPlusNotiBackgroundForWrite(label, UIColor.whiteColor) isEqual:UIColor.whiteColor]);
    for (NSUInteger i = 0; i < 100; i++) DYPlusNotiAttachCard(container, slot);
    NotiCheck(@"100-layouts-one-glass", objc_getAssociatedObject(slot, &kSlotGlassKey) == glass && gGlassCarriers.count == 1);
    DYPlusNotiMaterialize(glass);
    NotiCheck(@"glass-effect-materialized", [glass.effect isKindOfClass:UIGlassEffect.class]);
    [defaults setBool:NO forKey:DYPlusKeyInnerNotiGlass];
    DYPlusConfigCacheInvalidate();
    DYPlusNotiDetachCard(container);
    NotiCheck(@"disable-restores-backgrounds", [slot.backgroundColor isEqual:UIColor.whiteColor]
        && [fill.backgroundColor isEqual:UIColor.whiteColor] && !nativeBlur.hidden);
    NotiCheck(@"disable-removes-owned-glass", !glass.superview && gGlassCarriers.count == 0);
    NotiCheck(@"disabled-host-writes-unmodified", [DYPlusNotiBackgroundForWrite(slot, UIColor.whiteColor) isEqual:UIColor.whiteColor]);
    [defaults setBool:YES forKey:DYPlusKeyInnerNotiGlass];
    DYPlusConfigCacheInvalidate();
    DYPlusNotiAttachCard(container, slot);
    [slot removeFromSuperview];
    UIView *replacement = [[UIView alloc] initWithFrame:container.bounds];
    replacement.backgroundColor = UIColor.whiteColor;
    container.containerView = replacement;
    [container addSubview:replacement];
    NotiCheck(@"new-host-slot-preferred", DYPlusNotiSlot(container) == replacement);
    UIVisualEffectView *next = DYPlusNotiAttachCard(container, replacement);
    NotiCheck(@"slot-replacement-cleans-old-glass", next && !objc_getAssociatedObject(slot, &kSlotGlassKey)
        && gGlassCarriers.count == 1);
    DYPlusNotiDetachCard(container);
    [container removeFromSuperview];

    AWEInnerNotificationContainerView *root = [[AWEInnerNotificationContainerView alloc] initWithFrame:CGRectMake(16, 64, 340, 80)];
    root.backgroundColor = UIColor.whiteColor;
    UIView *insetFill = [[UIView alloc] initWithFrame:CGRectInset(root.bounds, 5, 5)];
    insetFill.backgroundColor = UIColor.whiteColor;
    root.containerView = insetFill;
    [root addSubview:insetFill];
    [window addSubview:root];
    NotiCheck(@"root-background-slot-supported", DYPlusNotiSlot(root) == root);
    UIVisualEffectView *rootGlass = DYPlusNotiAttachCard(root, root);
    NotiCheck(@"opaque-root-and-inset-fill-cleared", CGColorGetAlpha(root.backgroundColor.CGColor) == 0
        && CGColorGetAlpha(insetFill.backgroundColor.CGColor) == 0);
    NotiCheck(@"root-slot-stable-across-layout", DYPlusNotiSlot(root) == root
        && DYPlusNotiAttachCard(root, DYPlusNotiSlot(root)) == rootGlass);
    DYPlusNotiDetachCard(root);
    NotiCheck(@"root-slot-restores-without-self-retain", !rootGlass.superview && [root.backgroundColor isEqual:UIColor.whiteColor]
        && !objc_getAssociatedObject(root, &kSlotSelfKey));
    [root removeFromSuperview];
    if (saved) [defaults setObject:saved forKey:DYPlusKeyInnerNotiGlass];
    else [defaults removeObjectForKey:DYPlusKeyInnerNotiGlass];
    DYPlusConfigCacheInvalidate();
    gGlassCarriers = nil; gContainers = nil; gCommonViews = nil;
    printf("NOTIFICATION SUMMARY: %lu PASS, 0 FAIL\n", (unsigned long)notificationChecks);
    fflush(stdout);
}
