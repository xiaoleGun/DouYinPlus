//
//  DYPlusUtilsTraversal.m
//  DYYY
//
//  视图/控制器层级遍历、玻璃 flex 判断。
//

#import "Core/Utilities/DYPlusUtils.h"
#import "Core/UI/DYPlusUIContext.h"
#import "Features/Live/DYPlusLiveBottomAvoidance.h"
#import "Diagnostics/DYPlusUILog.h"
#import <math.h>
#import <objc/runtime.h>
#import <objc/message.h>

BOOL DYPlusUsesNativeVideoDetailLayout(UIView *view) {
    Class tableClass = NSClassFromString(@"AWEAwemeDetailTableView");
    for (UIView *node = view; node; node = node.superview) {
        if (tableClass && [node isKindOfClass:tableClass]) return YES;
    }
    Class detailClass = NSClassFromString(@"AWEAwemeDetailTableViewController");
    Class cellClass = NSClassFromString(@"AWEAwemeDetailCellViewController");
    Class mixClass = NSClassFromString(@"AWEMixVideoPanelDetailTableViewController");
    UIViewController *controller = [DYPlusUtils findViewControllerFromView:view];
    for (NSUInteger depth = 0; controller && depth < 16; depth++, controller = controller.parentViewController) {
        NSString *name = NSStringFromClass(controller.class);
        if ((detailClass && [controller isKindOfClass:detailClass])
            || (cellClass && [controller isKindOfClass:cellClass])
            || (mixClass && [controller isKindOfClass:mixClass])
            || [name containsString:@"UserHomeViewController"]
            || [name containsString:@"ProfileViewController"]) return YES;
    }
    return NO;
}

CGRect DYPlusFullscreenViewportFrame(UIView *view, CGRect proposed) {
    UIView *parent = view.superview;
    CGRect bounds = parent.bounds;
    if (!parent || DYPlusUsesNativeVideoDetailLayout(view) || [view isKindOfClass:UIScrollView.class]
        || [parent isKindOfClass:UIScrollView.class]
        || fabs(bounds.origin.x) > 0.5 || fabs(bounds.origin.y) > 0.5
        || !CGAffineTransformIsIdentity(view.transform)
        || !isfinite(proposed.origin.y) || !isfinite(proposed.size.height)
        || !isfinite(proposed.size.width) || CGRectIsEmpty(bounds)
        || fabs(CGRectGetWidth(proposed) - CGRectGetWidth(bounds)) > 0.5) return proposed;
    CGFloat height = CGRectGetHeight(bounds) - CGRectGetMinY(proposed);
    if (isfinite(height) && height > 0.0) proposed.size.height = height;
    return proposed;
}

// 分页、行高与 contentOffset 保持一致：恢复 23:37 版全屏画布。
// 只在高度档位实际变化时重算行缓存，不复制或搬运视频，不修改玻璃。
@interface DYPlusFullscreenFeedState : NSObject
@property(nonatomic) CGRect nativeFrame;
@property(nonatomic) CGFloat lastHeight;
@property(nonatomic) CGFloat fullHeight;
@property(nonatomic) CGFloat originalRowHeight;
@property(nonatomic) CGFloat originalEstimate;
@property(nonatomic) BOOL pending;
@property(nonatomic, strong) NSIndexPath *anchor;
@property(nonatomic) CGFloat fraction;
@property(nonatomic, weak) UIView *overflowParent;
@property(nonatomic) BOOL originalClips;
@property(nonatomic) BOOL changedClips;
@end
@implementation DYPlusFullscreenFeedState
@end
static char kFullscreenFeedState;
static NSHashTable<UIView *> *gFullscreenFeeds;
static NSHashTable<UIView *> *gFullscreenBackgroundCells;
static char kFullscreenBackgroundTail;

static UITableView *DYPlusHomeFeed(UIView *view) {
    if (DYPlusUsesNativeVideoDetailLayout(view)) return nil;
    for (UIView *node = view; node; node = node.superview) {
        if ([NSStringFromClass(node.class) isEqualToString:@"AWEFeedTableView"]
            && [node isKindOfClass:UITableView.class]) return (UITableView *)node;
    }
    return nil;
}

CGFloat DYPlusFullscreenPageHeight(UIView *feed) {
    if (!DYPlusCachedBool(@"DYYYisEnableFullScreen") || DYPlusHomeFeed(feed) != feed
        || !feed.superview
        || DYPlusViewControllerChainLooksLikeChat([DYPlusUtils findViewControllerFromView:feed])) return 0;
    DYPlusFullscreenFeedState *state = objc_getAssociatedObject(feed,&kFullscreenFeedState);
    BOOL transitioning = DYPlusMediaLayoutSuspended() || DYPlusPlaybackOverlayUsesSavedBoundary();
    for (UIView *node = feed; node && node != feed.window; node = node.superview) {
        if (!CGAffineTransformIsIdentity(node.transform)) { transitioning = YES; break; }
    }
    if (transitioning && state.fullHeight > 0 && (!feed.window || feed.window.bounds.size.height > feed.window.bounds.size.width)) return state.fullHeight;
    CGRect bounds = feed.superview.bounds;
    if (CGRectIsEmpty(bounds) || fabs(bounds.origin.y) > 0.5 || bounds.size.height <= bounds.size.width
        || fabs(feed.bounds.size.width - bounds.size.width) > 0.5) return 0;
    if (transitioning) return bounds.size.height;
    UIView *parent = feed.superview;
    UIWindow *window = feed.window;
    if (window && (DYPlusFeedBottomBoundaryView(feed) || state.fullHeight>0)
        && fabs(bounds.size.width-window.bounds.size.width) < 0.5) {
        CGFloat origin = [parent convertPoint:parent.bounds.origin toView:window].y;
        CGFloat available = CGRectGetMaxY(window.bounds)-origin;
        if (origin >= 0 && bounds.size.height >= window.bounds.size.height*0.5 && available > bounds.size.height) return available;
    }
    return bounds.size.height;
}

static void DYPlusCaptureFullscreenAnchor(UITableView *feed, DYPlusFullscreenFeedState *state) {
    if (state.anchor) return;
    NSIndexPath *index = [feed indexPathForRowAtPoint:CGPointMake(feed.bounds.size.width * 0.5, feed.contentOffset.y + 1)];
    if (index) {
        CGRect rect = [feed rectForRowAtIndexPath:index];
        state.anchor = index;
        state.fraction = rect.size.height > 0 ? (feed.contentOffset.y - rect.origin.y) / rect.size.height : 0;
    }
}

CGRect DYPlusFullscreenFeedFrame(UIView *view, CGRect proposed) {
    if (DYPlusMediaLayoutSuspended() || !CGAffineTransformIsIdentity(view.transform)) return proposed;
    CGFloat height = DYPlusFullscreenPageHeight(view);
    DYPlusFullscreenFeedState *state = objc_getAssociatedObject(view, &kFullscreenFeedState);
    if (height > 0) {
        UITableView *feed = (UITableView *)view;
        if (!state) {
            state = [DYPlusFullscreenFeedState new];
            state.nativeFrame = proposed;
            state.originalRowHeight = feed.rowHeight;
            state.originalEstimate = feed.estimatedRowHeight;
            objc_setAssociatedObject(view, &kFullscreenFeedState, state, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        if (height > view.superview.bounds.size.height+0.5 && view.superview.clipsToBounds) {
            if (!state.changedClips) {
                state.overflowParent = view.superview; state.originalClips = YES; state.changedClips = YES;
            }
            view.superview.clipsToBounds = NO;
        }
        if (proposed.size.height > 0 && proposed.size.height < height - 0.5) state.nativeFrame = proposed;
        state.fullHeight = height;
        if (fabs(feed.bounds.size.height - height) > 0.5) DYPlusCaptureFullscreenAnchor(feed, state);
        proposed.size.height = height;
    } else if (state && view.superview && fabs(proposed.size.width - state.nativeFrame.size.width) < 0.5) {
        // 只还原接管过的首页；详情/横屏的原生新 frame 不能被旧基线覆盖。
        if (!DYPlusUsesNativeVideoDetailLayout(view) && view.superview.bounds.size.height > view.superview.bounds.size.width
            && fabs(proposed.size.height - state.fullHeight) < 0.5) {
            DYPlusCaptureFullscreenAnchor((UITableView *)view, state);
            proposed = state.nativeFrame;
        }
    }
    return proposed;
}

void DYPlusRefreshFullscreenFeedLayout(UIView *view) {
    if (!NSThread.isMainThread || ![view isKindOfClass:UITableView.class] || DYPlusHomeFeed(view) != view) return;
    if (!gFullscreenFeeds) gFullscreenFeeds = [NSHashTable weakObjectsHashTable];
    [gFullscreenFeeds addObject:view];
    if (DYPlusMediaLayoutSuspended() || !CGAffineTransformIsIdentity(view.transform)) return;
    UITableView *feed = (UITableView *)view;
    CGRect wanted = DYPlusFullscreenFeedFrame(feed, feed.frame);
    if (!CGRectEqualToRect(wanted, feed.frame)) feed.frame = wanted;
    DYPlusFullscreenFeedState *state = objc_getAssociatedObject(feed, &kFullscreenFeedState);
    if (!state || state.pending || fabs(state.lastHeight - feed.bounds.size.height) < 0.5
        || feed.tracking || feed.decelerating || !feed.window) return;
    DYPlusCaptureFullscreenAnchor(feed, state);
    state.pending = YES;
    __weak UITableView *weakFeed = feed;
    [NSRunLoop.mainRunLoop performBlock:^{
        UITableView *table = weakFeed;
        state.pending = NO;
        if (!table) return;
        if (table.tracking || table.decelerating || table.hasUncommittedUpdates) {
            [table setNeedsLayout];
            return;
        }
        [UIView performWithoutAnimation:^{
            NSIndexPath *index = state.anchor;
            CGFloat fraction = state.fraction;
            // begin/endUpdates 只重算可见行，离屏行仍可能是旧高度。
            // 尺寸切换时完整清除 UIKit 行高缓存；不刷新网络数据/模型，不搬运视频。
            state.lastHeight = table.bounds.size.height;
            table.rowHeight = state.lastHeight;
            table.estimatedRowHeight = 0; // 离屏行不能继续复用上一档的预估高度。
            [table reloadData];
            [table layoutIfNeeded];
            if (index && index.section < table.numberOfSections && index.row < [table numberOfRowsInSection:index.section]) {
                CGRect row = [table rectForRowAtIndexPath:index];
                CGFloat y = row.origin.y + fraction * row.size.height;
                CGFloat maxY = MAX(-table.adjustedContentInset.top,
                    table.contentSize.height - table.bounds.size.height + table.adjustedContentInset.bottom);
                y = MIN(maxY, MAX(-table.adjustedContentInset.top, y));
                [table setContentOffset:CGPointMake(table.contentOffset.x, y) animated:NO];
            }
            state.anchor = nil;
        }];
        if (DYPlusFullscreenPageHeight(table) <= 0) {
            if (fabs(table.rowHeight - state.lastHeight) < 0.5) table.rowHeight = state.originalRowHeight;
            if (table.estimatedRowHeight == 0) table.estimatedRowHeight = state.originalEstimate;
            if (state.changedClips && !state.overflowParent.clipsToBounds) state.overflowParent.clipsToBounds = state.originalClips;
            objc_setAssociatedObject(table, &kFullscreenFeedState, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    }];
}

void DYPlusRefreshFullscreenFeeds(void) {
    if (!NSThread.isMainThread) return;
    if (!DYPlusCachedBool(@"DYYYisEnableFullScreen")) {
        for (UIView *cell in gFullscreenBackgroundCells.allObjects) {
            [objc_getAssociatedObject(cell,&kFullscreenBackgroundTail) removeFromSuperview];
            objc_setAssociatedObject(cell,&kFullscreenBackgroundTail,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    }
    for (UIView *feed in gFullscreenFeeds.allObjects) {
        if (!feed.window) continue;
        DYPlusRefreshFullscreenFeedLayout(feed);
        DYPlusRefreshFeedInformationTree(feed);
    }
    DYPlusRefreshFeedInformationOverlays();
}


static char kInformationOriginal, kInformationApplied, kInformationCenter, kInformationMembers, kInformationNativeFrame;
static char kInformationExternalOwner;
static NSUInteger gInformationExternalWrites;
static BOOL gInformationEverAttached;
static BOOL gUpdatingInformation, gUpdatingFastSpeed;
static NSHashTable<UIView *> *gInformationRoots, *gFastSpeedRoots, *gLandscapeEntries, *gCommerceRoots;
static char kFastSpeedMembers;
@interface DYPlusInformationAnchor : NSObject
@property(nonatomic,weak) UIView *root;
@property(nonatomic) CGFloat bottomInset;
@property(nonatomic) CGFloat clearance;
@property(nonatomic) BOOL fixed;
@end
@implementation DYPlusInformationAnchor @end
static char kInformationAnchor;
static UIView *DYPlusFeedCellContent(UIView *view);
static CGFloat DYPlusVideoSourceRatio(UIView *view);
static BOOL DYPlusInformationContextAllowed(UIView *root);

static BOOL DYPlusInformationSearchView(UIView *view) {
    for (NSString *name in @[@"AWEFeedRelatedSearchTipView", @"AWEFeedBottomBarRelatedSearchTipView",
                             @"AWEPlayInteractionSearchAnchorView"]) {
        Class cls = NSClassFromString(name);
        if (cls && [view isKindOfClass:cls]) return YES;
    }
    return NO;
}

static BOOL DYPlusInformationFastSpeedView(UIView *view) {
    Class cls = NSClassFromString(@"AFDFastSpeedView");
    return cls && [view isKindOfClass:cls];
}

static BOOL DYPlusInformationVisible(UIView *view) {
    if (CGRectIsEmpty(view.bounds)) return NO;
    for (UIView *node = view; node; node = node.superview) {
        if (node.hidden || node.alpha < 0.01 || node.layer.opacity < 0.01) return NO;
    }
    return YES;
}

static BOOL DYPlusInformationProgressView(UIView *view) {
    return [@[@"AWEGCPAlbumProgressContainer",@"AWEGCPAlbumProgressView",@"AWESearchAlbumProgressContainer",
        @"POIMediaPlayerAlbumProgressContainerView",@"AWEDProgressCoreContainer",@"AWEStoryProgressContainerView",@"AWEDPlayerProgressContainerView",
        @"AWEPlayInteractionProgressContainerView"] containsObject:NSStringFromClass(view.class)];
}
static void DYPlusCollectInformationProgress(UIView *view,NSUInteger depth,NSUInteger *budget,NSMutableArray *out) {
    if (!view || !depth || !*budget || !DYPlusInformationVisible(view)) return;
    --*budget;
    if (DYPlusInformationProgressView(view)) {[out addObject:view];return;}
    if ([view isKindOfClass:UIImageView.class] || [view isKindOfClass:UIVisualEffectView.class]) return;
    for (UIView *child in view.subviews) DYPlusCollectInformationProgress(child,depth-1,budget,out);
}
static BOOL DYPlusInformationIsMember(UIView *view) {
    Class stack = NSClassFromString(@"AWEElementStackView");
    if (stack && [view isKindOfClass:stack]) return YES;
    NSString *name = NSStringFromClass(view.class);
    return [@[@"AWEDPlayerProgressContainerView", @"AWEPlayInteractionProgressContainerView",
        @"AWEDProgressCoreContainer", @"AWEStoryProgressContainerView", @"AWEStoryProgressSlideView", @"AWEFeedRelatedSearchTipView",
        @"AWEPlayInteractionSearchAnchorView", @"AWEFeedBottomBarRelatedSearchTipView",
        @"AWEFeedSameStyleShootView", @"AFDCancelMuteAwemeView", @"AWEIMFeedBottomQuickEmojiInputBar", @"AWEGCPAlbumProgressContainer", @"AWEGCPAlbumProgressView", @"AWESearchAlbumProgressContainer", @"POIMediaPlayerAlbumProgressContainerView"] containsObject:name];
}

static BOOL DYPlusReadArticleEntry(UIView *view) {
    if ([view isKindOfClass:UILabel.class] || [view isKindOfClass:UIImageView.class]
        || [view isKindOfClass:UIVisualEffectView.class] || view.bounds.size.height > 80 || view.bounds.size.width < 80) return NO;
    if ([view.accessibilityLabel isEqualToString:@"阅读文章"] || [DYPlusObjectProperty(view,@"currentTitle") isEqual:@"阅读文章"]) return YES;
    NSMutableArray<UIView *> *pending = [NSMutableArray arrayWithObject:view];
    NSUInteger budget = 16;
    BOOL found = NO;
    while (pending.count && budget--) {
        UIView *node = pending.lastObject; [pending removeLastObject];
        id text = DYPlusObjectProperty(node,@"text");
        if ([text isKindOfClass:NSAttributedString.class]) text = [text string];
        if ([text isKindOfClass:NSString.class] && [text length]) {
            if (![text isEqualToString:@"阅读文章"]) return NO;
            found = YES;
        }
        [pending addObjectsFromArray:node.subviews];
    }
    return found;
}

static void DYPlusCollectInformationMembers(UIView *view, NSUInteger depth, NSUInteger *budget, NSMutableArray *members) {
    if (!depth || !*budget) return;
    for (UIView *child in view.subviews) {
        if (!*budget) break;
        --*budget;
        if ([NSStringFromClass(child.class) containsString:@"LivePreStream"]) continue;
        if (DYPlusInformationFastSpeedView(child)) continue; // 快进覆盖层只定位其具名提示区域。
        if (DYPlusInformationIsMember(child) || DYPlusReadArticleEntry(child)) [members addObject:child]; // 最外层唯一所有者。
        else if (![child isKindOfClass:UIScrollView.class] && ![child isKindOfClass:UIImageView.class]
            && ![child isKindOfClass:UIControl.class] && ![child isKindOfClass:UIVisualEffectView.class]) {
            DYPlusCollectInformationMembers(child, depth-1, budget, members);
        }
    }
}

static NSArray<UIView *> *DYPlusInformationMembers(UIView *root) {
    NSMutableArray *members = [NSMutableArray arrayWithCapacity:5];
    // 40.7.0 公开的只读视图 getter；不用把 AWEElementContainer 管理对象当 UIView。
    id owner = root.nextResponder;
    for (NSString *name in @[@"leftContainerView", @"bottomContainerView", @"rightContainerView"]) {
        UIView *container = DYPlusNamedSubview(owner, name, root);
        if (container && ![members containsObject:container]) [members addObject:container];
    }
    NSUInteger budget = 240;
    NSMutableArray *fallback = [NSMutableArray array];
    DYPlusCollectInformationMembers(root, 7, &budget, fallback);
    UIView *cell=DYPlusFeedCellContent(root);
    if (cell && cell!=root) {
        NSMutableArray *pending=[NSMutableArray arrayWithArray:cell.subviews];
        NSUInteger remaining=100;
        while (pending.count && remaining--) {
            UIView *node=pending.lastObject;[pending removeLastObject];
            if ([NSStringFromClass(node.class) isEqualToString:@"AFDCancelMuteAwemeView"] && ![fallback containsObject:node]) [fallback addObject:node];
            else if (![node isKindOfClass:UIVisualEffectView.class]) [pending addObjectsFromArray:node.subviews];
        }
    }
    for (UIView *candidate in fallback) {
        BOOL covered = NO;
        for (UIView *container in members) {
            if ([candidate isDescendantOfView:container]) { covered = YES; break; }
        }
        if (!covered) [members addObject:candidate];
    }
    // getter 偶尔指向同一祖先/子孙，只接管最外层，避免重复平移。
    NSIndexSet *nested = [members indexesOfObjectsPassingTest:^BOOL(UIView *candidate, NSUInteger index, BOOL *stop) {
        for (UIView *other in members) if (candidate != other && [candidate isDescendantOfView:other]) return YES;
        return NO;
    }];
    [members removeObjectsAtIndexes:nested];
    return members;
}

static BOOL DYPlusInformationHostRepositioned(UIView *view) {
    NSValue *center = objc_getAssociatedObject(view, &kInformationCenter);
    NSValue *applied = objc_getAssociatedObject(view, &kInformationApplied);
    return center && applied && CGAffineTransformEqualToTransform(view.transform, applied.CGAffineTransformValue)
        && (fabs(view.center.x - center.CGPointValue.x) > 0.5 || fabs(view.center.y - center.CGPointValue.y) > 0.5);
}

static void DYPlusRestoreInformationMember(UIView *view) {
    if (objc_getAssociatedObject(view,&kInformationExternalOwner)) return;
    objc_setAssociatedObject(view,&kInformationAnchor,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NSValue *original = objc_getAssociatedObject(view, &kInformationOriginal);
    NSValue *applied = objc_getAssociatedObject(view, &kInformationApplied);
    if (!original) return;
    BOOL repositioned = DYPlusInformationHostRepositioned(view);
    objc_setAssociatedObject(view, &kInformationOriginal, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(view, &kInformationApplied, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(view, &kInformationCenter, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(view, &kInformationNativeFrame, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (applied && CGAffineTransformEqualToTransform(view.transform, applied.CGAffineTransformValue)) {
        if (repositioned) {
            view.center = CGPointMake(view.center.x + view.transform.tx - original.CGAffineTransformValue.tx,
                                      view.center.y + view.transform.ty - original.CGAffineTransformValue.ty);
        }
        view.transform = original.CGAffineTransformValue;
    }
}

static BOOL DYPlusInformationHasPlacement(UIView *view) {
    if (!gInformationEverAttached) return NO;
    NSValue *original = objc_getAssociatedObject(view, &kInformationOriginal);
    if (!original) return NO;
    NSValue *applied = objc_getAssociatedObject(view, &kInformationApplied);
    return original && applied && CGAffineTransformEqualToTransform(view.transform,applied.CGAffineTransformValue);
}
BOOL DYPlusInformationGeometryManaged(UIView *view) {
    if (!NSThread.isMainThread || gUpdatingInformation || gUpdatingFastSpeed || gInformationExternalWrites) return NO;
    return DYPlusInformationHasPlacement(view);
}

void DYPlusBeginExternalInformationWrite(void) { ++gInformationExternalWrites; }
void DYPlusEndExternalInformationWrite(void) { if (gInformationExternalWrites) --gInformationExternalWrites; }
CGAffineTransform DYPlusInformationOriginalTransform(UIView *view) {
    NSValue *value = objc_getAssociatedObject(view,&kInformationOriginal);
    return value ? value.CGAffineTransformValue : view.transform;
}
void DYPlusForgetExternalInformationGeometry(UIView *view) {
    objc_setAssociatedObject(view,&kInformationAnchor,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(view,&kInformationOriginal,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(view,&kInformationApplied,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(view,&kInformationCenter,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(view,&kInformationNativeFrame,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(view,&kInformationExternalOwner,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
void DYPlusTrackExternalInformationGeometry(UIView *view, CGAffineTransform original, CGAffineTransform applied) {
    // 复用普通视频的容器进入直播时，不能继续使用上一页的文字/进度锚点。
    objc_setAssociatedObject(view,&kInformationAnchor,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    gInformationEverAttached = YES;
    objc_setAssociatedObject(view,&kInformationOriginal,[NSValue valueWithCGAffineTransform:original],OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(view,&kInformationApplied,[NSValue valueWithCGAffineTransform:applied],OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(view,&kInformationCenter,[NSValue valueWithCGPoint:view.center],OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(view,&kInformationNativeFrame,[NSValue valueWithCGRect:CGRectOffset(view.frame,original.tx-applied.tx,original.ty-applied.ty)],OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(view,&kInformationExternalOwner,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static BOOL DYPlusInformationHoldForHiddenBar(UIView *view) {
    if (!view.window || objc_getAssociatedObject(view,&kInformationExternalOwner)) return NO;
    for (UIView *root=view.superview;root;root=root.superview) {
        if (![gInformationRoots containsObject:root]) continue;
        if (!DYPlusInformationContextAllowed(root)) return NO;
        return !DYPlusFeedBottomBoundaryView(root) && isfinite(DYPlusFeedBottomAnchorY(root,YES));
    }
    return NO;
}

CGRect DYPlusInformationFrameForHostWrite(UIView *view, CGRect frame) {
    if (!DYPlusInformationGeometryManaged(view)) return frame;
    if (DYPlusInformationHoldForHiddenBar(view) && fabs(frame.size.width-view.frame.size.width)<0.5
        && fabs(frame.size.height-view.frame.size.height)<0.5) return view.frame;
    CGAffineTransform original = [objc_getAssociatedObject(view,&kInformationOriginal) CGAffineTransformValue];
    CGAffineTransform applied = [objc_getAssociatedObject(view,&kInformationApplied) CGAffineTransformValue];
    NSValue *native = objc_getAssociatedObject(view,&kInformationNativeFrame);
    // 兼容宿主以当前 frame 做相对调整；绝对原生 frame 则保留正在应用的位移。
    if (CGRectEqualToRect(frame,view.frame)) return frame;
    if (native && fabs(frame.origin.y-view.frame.origin.y)+0.5 < fabs(frame.origin.y-native.CGRectValue.origin.y)) return frame;
    return CGRectOffset(frame,applied.tx-original.tx,applied.ty-original.ty);
}

CGPoint DYPlusInformationCenterForHostWrite(UIView *view, CGPoint center) {
    return DYPlusInformationGeometryManaged(view) && DYPlusInformationHoldForHiddenBar(view) ? view.center : center;
}

CGAffineTransform DYPlusInformationTransformForHostWrite(UIView *view, CGAffineTransform transform) {
    if (!DYPlusInformationGeometryManaged(view)) return transform;
    CGAffineTransform original = [objc_getAssociatedObject(view,&kInformationOriginal) CGAffineTransformValue];
    CGAffineTransform applied = [objc_getAssociatedObject(view,&kInformationApplied) CGAffineTransformValue];
    if (CGAffineTransformEqualToTransform(transform,applied)) return transform;
    CGAffineTransform wanted = transform;
    wanted.tx += applied.tx-original.tx;
    wanted.ty += applied.ty-original.ty;
    objc_setAssociatedObject(view,&kInformationOriginal,[NSValue valueWithCGAffineTransform:transform],OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(view,&kInformationApplied,[NSValue valueWithCGAffineTransform:wanted],OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return wanted;
}

void DYPlusInformationDidWriteGeometry(UIView *view) {
    if (!DYPlusInformationGeometryManaged(view)) return;
    DYPlusInformationAnchor *pin=objc_getAssociatedObject(view,&kInformationAnchor);
    UIView *root=pin.root;
    if (root.window && view.window==root.window && !DYPlusMediaLayoutSuspended() && CGAffineTransformIsIdentity(root.transform)
        && (DYPlusCachedBool(@"DYYYisEnableFullScreen") || DYPlusCachedBool(@"DYYYGlassTabBar"))) {
        CGFloat edge=[view convertPoint:CGPointMake(CGRectGetMidX(view.bounds),CGRectGetMaxY(view.bounds)-pin.bottomInset) toView:root].y;
        CGFloat target=DYPlusFeedBottomAnchorY(root,YES)-pin.clearance;
        if (isfinite(target) && (pin.fixed ? fabs(target-edge)>0.1 : edge>target+0.1)) {
            CGPoint a=[root convertPoint:CGPointZero toView:view.superview];
            CGPoint b=[root convertPoint:CGPointMake(0,target-edge) toView:view.superview];
            CGAffineTransform fixed=view.transform;fixed.tx+=b.x-a.x;fixed.ty+=b.y-a.y;
            DYPlusBeginExternalInformationWrite();
            [UIView performWithoutAnimation:^{view.transform=fixed;}];
            DYPlusEndExternalInformationWrite();
            objc_setAssociatedObject(view,&kInformationApplied,[NSValue valueWithCGAffineTransform:fixed],OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    }
    CGAffineTransform original = [objc_getAssociatedObject(view,&kInformationOriginal) CGAffineTransformValue];
    CGAffineTransform applied = [objc_getAssociatedObject(view,&kInformationApplied) CGAffineTransformValue];
    objc_setAssociatedObject(view,&kInformationCenter,[NSValue valueWithCGPoint:view.center],OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    CGRect native = CGRectOffset(view.frame,original.tx-applied.tx,original.ty-applied.ty);
    objc_setAssociatedObject(view,&kInformationNativeFrame,[NSValue valueWithCGRect:native],OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

void DYPlusPrepareFullscreenInformationLayout(UIView *view) {
    if (!view || !NSThread.isMainThread || gUpdatingInformation) return;
    if ([gInformationRoots containsObject:view]
        || [NSStringFromClass(view.nextResponder.class) isEqualToString:@"AWEPlayInteractionViewController"]) {
        NSHashTable *previous = objc_getAssociatedObject(view, &kInformationMembers);
        NSArray *current = DYPlusInformationMembers(view);
        for (UIView *member in previous.allObjects) if (![current containsObject:member]) DYPlusRestoreInformationMember(member);
        // 在布局前不临时还原有效位移，避免倍速、取消静音和评论动画记录一个向下的中间态。
    } else if (!DYPlusInformationGeometryManaged(view)) DYPlusRestoreInformationMember(view);
}

static CGAffineTransform DYPlusInformationBaseline(UIView *view) {
    NSValue *original = objc_getAssociatedObject(view, &kInformationOriginal);
    NSValue *applied = objc_getAssociatedObject(view, &kInformationApplied);
    return original && applied && CGAffineTransformEqualToTransform(view.transform, applied.CGAffineTransformValue)
        ? original.CGAffineTransformValue : view.transform;
}

static CGRect DYPlusInformationBaselineRect(UIView *view, UIView *root) {
    CGRect rect = [view convertRect:view.bounds toView:root];
    if (DYPlusInformationHostRepositioned(view)) return rect;
    CGAffineTransform base = DYPlusInformationBaseline(view);
    CGPoint origin = [view.superview convertPoint:CGPointZero toView:root];
    CGPoint shifted = [view.superview convertPoint:CGPointMake(view.transform.tx - base.tx, view.transform.ty - base.ty) toView:root];
    return CGRectOffset(rect, origin.x - shifted.x, origin.y - shifted.y);
}

// 在分页的静止坐标中定位，不把 contentOffset/滑动过程的位移算进底栏避让。
static CGFloat DYPlusInformationBoundary(UIView *root) {
    // 原声/作者页返回时，宿主先恢复视频和按钮，再显示底栏；沿用同窗真实边界。
    return DYPlusFeedBottomAnchorY(root,YES);
}

static NSMapTable<UIView *,NSValue *> *gInformationMeasureCache;
static __weak UIView *gInformationMeasuredMember;
static NSUInteger gInformationMeasureRemaining;
static CFTimeInterval gInformationMeasureDeadline;
static BOOL gInformationMeasureExhausted;
static CGRect DYPlusInformationOccupiedRectWalk(UIView *view, UIView *root, NSUInteger depth, NSUInteger *remaining) {
    if (!*remaining || (gInformationMeasureCache && (!gInformationMeasureRemaining || CACurrentMediaTime()>gInformationMeasureDeadline))) {
        gInformationMeasureExhausted=YES;return CGRectNull;
    }
    --*remaining;if (gInformationMeasureCache) --gInformationMeasureRemaining;
    if ([view isKindOfClass:UIVisualEffectView.class] || (!DYPlusInformationProgressView(gInformationMeasuredMember) && DYPlusInformationProgressView(view))) return CGRectNull;
    if (!DYPlusInformationVisible(view) || DYPlusInformationFastSpeedView(view)) return CGRectNull;
    // 推荐栏背景及点击区域同样不能压入玻璃底栏，不能只测内层 UILabel。
    if (DYPlusInformationSearchView(view)) return [view convertRect:view.bounds toView:root];
    id text = DYPlusObjectProperty(view,@"text");
    BOOL drawnLine=view.bounds.size.height<=12 && ((view.backgroundColor && CGColorGetAlpha(view.backgroundColor.CGColor)>0.01)
        || [NSStringFromClass(view.class) containsString:@"Progress"]);
    if (!view.subviews.count && ![text length] && ![view isKindOfClass:UILabel.class]
        && ![view isKindOfClass:UIImageView.class] && ![view isKindOfClass:UIControl.class]
        && ![view isKindOfClass:UITextView.class] && !drawnLine) return CGRectNull;
    if (!depth || !view.subviews.count || [text isKindOfClass:NSString.class] || [text isKindOfClass:NSAttributedString.class]
        || [view isKindOfClass:UILabel.class] || [view isKindOfClass:UIImageView.class]
        || [view isKindOfClass:UIControl.class] || [view isKindOfClass:UITextView.class]) {
        return [view convertRect:view.bounds toView:root];
    }
    CGRect result = CGRectNull;
    for (UIView *child in view.subviews) {
        if (!*remaining || gInformationMeasureExhausted) break;
        CGRect rect = DYPlusInformationOccupiedRectWalk(child, root, depth-1,remaining);
        if (!CGRectIsNull(rect)) result = CGRectIsNull(result) ? rect : CGRectUnion(result, rect);
    }
    return result; // 子树全隐藏时不以空容器的高度制造占位。
}

static void DYPlusCollectSearchObstacles(UIView *view, UIView *root, NSUInteger depth, NSUInteger *budget, NSMutableArray<UIView *> *obstacles) {
    if (!depth || !*budget || !DYPlusInformationVisible(view) || DYPlusInformationFastSpeedView(view)) return;
    --*budget;
    if (DYPlusInformationSearchView(view)) {
        // 使用推荐栏整个点击区域；只有文字短也必须给右侧操作留下完整的推荐栏槽位。
        CGRect rect = [view convertRect:view.bounds toView:root];
        if (!CGRectIsEmpty(rect) && CGRectGetMaxY(rect) >= root.bounds.size.height*0.45) [obstacles addObject:view];
        return;
    }
    if ([view isKindOfClass:UIImageView.class] || [view isKindOfClass:UIControl.class]
        || [view isKindOfClass:UIVisualEffectView.class]) return;
    for (UIView *child in view.subviews) DYPlusCollectSearchObstacles(child, root, depth-1, budget, obstacles);
}

static CGRect DYPlusInformationContentRect(UIView *view, UIView *root) {
    NSValue *cached=[gInformationMeasureCache objectForKey:view];
    if (cached) return cached.CGRectValue;
    NSUInteger remaining=384;
    gInformationMeasuredMember=view;
    CGRect rect = DYPlusInformationOccupiedRectWalk(view, root, 6,&remaining);
    gInformationMeasuredMember=nil;
    if (!remaining || gInformationMeasureExhausted) {gInformationMeasureExhausted=YES;return CGRectNull;}
    if (CGRectIsNull(rect)) return rect;
    CGRect current = [view convertRect:view.bounds toView:root];
    CGRect base = DYPlusInformationBaselineRect(view, root);
    rect=CGRectOffset(rect, base.origin.x-current.origin.x, base.origin.y-current.origin.y);
    [gInformationMeasureCache setObject:[NSValue valueWithCGRect:rect] forKey:view];
    return rect;
}

static BOOL DYPlusInformationContextAllowed(UIView *root) {
    if (DYPlusLivePreviewOwnsView(root) || DYPlusUsesNativeVideoDetailLayout(root)
        || DYPlusViewControllerChainLooksLikeChat([DYPlusUtils findViewControllerFromView:root])) return NO;
    for (UIViewController *vc = [DYPlusUtils findViewControllerFromView:root]; vc; vc = vc.parentViewController) {
        if ([NSStringFromClass(vc.class) containsString:@"Live"]) return NO; // 直播有自己的唯一定位所有者。
    }
    for (UIView *node = root; node; node = node.superview) {
        if ([NSStringFromClass(node.class) containsString:@"LivePreStream"]) return NO;
    }
    if (DYPlusHomeFeed(root)) return YES;
    for (UIView *node = root; node; node = node.superview) {
        if ([NSStringFromClass(node.class) isEqualToString:@"AWEStoryContainerCollectionView"]) return YES;
    }
    return NO;
}

static void DYPlusPlaceInformationMember(UIView *member, UIView *root, CGFloat delta) {
    if (!isfinite(delta) || fabs(delta) < 0.5) { DYPlusRestoreInformationMember(member); return; }
    CGAffineTransform baseline = DYPlusInformationBaseline(member);
    gInformationEverAttached = YES;
    if (DYPlusInformationHostRepositioned(member)) {
        member.center = CGPointMake(member.center.x + member.transform.tx-baseline.tx,
                                    member.center.y + member.transform.ty-baseline.ty);
    }
    CGPoint origin = [root convertPoint:CGPointZero toView:member.superview];
    CGPoint shifted = [root convertPoint:CGPointMake(0, delta) toView:member.superview];
    CGAffineTransform wanted = baseline;
    wanted.tx += shifted.x-origin.x;
    wanted.ty += shifted.y-origin.y;
    objc_setAssociatedObject(member, &kInformationOriginal, [NSValue valueWithCGAffineTransform:baseline], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(member, &kInformationApplied, [NSValue valueWithCGAffineTransform:wanted], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [UIView performWithoutAnimation:^{
        if (!CGAffineTransformEqualToTransform(member.transform, wanted)) member.transform = wanted;
    }];
    objc_setAssociatedObject(member, &kInformationCenter, [NSValue valueWithCGPoint:member.center], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    CGRect native = CGRectOffset(member.frame,baseline.tx-wanted.tx,baseline.ty-wanted.ty);
    objc_setAssociatedObject(member,&kInformationNativeFrame,[NSValue valueWithCGRect:native],OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static void DYPlusRememberInformationAnchor(UIView *view,UIView *root,CGRect content,CGFloat clearance,BOOL fixed) {
    if (!DYPlusInformationHasPlacement(view)) {
        gInformationEverAttached=YES;
        NSValue *transform=[NSValue valueWithCGAffineTransform:view.transform];
        objc_setAssociatedObject(view,&kInformationOriginal,transform,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(view,&kInformationApplied,transform,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(view,&kInformationCenter,[NSValue valueWithCGPoint:view.center],OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(view,&kInformationNativeFrame,[NSValue valueWithCGRect:view.frame],OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    DYPlusInformationAnchor *pin=[DYPlusInformationAnchor new];pin.root=root;pin.fixed=fixed;pin.clearance=clearance;
    CGPoint local=[root convertPoint:CGPointMake(CGRectGetMidX(content),CGRectGetMaxY(content)) toView:view];
    pin.bottomInset=CGRectGetMaxY(view.bounds)-local.y;
    objc_setAssociatedObject(view,&kInformationAnchor,pin,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static NSHashTable<UIView *> *gPendingInformationRoots;
void DYPlusScheduleInformationForView(UIView *view) {
    for (UIView *node=view;node;node=node.superview) {
        NSString *name=NSStringFromClass(node.nextResponder.class);
        if ([gInformationRoots containsObject:node] || [name containsString:@"PlayInteraction"] || [name containsString:@"PureModePageCell"]) {
            DYPlusScheduleFullscreenInformation(node);return;
        }
    }
}
static BOOL gInformationFlushPending;
static NSUInteger gInformationRequests,gInformationPasses;
void DYPlusScheduleFullscreenInformation(UIView *root) {
    if (!NSThread.isMainThread || !root || gUpdatingInformation || gInformationExternalWrites) return;
    if (!gPendingInformationRoots) gPendingInformationRoots=[NSHashTable weakObjectsHashTable];
    [gPendingInformationRoots addObject:root];gInformationRequests++;
    if (gInformationFlushPending) return;
    gInformationFlushPending=YES;
    // 不在 UIKit/CA 的布局栈内改写几何。下一次主队列批处理，同根只执行一次。
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC/60),dispatch_get_main_queue(),^{
        NSArray *roots=[gPendingInformationRoots.allObjects sortedArrayUsingComparator:^NSComparisonResult(UIView *a,UIView *b) {
            NSUInteger da=0,db=0;
            for (UIView *v=a;v;v=v.superview) da++;
            for (UIView *v=b;v;v=v.superview) db++;
            return da<db?NSOrderedAscending:(da>db?NSOrderedDescending:NSOrderedSame);
        }];
        [gPendingInformationRoots removeAllObjects];
        @try {
            for (UIView *view in roots) if (view.window) {gInformationPasses++;DYPlusRefreshFullscreenInformation(view);}
            static CFTimeInterval lastLog;CFTimeInterval now=CACurrentMediaTime();
            if (now-lastLog>3) {lastLog=now;DYPlusUILogEvent(@"feed_refresh_batch",@{@"requests":@(gInformationRequests),@"passes":@(gInformationPasses),@"roots":@(roots.count)});}
        } @finally {
            gInformationFlushPending=NO;
            UIView *next=gPendingInformationRoots.allObjects.firstObject;
            if (next) DYPlusScheduleFullscreenInformation(next);
        }
    });
}

void DYPlusRefreshFullscreenInformation(UIView *root) {
    if (!root || !NSThread.isMainThread || gUpdatingInformation) return;
    NSString *owner = NSStringFromClass(root.nextResponder.class);
    if (![gInformationRoots containsObject:root] && ![owner containsString:@"PlayInteraction"]
        && ![owner containsString:@"PureModePageCell"] && ![owner containsString:@"Story"]) return;
    if (!gInformationRoots) gInformationRoots = [NSHashTable weakObjectsHashTable];
    [gInformationRoots addObject:root];
    if (DYPlusMediaLayoutSuspended()) return;
    gUpdatingInformation = YES;
    gInformationMeasureCache=[NSMapTable strongToStrongObjectsMapTable];
    gInformationMeasureRemaining=2048;gInformationMeasureExhausted=NO;gInformationMeasureDeadline=CACurrentMediaTime()+0.008;
    NSUInteger measureActivity=DYPlusUILogBeginActivity("feed.measure_and_place");
    @try {
        NSMutableArray<UIView *> *members = [DYPlusInformationMembers(root) mutableCopy];
        NSMutableArray<UIView *> *progress=[NSMutableArray array];NSUInteger progressBudget=240;
        DYPlusCollectInformationProgress(root,10,&progressBudget,progress);
        for (UIView *line in progress) if (![members containsObject:line]) [members addObject:line];
        NSHashTable *previous = objc_getAssociatedObject(root, &kInformationMembers);
        for (UIView *member in previous.allObjects) {
            if (![members containsObject:member]) DYPlusRestoreInformationMember(member);
        }
        NSHashTable *current = [NSHashTable weakObjectsHashTable];
        for (UIView *member in members) [current addObject:member];
        objc_setAssociatedObject(root, &kInformationMembers, current, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (DYPlusMediaLayoutSuspended()) return; // 评论过渡期间不临时撤销已有的位置。
        CGFloat boundary = DYPlusInformationBoundary(root);
        BOOL enabled = DYPlusCachedBool(@"DYYYisEnableFullScreen") || DYPlusCachedBool(@"DYYYGlassTabBar");
        if (!enabled || !isfinite(boundary) || !DYPlusInformationContextAllowed(root)) {
            for (UIView *member in members) DYPlusRestoreInformationMember(member);
            DYPlusRefreshFullscreenBackground(root);
            return;
        }
        for (UIView *node = root; node && ![node isKindOfClass:UIScrollView.class]; node = node.superview) {
            if (!CGAffineTransformIsIdentity(node.transform)) {
                return; // 保留稳定的页内位置，宿主仅负责整页的缩放/转场。
            }
        }
        if (!isfinite(boundary) || boundary <= root.bounds.size.height*0.4) return;
        NSMutableArray<UIView *> *flow = [NSMutableArray array];
        NSMutableArray<UIView *> *rightMembers = [NSMutableArray array];
        CGFloat progressHeight=0;
        for (UIView *line in progress) {
            CGRect r=DYPlusInformationContentRect(line,root);
            if (!CGRectIsNull(r) && r.size.height<=50) progressHeight=MAX(progressHeight,r.size.height);
        }
        UIView *namedRight = DYPlusNamedSubview(root.nextResponder, @"rightContainerView", root);
        for (UIView *member in members) {
            if ([progress containsObject:member]) continue;
            CGRect rect = DYPlusInformationContentRect(member, root);
            if (CGRectIsNull(rect) || CGRectIsEmpty(rect)) {
                // 宿主先把 alpha/hidden 的模型值改掉再做淡出；此时撤销位移会在可见的动画里闪到底部。
                if (!DYPlusInformationHasPlacement(member)) DYPlusRestoreInformationMember(member);
                continue;
            }
            // 顶部计数、顶栏和其他悬浮控件不搬到底部。
            if (CGRectGetMaxY(rect) < root.bounds.size.height*0.45) { DYPlusRestoreInformationMember(member); continue; }
            BOOL right = member == namedRight || [member.accessibilityLabel isEqualToString:@"right"]
                || [@[@"AWEFeedSameStyleShootView",@"AFDCancelMuteAwemeView"] containsObject:NSStringFromClass(member.class)]
                || (rect.size.width < root.bounds.size.width*0.3 && rect.origin.x > root.bounds.size.width*0.6);
            if (right) [rightMembers addObject:member];
            else [flow addObject:member];
        }
        if (gInformationMeasureExhausted) return; // 不用不完整的测量结果移动信息。
        // 左侧文字和底部附加栏保留原生相对位置，只在确实遮挡时一起上移。
        CGFloat nativeBottom=-CGFLOAT_MAX;
        for (UIView *member in flow) nativeBottom=MAX(nativeBottom,CGRectGetMaxY(DYPlusInformationContentRect(member,root)));
        CGFloat lift=nativeBottom>-CGFLOAT_MAX ? MIN(0.0,boundary-DYPlusBottomInformationTopInset-(progressHeight>0?progressHeight+4:0)-nativeBottom) : 0;
        for (UIView *member in flow) {
            CGRect content=DYPlusInformationContentRect(member,root);
            DYPlusPlaceInformationMember(member,root,lift);
            DYPlusRememberInformationAnchor(member,root,CGRectOffset(content,0,lift),DYPlusBottomInformationTopInset+(progressHeight>0?progressHeight+4:0),NO);
        }
        for (UIView *line in progress) {
            [gInformationMeasureCache removeObjectForKey:line];
            CGRect r=DYPlusInformationContentRect(line,root);
            if (!CGRectIsNull(r) && r.size.height<=50) {
                CGFloat delta=boundary-DYPlusBottomInformationTopInset-CGRectGetMaxY(r);
                DYPlusPlaceInformationMember(line,root,delta);
                DYPlusRememberInformationAnchor(line,root,CGRectOffset(r,0,delta),DYPlusBottomInformationTopInset,YES);
            }
        }
        // 推荐栏先完成落位，右侧操作再按最终的槽位避让，不能各自贴底造成覆盖。
        NSMutableArray<UIView *> *obstacles = [NSMutableArray array];
        NSUInteger budget = 300;
        DYPlusCollectSearchObstacles(root, root, 10, &budget, obstacles);
        for (UIView *member in rightMembers) {
            CGRect rect=DYPlusInformationContentRect(member,root);
            CGFloat delta=MIN(0.0,boundary-DYPlusRightInteractionTopInset-CGRectGetMaxY(rect));
            NSMutableArray *occupied=[obstacles mutableCopy];
            for (UIView *footer in flow) {
                CGRect area=DYPlusInformationContentRect(footer,root);
                if (area.size.width>=root.bounds.size.width*0.7 && CGRectGetMaxY(area)>=boundary-root.bounds.size.height*0.2) [occupied addObject:footer];
            }
            for (UIView *obstacleView in occupied) {
                if ([obstacleView isDescendantOfView:member]) continue;
                CGRect obstacle=[obstacleView convertRect:obstacleView.bounds toView:root];
                if (![obstacles containsObject:obstacleView]) {
                    CGRect content=DYPlusInformationContentRect(obstacleView,root);
                    CGAffineTransform baseline=DYPlusInformationBaseline(obstacleView);
                    obstacle=CGRectOffset(content,0,obstacleView.transform.ty-baseline.ty);
                }
                CGRect target=CGRectOffset(rect,0,delta);
                if (!CGRectIsEmpty(CGRectIntersection(target,obstacle))) delta=MIN(delta,CGRectGetMinY(obstacle)-DYPlusRightInteractionTopInset-CGRectGetMaxY(rect));
            }
            DYPlusPlaceInformationMember(member,root,delta);
        }
        DYPlusRefreshFullscreenBackground(root);
    } @finally {
        if (gInformationMeasureExhausted) {
            static CFTimeInterval lastLog;CFTimeInterval now=CACurrentMediaTime();
            if (now-lastLog>2) {lastLog=now;DYPlusUILogEvent(@"feed_measure_limited",@{@"remaining":@(gInformationMeasureRemaining)});}
        }
        gInformationMeasureCache=nil;gInformationMeasureExhausted=NO;
        gUpdatingInformation = NO;DYPlusUILogEndActivity(measureActivity);
    }
}

static BOOL DYPlusInformationRootOnscreen(UIView *root) {
    return root.window && DYPlusInformationVisible(root)
        && !CGRectIsEmpty(CGRectIntersection([root convertRect:root.bounds toView:root.window],root.window.bounds));
}

void DYPlusRefreshFeedInformationOverlays(void) {
    static BOOL refreshing;
    if (!NSThread.isMainThread || refreshing || DYPlusMediaLayoutSuspended()) return;
    refreshing=YES;
    NSUInteger activity=DYPlusUILogBeginActivity("feed.information");
    @try {
    // 父容器先刷新、具名子控制器最后落位。弱集合没有顺序；反过来会让父级兜底
    // 扫描覆盖子控制器刚算出的避让，搜索栏撤下时表现为位置随机跳回。
    NSArray<UIView *> *roots=[gInformationRoots.allObjects sortedArrayUsingComparator:^NSComparisonResult(UIView *a,UIView *b) {
        NSUInteger aDepth=0,bDepth=0;
        for (UIView *node=a;node;node=node.superview) aDepth++;
        for (UIView *node=b;node;node=node.superview) bDepth++;
        return aDepth<bDepth ? NSOrderedAscending : (aDepth>bDepth ? NSOrderedDescending : NSOrderedSame);
    }];
    for (UIView *root in roots) if (DYPlusInformationRootOnscreen(root)) DYPlusScheduleFullscreenInformation(root);
    for (UIView *root in gFastSpeedRoots.allObjects) if (DYPlusInformationRootOnscreen(root)) DYPlusRefreshFastSpeedLayout(root);
    for (UIView *entry in gLandscapeEntries.allObjects) if (DYPlusInformationRootOnscreen(entry)) DYPlusRefreshLandscapeEntry(entry);
    for (UIView *card in gCommerceRoots.allObjects) if (DYPlusInformationRootOnscreen(card)) DYPlusScheduleCommerceViewport(card);
    } @finally { refreshing=NO;DYPlusUILogEndActivity(activity); }
}

static UIView *DYPlusFeedCellContent(UIView *view) {
    for (UIView *node = view; node; node = node.superview) {
        if ([node isKindOfClass:UITableViewCell.class]) return ((UITableViewCell *)node).contentView;
        if ([node isKindOfClass:UICollectionViewCell.class]) return ((UICollectionViewCell *)node).contentView;
    }
    return nil;
}

void DYPlusRefreshFullscreenBackground(UIView *root) {
    UITableView *feed=DYPlusHomeFeed(root);
    if (!feed) return;
    DYPlusRefreshFullscreenFeedLayout(feed);
    UIView *cell=DYPlusFeedCellContent(root);
    if (!cell) return;
    UIView *tail=objc_getAssociatedObject(cell,&kFullscreenBackgroundTail);
    if (DYPlusFullscreenPageHeight(feed)<=0) {
        [tail removeFromSuperview];objc_setAssociatedObject(cell,&kFullscreenBackgroundTail,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);return;
    }
    if (DYPlusMediaLayoutSuspended()) return;
    // 延续原生实色背板到整屏尾部；不镜像视频，不改变宿主背板的 frame 或色值。
    NSMutableArray *pending=[NSMutableArray arrayWithArray:cell.subviews];
    UIView *source=nil;CGRect sourceRect=CGRectZero;NSUInteger budget=160;
    while (pending.count && budget--) {
        UIView *view=pending.lastObject;[pending removeLastObject];
        if (view==tail || !DYPlusInformationVisible(view)) continue;
        CGRect rect=[view convertRect:view.bounds toView:cell];
        UIColor *color=view.backgroundColor;
        if (color && CGColorGetAlpha(color.CGColor)>0.99 && view.alpha>0.99
            && rect.size.width>=cell.bounds.size.width-0.5 && rect.size.height>=cell.bounds.size.height*0.45
            && rect.origin.y<=0.5 && CGRectGetMaxY(rect)<CGRectGetMaxY(cell.bounds)-0.5
            && CGRectGetMaxY(rect)>CGRectGetMaxY(sourceRect)) {source=view;sourceRect=rect;}
        if (![view isKindOfClass:UIControl.class] && ![view isKindOfClass:UIVisualEffectView.class]) [pending addObjectsFromArray:view.subviews];
    }
    if (!source) { [tail removeFromSuperview];objc_setAssociatedObject(cell,&kFullscreenBackgroundTail,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);return; }
    if (!tail) {
        tail=[UIView new];tail.userInteractionEnabled=NO;tail.accessibilityElementsHidden=YES;
        [cell insertSubview:tail atIndex:0];
        objc_setAssociatedObject(cell,&kFullscreenBackgroundTail,tail,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (!gFullscreenBackgroundCells) gFullscreenBackgroundCells=[NSHashTable weakObjectsHashTable];
        [gFullscreenBackgroundCells addObject:cell];
    }
    CGRect frame=CGRectMake(cell.bounds.origin.x,CGRectGetMaxY(sourceRect),cell.bounds.size.width,
        CGRectGetMaxY(cell.bounds)-CGRectGetMaxY(sourceRect));
    if (!CGRectEqualToRect(tail.frame,frame)) tail.frame=frame;
    if (![tail.backgroundColor isEqual:source.backgroundColor]) tail.backgroundColor=source.backgroundColor;
}

void DYPlusRefreshLandscapeEntry(UIView *entry) {
    UIView *cell=DYPlusFeedCellContent(entry);
    if (!entry || !cell || !DYPlusCachedBool(@"DYYYisEnableFullScreen") || !DYPlusHomeFeed(entry)) {
        DYPlusRestoreInformationMember(entry);return;
    }
    if (!gLandscapeEntries) gLandscapeEntries=[NSHashTable weakObjectsHashTable];
    [gLandscapeEntries addObject:entry];
    if (DYPlusMediaLayoutSuspended() || !DYPlusInformationVisible(entry)) return;
    NSMutableArray *pending=[NSMutableArray arrayWithArray:cell.subviews];
    UIView *renderer=nil;CGFloat area=0;NSUInteger budget=180;
    while (pending.count && budget--) {
        UIView *view=pending.lastObject;[pending removeLastObject];
        if (!DYPlusInformationVisible(view)) continue;
        if ([NSStringFromClass(view.class) hasPrefix:@"TTMetalView"]) {
            CGFloat candidate=view.bounds.size.width*view.bounds.size.height;
            if (candidate>area) {area=candidate;renderer=view;}
        } else if (![view isKindOfClass:UIControl.class] && ![view isKindOfClass:UIVisualEffectView.class]) [pending addObjectsFromArray:view.subviews];
    }
    if (!renderer) return;
    CGFloat ratio=DYPlusVideoSourceRatio(renderer);
    if (ratio<=0) ratio=renderer.bounds.size.width/MAX(1,renderer.bounds.size.height);
    if (ratio<=1) {DYPlusRestoreInformationMember(entry);return;}
    // 按真实画内区域避让；TTMetalView 有时仍是带 letterbox 的整页画布。
    CGRect picture=DYPlusVideoPresentationFrame(renderer,renderer.bounds);
    CGRect media=[renderer convertRect:picture toView:cell];
    CGRect native=DYPlusInformationBaselineRect(entry,cell);
    CGFloat delta=MAX(0,CGRectGetMaxY(media)+8-CGRectGetMinY(native));
    BOOL previous=gUpdatingInformation;gUpdatingInformation=YES;
    DYPlusPlaceInformationMember(entry,cell,delta);
    gUpdatingInformation=previous;
}

void DYPlusRefreshLandscapeEntriesForView(UIView *view) {
    UIView *cell = DYPlusFeedCellContent(view);
    if (!cell) return;
    NSMutableArray<UIView *> *pending = [NSMutableArray arrayWithArray:cell.subviews];
    NSUInteger budget = 160;
    Class cls = NSClassFromString(@"AWELandscapeFeedEntryView");
    while (pending.count && budget--) {
        UIView *node = pending.lastObject; [pending removeLastObject];
        if (cls && [node isKindOfClass:cls]) DYPlusRefreshLandscapeEntry(node);
        else [pending addObjectsFromArray:node.subviews];
    }
}

@interface DYPlusCommerceViewportState : NSObject
@property(nonatomic) CGRect nativeFrame;
@property(nonatomic) CGRect appliedFrame;
@property(nonatomic) BOOL pending;
@end
@implementation DYPlusCommerceViewportState @end
static char kCommerceViewport;
static BOOL gCommerceEverAttached;
BOOL DYPlusCommerceViewportManaged(UIView *view) {
    if (!gCommerceEverAttached || !NSThread.isMainThread) return NO;
    return objc_getAssociatedObject(view,&kCommerceViewport)!=nil;
}
BOOL DYPlusCommerceViewportNeedsReflow(UIView *view) {
    for (UIView *node=view;node;node=node.superview) {
        DYPlusCommerceViewportState *state=objc_getAssociatedObject(node,&kCommerceViewport);
        if (state) return node.window && DYPlusInformationContextAllowed(node)
            && state.nativeFrame.size.height-state.appliedFrame.size.height>0.5;
    }
    return NO;
}
void DYPlusRefreshCommerceViewportForView(UIView *view) {
    for (UIView *node=view;node;node=node.superview) {
        if (DYPlusCommerceViewportManaged(node)) {DYPlusScheduleCommerceViewport(node);return;}
    }
}
CGRect DYPlusCommerceViewportFrame(UIView *view,CGRect proposed) {
    DYPlusCommerceViewportState *state=objc_getAssociatedObject(view,&kCommerceViewport);
    if (!state) return proposed;
    CGRect native=CGRectEqualToRect(proposed,state.appliedFrame)?state.nativeFrame:proposed;
    state.nativeFrame=native;
    CGFloat top=DYPlusFeedBottomAnchorY(view,YES);
    BOOL enabled=DYPlusCachedBool(@"DYYYisEnableFullScreen") || DYPlusCachedBool(@"DYYYGlassTabBar");
    CGFloat available=top-view.bounds.origin.y+view.frame.origin.y-native.origin.y-2;
    if (enabled && !DYPlusMediaLayoutSuspended() && DYPlusInformationContextAllowed(view) && isfinite(available) && available>0
        && CGAffineTransformIsIdentity(view.transform)) native.size.height=MIN(native.size.height,available);
    state.appliedFrame=native;return native;
}
void DYPlusScheduleCommerceViewport(UIView *view) {
    if (!NSThread.isMainThread || !view.window || !DYPlusInformationContextAllowed(view)
        || view.bounds.size.width<view.window.bounds.size.width*0.8) return;
    if (!gCommerceRoots) gCommerceRoots=[NSHashTable weakObjectsHashTable];
    gCommerceEverAttached=YES;
    [gCommerceRoots addObject:view];
    DYPlusCommerceViewportState *state=objc_getAssociatedObject(view,&kCommerceViewport);
    if (!state) {state=[DYPlusCommerceViewportState new];state.nativeFrame=view.frame;state.appliedFrame=view.frame;objc_setAssociatedObject(view,&kCommerceViewport,state,OBJC_ASSOCIATION_RETAIN_NONATOMIC);}
    if (state.pending) return;state.pending=YES;__weak UIView *weak=view;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC/60),dispatch_get_main_queue(),^{
        state.pending=NO;UIView *target=weak;if (!target.window) return;
        CGRect wanted=DYPlusCommerceViewportFrame(target,target.frame);
        if (!CGRectEqualToRect(wanted,target.frame)) {
            target.frame=wanted;
            DYPlusUILogEvent(@"commerce_viewport",@{@"class":NSStringFromClass(target.class),@"frame":NSStringFromCGRect(wanted)});
        }
    });
}

static NSArray<UIView *> *DYPlusFastSpeedNamedMembers(UIView *root) {
    NSMutableArray<UIView *> *members = [NSMutableArray array];
    for (NSString *name in @[@"bottomTextView", @"bottomSpeedTextView", @"drageToPureModeTextView",
                             @"bottomBackGroundView", @"bottomBlackView", @"foldableBottomTextBackgroundView",
                             @"foldableBackgroundLeftText", @"foldableBackgroundLeftLockArrow",
                             @"downLockArrowView", @"bottomArrowView"]) {
        UIView *view = DYPlusNamedSubview(root, name, root);
        // 背景字段在部分形态下是全屏遮罩，不能把视频覆盖层一并上移。
        if (!view || (![view isKindOfClass:UILabel.class] && view.bounds.size.height > root.window.bounds.size.height*0.45)) continue;
        if (![members containsObject:view]) [members addObject:view];
    }
    NSIndexSet *nested = [members indexesOfObjectsPassingTest:^BOOL(UIView *view, NSUInteger index, BOOL *stop) {
        for (UIView *other in members) if (view != other && [view isDescendantOfView:other]) return YES;
        return NO;
    }];
    [members removeObjectsAtIndexes:nested];
    return members;
}

void DYPlusPrepareFastSpeedLayout(UIView *root) {
    if (!root || !NSThread.isMainThread || gUpdatingFastSpeed) return;
    NSHashTable *previous = objc_getAssociatedObject(root, &kFastSpeedMembers);
    for (UIView *view in previous.allObjects) if (!DYPlusInformationGeometryManaged(view)) DYPlusRestoreInformationMember(view);
}

static BOOL DYPlusFastSpeedContextAllowed(UIView *root) {
    if (DYPlusInformationContextAllowed(root)) return YES;
    if (!root.window || DYPlusUsesNativeVideoDetailLayout(root)
        || DYPlusViewControllerChainLooksLikeChat([DYPlusUtils findViewControllerFromView:root])) return NO;
    UIViewController *visible = DYPlusVisibleViewController(root.window.rootViewController);
    if (DYPlusUsesNativeVideoDetailLayout(visible.viewIfLoaded) || DYPlusViewControllerChainLooksLikeChat(visible)) return NO;
    // 部分快进覆盖层挂在 window/分页外层，不能要求它本身一定是 Feed 的子视图。
    for (UIView *information in gInformationRoots.allObjects) {
        if (information.window != root.window || !DYPlusInformationVisible(information) || !DYPlusInformationContextAllowed(information)) continue;
        CGRect rect = [information convertRect:information.bounds toView:root.window];
        CGRect visibleRect = CGRectIntersection(rect, root.window.bounds);
        if (!CGRectIsNull(visibleRect) && visibleRect.size.height >= root.window.bounds.size.height*0.5) return YES;
    }
    return NO;
}

void DYPlusRefreshFastSpeedLayout(UIView *root) {
    if (!root || !NSThread.isMainThread || gUpdatingFastSpeed || !DYPlusInformationFastSpeedView(root)) return;
    if (!gFastSpeedRoots) gFastSpeedRoots = [NSHashTable weakObjectsHashTable];
    [gFastSpeedRoots addObject:root];
    gUpdatingFastSpeed = YES;
    @try {
        NSArray<UIView *> *members = DYPlusFastSpeedNamedMembers(root);
        NSHashTable *previous = objc_getAssociatedObject(root, &kFastSpeedMembers);
        for (UIView *view in previous.allObjects) if (![members containsObject:view]) DYPlusRestoreInformationMember(view);
        NSHashTable *current = [NSHashTable weakObjectsHashTable];
        for (UIView *view in members) [current addObject:view];
        objc_setAssociatedObject(root, &kFastSpeedMembers, current, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        CGFloat boundary = DYPlusFeedBottomCenterY(root,DYPlusPlaybackOverlayUsesSavedBoundary());
        BOOL enabled = DYPlusCachedBool(@"DYYYisEnableFullScreen") || DYPlusCachedBool(@"DYYYGlassTabBar");
        if (enabled && isfinite(boundary) && DYPlusPlaybackOverlayUsesSavedBoundary()
            && previous.count && !DYPlusFastSpeedContextAllowed(root)) return;
        if (!enabled || !isfinite(boundary) || !DYPlusFastSpeedContextAllowed(root)) {
            for (UIView *view in members) DYPlusRestoreInformationMember(view);
            return;
        }
        if (!DYPlusInformationVisible(root)) return;
        if (DYPlusMediaLayoutSuspended()) return;
        CGFloat bottom = -CGFLOAT_MAX, top=CGFLOAT_MAX;
        for (NSString *name in @[@"bottomTextView", @"bottomSpeedTextView", @"drageToPureModeTextView"]) {
            UIView *text = DYPlusNamedSubview(root, name, root);
            if (!text || !DYPlusInformationVisible(text)) continue;
            CGRect rect = [text convertRect:text.bounds toView:root];
            for (UIView *owner in members) {
                if (![text isDescendantOfView:owner]) continue;
                CGRect currentRect = [owner convertRect:owner.bounds toView:root];
                CGRect baseline = DYPlusInformationBaselineRect(owner, root);
                rect = CGRectOffset(rect, baseline.origin.x-currentRect.origin.x, baseline.origin.y-currentRect.origin.y);
                break;
            }
            bottom = MAX(bottom, CGRectGetMaxY(rect));top=MIN(top,CGRectGetMinY(rect));
        }
        if (bottom == -CGFLOAT_MAX) return; // 文案切换的空档保留小背景的位置。
        CGFloat delta = boundary-(top+bottom)*0.5;
        for (UIView *view in members) {
            if (DYPlusInformationVisible(view)) DYPlusPlaceInformationMember(view, root, delta);
            // hidden/alpha 的模型值先于淡出动画改变；卸下位移会让仍可见的提示跳回原位。
            else if (!DYPlusInformationHasPlacement(view)) DYPlusRestoreInformationMember(view);
        }
    } @finally { gUpdatingFastSpeed = NO; }
}

static void DYPlusInformationTreeWalk(UIView *root, NSUInteger depth, NSUInteger *budget) {
    if (!root || !depth || !*budget) return;
    --*budget;
    NSString *owner = NSStringFromClass(root.nextResponder.class);
    if ([owner containsString:@"PlayInteraction"] || [owner containsString:@"PureModePageCell"]
        || ([owner containsString:@"Story"] && [root.nextResponder isKindOfClass:UIViewController.class])) {
        DYPlusScheduleFullscreenInformation(root);
        return;
    }
    for (UIView *child in root.subviews) DYPlusInformationTreeWalk(child, depth-1, budget);
}
void DYPlusRefreshFeedInformationTree(UIView *root) {
    NSUInteger budget = 300;
    DYPlusInformationTreeWalk(root, 10, &budget);
}
static CGFloat DYPlusVideoSourceRatio(UIView *view) {
    UIViewController *controller = [DYPlusUtils findViewControllerFromView:view];
    for (NSUInteger depth=0; controller && depth<10; depth++, controller=controller.parentViewController) {
        if (![controller respondsToSelector:NSSelectorFromString(@"model")]) continue;
        @try {
            id video = [[controller valueForKey:@"model"] valueForKey:@"video"];
            id w = [video valueForKey:@"width"], h = [video valueForKey:@"height"];
            if ([w isKindOfClass:NSNumber.class] && [h isKindOfClass:NSNumber.class]
                && [w doubleValue] > 0 && [h doubleValue] > 0) {
                CGFloat ratio = [w doubleValue]/[h doubleValue];
                if (isfinite(ratio) && ratio > 0.02 && ratio < 50) return ratio;
            }
        } @catch (__unused NSException *exception) {}
    }
    return 0;
}

// 宿主根据完整分页高度计算播放器、裁剪和渲染矩阵。几何写入保持同一所有者。
CGRect DYPlusFullscreenPlayerFrame(__unused UIView *player, CGRect proposed) { return proposed; }
CGRect DYPlusAspectFitVideoFrame(__unused UIView *renderer, CGRect proposed) { return proposed; }
CGPoint DYPlusAspectFitVideoCenter(__unused UIView *renderer, CGPoint proposed) { return proposed; }

CGRect DYPlusVideoPresentationFrame(UIView *renderer, CGRect canvas) {
    CGFloat ratio=DYPlusVideoSourceRatio(renderer);
    if (ratio<=0) ratio=renderer.bounds.size.width/MAX(1,renderer.bounds.size.height);
    if (!isfinite(ratio) || ratio<=0) return canvas;
    BOOL fill=ratio>0 && ratio<1 && canvas.size.height>0 && ratio>=canvas.size.width/canvas.size.height;
    CGFloat width=fill ? MAX(canvas.size.width,canvas.size.height*ratio) : MIN(canvas.size.width,canvas.size.height*ratio);
    return CGRectMake(CGRectGetMidX(canvas)-width/2,CGRectGetMidY(canvas)-width/ratio/2,width,width/ratio);
}
void DYPlusRefreshVideoPresentationForRenderer(UIView *renderer) {
    DYPlusRefreshLandscapeEntriesForView(renderer);
}
CGRect DYPlusVideoFrameForNativeWrite(UIView *renderer, CGRect proposed) {
    return DYPlusAspectFitVideoFrame(renderer,proposed);
}
void DYPlusVideoContainerTransformChanged(__unused UIView *view) {}

@interface UIView (DYPlusGlassFlexPrivate)
- (UIView *)_flexInteractionGestureView;
@end

@implementation DYPlusGlassFlexView

- (UIView *)_flexInteractionGestureView {
    UIView *source = self.flexSourceView;
    if (source && source.window) return source;
    return [super _flexInteractionGestureView];
}

@end

UIView *DYPlusGlassFlexResolvedSource(UIView *glass) {
    if (![glass respondsToSelector:@selector(_flexInteractionGestureView)]) return nil;
    return [glass _flexInteractionGestureView];
}

BOOL DYPlusGlassFlexInstalled(UIView *glass) {
    static NSMapTable *cache = nil;
    static dispatch_once_t onceToken;
    static NSString *const suffix = @"FlexInteraction";
    dispatch_once(&onceToken, ^{
        cache = [[NSMapTable alloc] initWithKeyOptions:NSPointerFunctionsOpaquePersonality
                                         valueOptions:NSPointerFunctionsStrongMemory
                                             capacity:16];
    });

    for (id<UIInteraction> interaction in glass.interactions) {
        Class interactionClass = [interaction class];
        NSNumber *cached = [cache objectForKey:(__bridge id)(__bridge void *)interactionClass];
        if (!cached) {
            BOOL matches = [NSStringFromClass(interactionClass) containsString:suffix];
            cached = @(matches);
            [cache setObject:cached forKey:(__bridge id)(__bridge void *)interactionClass];
        }
        if (cached.boolValue) return YES;
    }
    return NO;
}

@interface DYPlusUtils (Traversal)
+ (void)findSubviewsOfClass:(Class)targetClass inView:(UIView *)view result:(NSMutableArray<UIView *> *)result;
@end

@implementation DYPlusUtils (Traversal)

+ (UIViewController *)findViewControllerFromView:(UIView *)view {
    if (!view) return nil;
    UIResponder *responder = view;
    while (responder) {
        if ([responder isKindOfClass:[UIViewController class]]) {
            return (UIViewController *)responder;
        }
        responder = responder.nextResponder;
    }
    return nil;
}

+ (UIViewController *)findViewControllerOfClass:(Class)targetClass inViewController:(UIViewController *)vc {
    if (!targetClass || !vc) {
        return nil;
    }
    for (UIViewController *candidate in DYPlusAllViewControllersInHierarchy(vc)) {
        if ([candidate isKindOfClass:targetClass]) return candidate;
    }
    return nil;
}

+ (NSArray<UIView *> *)findAllSubviewsOfClass:(Class)targetClass inContainer:(UIView *)container {
    NSMutableArray<UIView *> *foundViews = [NSMutableArray array];
    [self findSubviewsOfClass:targetClass inView:container result:foundViews];
    return [foundViews copy];
}

+ (void)findSubviewsOfClass:(Class)targetClass inView:(UIView *)view result:(NSMutableArray<UIView *> *)result {
    if ([view isKindOfClass:targetClass]) {
        [result addObject:view];
    }

    for (UIView *subview in view.subviews) {
        [self findSubviewsOfClass:targetClass inView:subview result:result];
    }
}

@end
