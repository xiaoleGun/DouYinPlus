//
//  DYPlusFullScreenCommentHooks.xm
//  DYYY
//
//  全屏播放与评论区布局 hook（拆分自 DYYY.xm）。
//

#import "Integration/Common/DYPlusMainHooksShared.h"
#import "Core/UI/DYPlusUIContext.h"
#import "Features/Live/DYPlusLiveBottomAvoidance.h"

%hook AWECommentContainerViewController

- (void)viewWillAppear:(BOOL)animated {
    dyplusCommentViewVisible = YES;
    DYPlusSetMediaLayoutSuspended(YES);
	%orig;
	[dyplusCurrentFullScreenInteractionVC.viewIfLoaded setNeedsLayout];
}

- (void)viewDidDisappear:(BOOL)animated {
	%orig;
	dyplusCommentViewVisible = NO;
    DYPlusSetMediaLayoutSuspended(NO);
    [UIView performWithoutAnimation:^{
        UIView *view = dyplusCurrentFullScreenInteractionVC.viewIfLoaded;
        [view setNeedsLayout];
        [view layoutIfNeeded];
        DYPlusRefreshFeedInformationOverlays();
    }];
}

- (void)viewWillDisappear:(BOOL)animated {
    %orig;
    // 在宿主写回最终播放布局前恢复接管，避免最终一帧先落到原生底部再上移。
    DYPlusSetMediaLayoutSuspended(NO);
    [dyplusCurrentFullScreenInteractionVC.viewIfLoaded setNeedsLayout];
    id<UIViewControllerTransitionCoordinator> coordinator = self.transitionCoordinator;
    [coordinator animateAlongsideTransition:nil completion:^(id<UIViewControllerTransitionCoordinatorContext> context) {
        DYPlusSetMediaLayoutSuspended(context.isCancelled);
        if (!context.isCancelled) {
            [UIView performWithoutAnimation:^{
                UIView *view = dyplusCurrentFullScreenInteractionVC.viewIfLoaded;
                [view setNeedsLayout];
                [view layoutIfNeeded];
                DYPlusRefreshFeedInformationOverlays();
            }];
        }
    }];
}

%end

// 原生播放器同时维护裁剪/顶点矩阵。只观察布局，不能另改 TTPlayer/Metal 的 frame 或 center。
@interface DYPlusFullscreenRenderer : UIView
@end
%group DYPlusFullscreenRendererHooks
%hook DYPlusFullscreenRenderer
- (void)layoutSubviews {
    %orig;
    DYPlusRefreshVideoPresentationForRenderer(self);
}
%end
%end

// 全屏模式下纯模式页进度指示器位置调整（移植自 DYYY12345/DYYY.xm:12597-12604）
%hook AWEStoryProgressContainerView
- (void)setCenter:(CGPoint)center {
    %orig(center);
}
%end

// 全屏模式下关注页末尾视图上移（移植自 DYYY12345/DYYY.xm:11125-11137）
%hook AWEConcernCellLastView
- (void)layoutSubviews {
    %orig;

    // 非视频内容保持原生布局。
}
%end

// findViewControllerFromView 直接查询：静态 weak 缓存会在对象 dealloc 时触发 objc_storeWeak 致命崩溃
static UIViewController *DYPlusFindVCWithCache(UIView *view) {
    return [DYPlusUtils findViewControllerFromView:view];
}

%hook UIView

- (void)setTransform:(CGAffineTransform)transform {
    BOOL managed=DYPlusInformationGeometryManaged(self);
    CGAffineTransform wanted=DYPlusInformationTransformForHostWrite(self,transform);
    if (managed && CGAffineTransformEqualToTransform(self.transform,wanted)) return;
    %orig(wanted);
    DYPlusInformationDidWriteGeometry(self);
    DYPlusLiveInformationDidWriteGeometry(self);
    DYPlusVideoContainerTransformChanged(self);
}
- (void)setCenter:(CGPoint)center {
    CGPoint wanted=DYPlusInformationCenterForHostWrite(self,center);
    if (DYPlusInformationGeometryManaged(self) && CGPointEqualToPoint(self.center,wanted)) return;
    %orig(wanted);
    DYPlusInformationDidWriteGeometry(self);
    DYPlusLiveInformationDidWriteGeometry(self);
}
- (void)setBounds:(CGRect)bounds {
    if (DYPlusInformationGeometryManaged(self) && CGRectEqualToRect(self.bounds,bounds)) return;
    %orig(bounds);
    DYPlusInformationDidWriteGeometry(self);
    DYPlusLiveInformationDidWriteGeometry(self);
}

- (void)setFrame:(CGRect)frame {
    if (DYPlusCommerceViewportManaged(self)) {
        CGRect wanted=DYPlusCommerceViewportFrame(self,frame);
        if (!CGRectEqualToRect(wanted,self.frame)) %orig(wanted);
        return;
    }
    if (DYPlusInformationGeometryManaged(self)) {
        CGRect wanted=DYPlusInformationFrameForHostWrite(self,frame);
        if (CGRectEqualToRect(self.frame,wanted)) return;
        %orig(wanted);
        DYPlusInformationDidWriteGeometry(self);
        DYPlusLiveInformationDidWriteGeometry(self);
        return;
    }
    if ([self isKindOfClass:%c(AWEIMSkylightListView)] && DYPlusCachedBool(@"DYYYisHiddenAvatarList")) {
        frame = CGRectZero;
    }

    if (!DYPlusLegacyCommentBlurActive()) {
        %orig;
        return;
    }

    UIViewController *vc = DYPlusFindVCWithCache(self);
    if (DYPlusUsesNativeVideoDetailLayout(self)) {
        %orig(frame);
        return;
    }
    if (DYPlusViewControllerChainLooksLikeChat(vc)) {
        %orig(frame);
        return;
    }
    Class PlayVCClass1 = %c(AWEAwemePlayVideoViewController);
    Class PlayVCClass2 = NSClassFromString(@"AWEDPlayerFeedPlayerViewController");
    Class PlayVCClass3 = NSClassFromString(@"AWEDPlayerViewController_Merge");
    
    BOOL isPlayVC = ((PlayVCClass1 && [vc isKindOfClass:PlayVCClass1]) ||
                     (PlayVCClass2 && [vc isKindOfClass:PlayVCClass2]) ||
                     (PlayVCClass3 && [vc isKindOfClass:PlayVCClass3]));

    if (isPlayVC && DYPlusFullScreenCommentOriginalLayoutActive()) {
        %orig(frame);
        return;
    }
    
    if (isPlayVC) {
        if (DYPlusLegacyCommentBlurActive() && frame.origin.x != 0) return;
        // 首页全屏通过独立系统背景延伸实现，不改视频或文字的原始尺寸。
    }
    %orig;
}

- (void)setAlpha:(CGFloat)alpha {
    if (DYPlusUsesNativeVideoDetailLayout(self)) {
        %orig(alpha);
        return;
    }
    if (alpha > 0) {
        NSString *transparentValue = DYPlusCachedString(@"DYYYGlobalTransparency");
        if (transparentValue.length > 0) {
            CGFloat alphaValue = transparentValue.floatValue;
            if (alphaValue >= 0.0 && alphaValue <= 1.0) {
                UIViewController *vc = DYPlusFindVCWithCache(self);
                if ([vc isKindOfClass:%c(AWEPlayInteractionViewController)]) {
                    %orig(alphaValue);
                    return;
                }
            }
        }
    }
    %orig;
}

- (void)setBackgroundColor:(UIColor *)backgroundColor {
    // 保留主线程防护：后台线程直碰 UIKit 有崩溃风险，重派发到主线程执行(重派发后主线程走 %orig，无递归)
    if (![NSThread isMainThread]) {
        __weak UIView *weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf setBackgroundColor:backgroundColor];
        });
        return;
    }

    // 详情页的分页背景、顶部遮盖和输入栏由宿主管理，不能全局清空。
    %orig(backgroundColor);
}

- (void)layoutSubviews {
    %orig;
    if (DYPlusUsesNativeVideoDetailLayout(self)) return;

    if (DYPlusLegacyCommentBlurActive()) {
        UIViewController *vc = DYPlusFindVCWithCache(self);
        if ([vc isKindOfClass:%c(AWEPlayInteractionViewController)]) {
            for (UIView *subview in self.subviews) {
                if ([subview isKindOfClass:[UIView class]] && subview.backgroundColor && CGColorEqualToColor(subview.backgroundColor.CGColor, [UIColor blackColor].CGColor)) {
                    subview.hidden = YES;
                }
            }
        }
    }
}

%end

%hook AWEBaseListViewController
- (void)viewDidLayoutSubviews {
    %orig;
    if (DYPlusLegacyCommentBlurActive() && [self isKindOfClass:NSClassFromString(@"AWECommentPanelContainerSwiftImpl.CommentContainerInnerViewController")]) {
        float userTransparency = [[[NSUserDefaults standardUserDefaults] objectForKey:@"DYYYCommentBlurTransparent"] floatValue];
        if (userTransparency <= 0 || userTransparency > 1) {
            userTransparency = 0.9;
        }
        [DYPlusUtils applyBlurEffectToView:self.view transparency:userTransparency blurViewTag:999];
    }
}
%end

%hook AWEListKitMagicCollectionView

- (void)layoutSubviews {
    %orig;

    if (!DYPlusLegacyCommentBlurActive()) {
        return;
    }

    UICollectionView *collectionView = (UICollectionView *)self;

    UIView *superview = collectionView.superview;
    CGRect targetFrame = superview.bounds;
    if (superview == nil || CGSizeEqualToSize(targetFrame.size, CGSizeZero) || CGRectEqualToRect(collectionView.frame, targetFrame)) {
        return;
    }

    collectionView.frame = targetFrame;

    CGFloat commentOffset = 166.0;

    UIEdgeInsets inset = collectionView.contentInset;
    inset.bottom = commentOffset;
    collectionView.contentInset = inset;
    collectionView.scrollIndicatorInsets = inset;
}

%end

%group BDMultiContentImageViewGroup
%hook BDMultiContentContainer_ImageContentView

- (void)setTransform:(CGAffineTransform)transform {
    if (DYPlusLegacyCommentBlurActive()) {
        return;
    }
    %orig(transform);
}

%end
%end

%hook AWEAwemeDetailTableView

- (void)setFrame:(CGRect)frame {
    // 必须与宿主 cellHeight/contentOffset/paging 步长一致，不能单独改 table 的高度。
    %orig(frame);
}

%end

%hook AWEMixVideoPanelMoreView

// 调整视频面板的框架位置，实现全屏显示效果
- (void)setFrame:(CGRect)frame {
	%orig(frame);
}

// 使视频面板背景透明，增强全屏体验
- (void)layoutSubviews {
	%orig;

}

%end

%hook CommentInputContainerView

// 根据全屏设置调整评论输入框的显示
- (void)layoutSubviews {
	%orig;
	// 获取父视图控制器
	UIViewController *parentVC = nil;
	if ([self respondsToSelector:@selector(viewController)]) {
		id viewController = [self performSelector:@selector(viewController)];
		if ([viewController respondsToSelector:@selector(parentViewController)]) {
			parentVC = [viewController parentViewController];
		}
	}

	// 仅处理特定类型的视图控制器（聊天/私信上下文除外，避免底部空白条）
	if (parentVC && ([parentVC isKindOfClass:%c(AWEAwemeDetailTableViewController)] || [parentVC isKindOfClass:%c(AWEAwemeDetailCellViewController)])
	    && !DYPlusViewControllerChainLooksLikeChat(parentVC)) {
		for (UIView *subview in [self subviews]) {
			if ([subview class] == [UIView class]) {
				// 根据高度判断是否隐藏子视图
				if ([(UIView *)self frame].size.height == tabHeight) {
					subview.hidden = YES;
				} else {
					subview.hidden = NO;
				}
				break;
			}
		}
	}
}

%end

%ctor {
    %init;
    Class renderer = NSClassFromString(@"TTMetalViewVP") ?: NSClassFromString(@"TTMetalViewNew") ?: NSClassFromString(@"TTMetalView");
    if (renderer) %init(DYPlusFullscreenRendererHooks, DYPlusFullscreenRenderer = renderer);

    // 初始化评论区毛玻璃视图缩放修复类组
    Class imageContentClass = objc_getClass("BDMultiContentContainer.ImageContentView");
    if (imageContentClass) {
        %init(BDMultiContentImageViewGroup, BDMultiContentContainer_ImageContentView = imageContentClass);
    }
}
