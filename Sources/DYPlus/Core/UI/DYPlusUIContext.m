#import "Core/UI/DYPlusUIContext.h"
#import "Core/Utilities/DYPlusUtils.h"
#import <objc/message.h>
#import <objc/runtime.h>
#import <math.h>
static __weak UIView *gFeedBottomOverlay;
static __weak UIView *gFeedNativeBottomBar;
static BOOL gMediaLayoutSuspended;
static BOOL gMediaLayoutReturning;
CGFloat const DYPlusBottomInformationTopInset = 2.0;
CGFloat const DYPlusRightInteractionTopInset = 8.0;
static BOOL gPlaybackOverlayActive, gPlaybackOverlayReturning;
@interface DYPlusFeedBottomAnchor : NSObject
@property(nonatomic) CGFloat distanceFromBottom;
@property(nonatomic) CGFloat height;
@end
@implementation DYPlusFeedBottomAnchor
@end
static NSMapTable<UIWindow *, DYPlusFeedBottomAnchor *> *gFeedBottomAnchors;
void DYPlusSetMediaLayoutSuspended(BOOL suspended) {
    if (suspended) {
        DYPlusRememberFeedBottomBoundary(DYPlusActiveWindow());
        gMediaLayoutReturning = NO;
    } else if (gMediaLayoutSuspended) gMediaLayoutReturning = YES;
    gMediaLayoutSuspended = suspended;
    DYPlusRefreshFullscreenFeeds();
}
BOOL DYPlusMediaLayoutSuspended(void) { return gMediaLayoutSuspended; }
void DYPlusSetFeedBottomOverlay(UIView *overlay) { gFeedBottomOverlay = overlay; }
void DYPlusSetFeedNativeBottomBar(UIView *bar) { gFeedNativeBottomBar = bar; }
static BOOL DYPlusBoundaryVisible(UIView *view, UIWindow *window) {
    if (!view || !window || view.window != window || CGRectIsEmpty(view.bounds)) return NO;
    for (UIView *node = view; node; node = node.superview) {
        if (node.hidden || node.alpha < 0.01 || node.layer.opacity < 0.01) return NO;
    }
    return !CGRectIsEmpty(CGRectIntersection([view convertRect:view.bounds toView:window], window.bounds));
}
UIView *DYPlusFeedBottomBoundaryView(UIView *view) {
    UIWindow *window=[view isKindOfClass:UIWindow.class]?(UIWindow *)view:view.window;
    if (DYPlusBoundaryVisible(gFeedBottomOverlay, window)) return gFeedBottomOverlay;
    if (DYPlusBoundaryVisible(gFeedNativeBottomBar, window)) return gFeedNativeBottomBar;
    for (UIResponder *node = view; node; node = node.nextResponder) {
        if (![node isKindOfClass:UIViewController.class]) continue;
        UIViewController *controller = (UIViewController *)node;
        UITabBarController *tabs = [controller isKindOfClass:UITabBarController.class] ? (id)controller : controller.tabBarController;
        if (tabs.isViewLoaded && DYPlusBoundaryVisible(tabs.tabBar, window)) return tabs.tabBar;
    }
    return nil;
}
id DYPlusObjectProperty(id owner, NSString *name) {
    SEL selector = NSSelectorFromString(name);
    Method method = class_getInstanceMethod([owner class], selector);
    char type[8] = {0};
    if (!method || method_getNumberOfArguments(method) != 2) return nil;
    method_getReturnType(method, type, sizeof(type));
    if (type[0] != '@') return nil;
    return ((id (*)(id, SEL))objc_msgSend)(owner, selector);
}
UIView *DYPlusNamedSubview(id owner, NSString *name, UIView *root) {
    if (!root) return nil;
    id value = DYPlusObjectProperty(owner, name);
    return [value isKindOfClass:UIView.class] && value != root && [value isDescendantOfView:root] ? value : nil;
}
static CGFloat DYPlusFeedBoundaryPointY(UIView *root, CGPoint top) {
    UIWindow *window = [root isKindOfClass:UIWindow.class] ? (UIWindow *)root : root.window;
    UIView *pendingCellContent = nil;
    UIView *cellContent = nil;
    UIScrollView *pager = nil;
    Class feedTableClass = NSClassFromString(@"AWEFeedTableView");
    for (UIView *node = root; node; node = node.superview) {
        if ([node isKindOfClass:UITableViewCell.class]) {
            pendingCellContent = ((UITableViewCell *)node).contentView;
        } else if ([node isKindOfClass:UICollectionViewCell.class]) {
            pendingCellContent = ((UICollectionViewCell *)node).contentView;
        } else if (pendingCellContent && [node isKindOfClass:UIScrollView.class]) {
            cellContent = pendingCellContent;
            pager = (id)node;
            pendingCellContent = nil;
            if (feedTableClass && [node isKindOfClass:feedTableClass]) {
                break;
            }
        }
    }
    if (pager && cellContent && window) {
        // 将当前 cell 归一化到分页视口顶部，再换算至 root；保留 root 的 bounds 原点。
        CGPoint pageTop = [pager convertPoint:pager.bounds.origin toView:window];
        CGPoint local = [root convertPoint:root.bounds.origin toView:cellContent];
        return root.bounds.origin.y + top.y - pageTop.y - local.y;
    }
    return window ? [window convertPoint:top toView:root].y : top.y;
}
void DYPlusRememberFeedBottomBoundary(UIView *view) {
    UIWindow *window=[view isKindOfClass:UIWindow.class]?(UIWindow *)view:view.window;
    // 长按期间玻璃底栏会先隐藏，原生 tabBar 随后移动；不能用中间状态覆盖起始锚点。
    if (gPlaybackOverlayActive && [gFeedBottomAnchors objectForKey:window]) return;
    UIView *bar = DYPlusFeedBottomBoundaryView(view);
    if (!bar) return;
    if (!gFeedBottomAnchors) gFeedBottomAnchors = [NSMapTable weakToStrongObjectsMapTable];
    DYPlusFeedBottomAnchor *anchor = [gFeedBottomAnchors objectForKey:window];
    if (!anchor) { anchor = [DYPlusFeedBottomAnchor new]; [gFeedBottomAnchors setObject:anchor forKey:window]; }
    CGFloat top = CGRectGetMinY([bar convertRect:bar.bounds toView:window]);
    anchor.distanceFromBottom = CGRectGetMaxY(window.bounds)-top;
    anchor.height=CGRectGetHeight([bar convertRect:bar.bounds toView:window]);
    if (!gPlaybackOverlayActive) gPlaybackOverlayReturning = NO;
    if (!gMediaLayoutSuspended) gMediaLayoutReturning = NO;
}
void DYPlusSetPlaybackOverlayActive(BOOL active) {
    if (active) {
        UIWindow *window = DYPlusActiveWindow();
        DYPlusRememberFeedBottomBoundary(window);
        gPlaybackOverlayReturning = NO;
    } else if (gPlaybackOverlayActive) {
        gPlaybackOverlayReturning = YES;
    }
    gPlaybackOverlayActive = active;
}
BOOL DYPlusPlaybackOverlayUsesSavedBoundary(void) {
    return gPlaybackOverlayActive || gPlaybackOverlayReturning || gMediaLayoutSuspended || gMediaLayoutReturning;
}
CGFloat DYPlusFeedBottomAnchorY(UIView *root, BOOL allowSavedBoundary) {
    UIWindow *window = [root isKindOfClass:UIWindow.class] ? (UIWindow *)root : root.window;
    if (!window) return NAN;
    DYPlusFeedBottomAnchor *locked=gPlaybackOverlayActive && allowSavedBoundary ? [gFeedBottomAnchors objectForKey:window] : nil;
    if (locked) return DYPlusFeedBoundaryPointY(root,CGPointMake(CGRectGetMidX(window.bounds),CGRectGetMaxY(window.bounds)-locked.distanceFromBottom));
    UIView *bar = DYPlusFeedBottomBoundaryView(root);
    if (bar) {
        DYPlusRememberFeedBottomBoundary(root);
        return DYPlusFeedBoundaryPointY(root,[bar convertPoint:bar.bounds.origin toView:window]);
    }
    DYPlusFeedBottomAnchor *saved = allowSavedBoundary ? [gFeedBottomAnchors objectForKey:window] : nil;
    if (!saved) return NAN;
    CGPoint top = CGPointMake(CGRectGetMidX(window.bounds),CGRectGetMaxY(window.bounds)-saved.distanceFromBottom);
    return DYPlusFeedBoundaryPointY(root,top);
}
CGFloat DYPlusFeedBottomCenterY(UIView *root, BOOL allowSaved) {
    UIWindow *window = [root isKindOfClass:UIWindow.class] ? (UIWindow *)root : root.window;
    if (!window) return NAN;
    UIView *bar=DYPlusFeedBottomBoundaryView(root);
    DYPlusFeedBottomAnchor *saved=[gFeedBottomAnchors objectForKey:window];
    if (bar && !(gPlaybackOverlayActive && allowSaved && saved)) {
        DYPlusRememberFeedBottomBoundary(root);
        CGRect rect=[bar convertRect:bar.bounds toView:window];
        return DYPlusFeedBoundaryPointY(root,CGPointMake(CGRectGetMidX(rect),CGRectGetMidY(rect)));
    }
    if (!allowSaved || !saved) return NAN;
    return DYPlusFeedBoundaryPointY(root,CGPointMake(CGRectGetMidX(window.bounds),CGRectGetMaxY(window.bounds)-saved.distanceFromBottom+saved.height*0.5));
}
CGFloat DYPlusFeedBottomBoundaryY(UIView *root, UIView *bar) {
    UIWindow *window = [root isKindOfClass:UIWindow.class] ? (UIWindow *)root : root.window;
    if (!DYPlusBoundaryVisible(bar, window)) return NAN;
    return DYPlusFeedBoundaryPointY(root,[bar convertPoint:bar.bounds.origin toView:window]);
}
UIWindow *DYPlusActiveWindow(void) {
    UIWindow *fallback = nil;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class] || scene.activationState != UISceneActivationStateForegroundActive) continue;
        for (UIWindow *window in ((UIWindowScene *)scene).windows) {
            if (window.isKeyWindow && !window.hidden) return window;
            if (!fallback && !window.hidden && window.alpha > 0 && window.windowLevel == UIWindowLevelNormal && window.rootViewController) fallback = window;
        }
    }
    return fallback;
}
CGRect DYPlusActiveWindowBounds(void) {
    UIWindow *window = DYPlusActiveWindow();
    if (!window) {
        for (UIWindow *candidate in UIApplication.sharedApplication.windows) {
            if (candidate.isKeyWindow && !candidate.hidden) {
                window = candidate;
                break;
            }
        }
    }
    if (window && !CGRectIsEmpty(window.bounds)) {
        return window.bounds;
    }
    return [UIScreen mainScreen].bounds;
}
UIViewController *DYPlusVisibleViewController(UIViewController *root) {
    UIViewController *current = root;
    NSHashTable *visited = [NSHashTable hashTableWithOptions:NSPointerFunctionsObjectPointerPersonality];
    for (NSUInteger depth = 0; current && depth < 64; depth++) {
        if ([visited containsObject:current]) break;
        [visited addObject:current];
        UIViewController *next = nil;
        if (current.presentedViewController && !current.presentedViewController.isBeingDismissed) next = current.presentedViewController;
        else if ([current isKindOfClass:UINavigationController.class]) next = ((UINavigationController *)current).visibleViewController;
        else if ([current isKindOfClass:UITabBarController.class]) next = ((UITabBarController *)current).selectedViewController;
        if (!next || next == current) break;
        current = next;
    }
    return current;
}
