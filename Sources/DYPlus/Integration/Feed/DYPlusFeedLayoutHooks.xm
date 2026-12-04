#import "Core/Runtime/DYPlusRuntime.h"
//
//  DYPlusFeedLayoutHooks.xm
//  DYYY
//
//  信息流与顶栏布局 hook（拆分自 DYYY.xm）。
//

#import "Integration/Common/DYPlusMainHooksShared.h"
#import "Core/UI/DYPlusUIContext.h"

%hook AWEFeedTableView
- (void)setFrame:(CGRect)frame {
    %orig(DYPlusFullscreenFeedFrame(self,frame));
}
- (void)layoutSubviews {
    %orig;

    DYPlusRefreshFullscreenFeedLayout(self);
    DYPlusRefreshFeedInformationTree(self);
}
- (void)didMoveToWindow {
    %orig;
    DYPlusRefreshFullscreenFeedLayout(self);
}
%end

// 40.7.0 的原生分页布局汇聚点（v16@0:8）；其他版本只在 ABI 完全一致时安装。
%group DYPlusFullscreenFeedNativeLayout
%hook AWEFeedTableViewController
- (void)applyTableViewLayoutForAllPlatform {
    %orig;
    UIView *root = self.viewIfLoaded;
    UIView *table = [root isKindOfClass:UITableView.class] ? root : DYPlusNamedSubview(self, @"tableView", root);
    DYPlusRefreshFullscreenFeedLayout(table);
    DYPlusRefreshFeedInformationTree(table);
}
%end
%end

%group DYPlusFullscreenPageHeights
%hook AWEFeedTableViewController
- (CGFloat)tableView:(UITableView *)table heightForRowAtIndexPath:(NSIndexPath *)index {
    CGFloat original=%orig;
    CGFloat height=DYPlusFullscreenPageHeight(table);
    return height>0 ? height : original;
}
%end
%end
%group DYPlusFullscreenCellHeight
%hook AWEFeedTableViewController
- (CGFloat)cellHeight {
    CGFloat original=%orig;
    UIView *root=self.viewIfLoaded;
    UIView *table=[root isKindOfClass:UITableView.class] ? root : DYPlusNamedSubview(self,@"tableView",root);
    CGFloat height=table ? DYPlusFullscreenPageHeight(table) : 0;
    return height>0 ? height : original;
}
%end
%end

static void applyTopBarTransparency(UIView *topBar) {
    if (!topBar)
        return;

    NSString *transparentValue = DYPlusPreferenceString(@"DYYYTopBarTransparent");
    if (transparentValue && transparentValue.length > 0) {
        CGFloat alphaValue = [transparentValue floatValue];
        if (alphaValue >= 0.0 && alphaValue <= 1.0) {
            CGFloat finalAlpha = (alphaValue < 0.011) ? 0.011 : alphaValue;

            UIColor *backgroundColor = topBar.backgroundColor;
            if (backgroundColor) {
                CGFloat r, g, b, a;
                if ([backgroundColor getRed:&r green:&g blue:&b alpha:&a]) {
                    topBar.backgroundColor = [UIColor colorWithRed:r green:g blue:b alpha:finalAlpha * a];
                }
            }

            topBar.alpha = finalAlpha;
            for (UIView *subview in topBar.subviews) {
                subview.alpha = 1.0;
            }
        }
    }
}

%hook AWEFeedTopBarContainer
- (void)didMoveToSuperview {
    %orig;
    applyTopBarTransparency(self);
}
- (void)setAlpha:(CGFloat)alpha {
    NSString *transparentValue = DYPlusPreferenceString(@"DYYYTopBarTransparent");
    if (transparentValue && transparentValue.length > 0) {
        CGFloat alphaValue = [transparentValue floatValue];
        if (alphaValue >= 0.0 && alphaValue <= 1.0) {
            CGFloat finalAlpha = (alphaValue < 0.011) ? 0.011 : alphaValue;
            %orig(finalAlpha);
        } else {
            %orig(alpha);
        }
    } else {
        %orig(alpha);
    }
}
%end

%group IncentivePendantGroup
%hook AWEIncentiveSwiftImplDOUYINLite_IncentivePendantContainerView
- (void)layoutSubviews {
	%orig;
	if (DYPlusCachedBool(@"DYYYHidePendantGroup")) {
		[self removeFromSuperview]; // 移除视图
	}
}
%end
%end

%ctor {
    %init;
    Class feedClass = NSClassFromString(@"AWEFeedTableViewController");
    Method nativeLayout = class_getInstanceMethod(feedClass, @selector(applyTableViewLayoutForAllPlatform));
    if (nativeLayout && strcmp(method_getTypeEncoding(nativeLayout), "v16@0:8") == 0) {
        %init(DYPlusFullscreenFeedNativeLayout);
    }
    Method row=class_getInstanceMethod(feedClass,@selector(tableView:heightForRowAtIndexPath:));
    Method height=class_getInstanceMethod(feedClass,@selector(cellHeight));
    if (row && strcmp(method_getTypeEncoding(row),"d32@0:8@16@24")==0) %init(DYPlusFullscreenPageHeights);
    if (height && strcmp(method_getTypeEncoding(height),"d16@0:8")==0) %init(DYPlusFullscreenCellHeight);
    // 初始化红包激励挂件容器视图类组
    Class incentivePendantClass = objc_getClass("AWEIncentiveSwiftImplDOUYINLite.IncentivePendantContainerView");
    if (incentivePendantClass) {
        %init(IncentivePendantGroup, AWEIncentiveSwiftImplDOUYINLite_IncentivePendantContainerView = incentivePendantClass);
    }
    [[NSNotificationCenter defaultCenter] addObserverForName:@"DYYYSettingChanged" object:nil
        queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *note) {
            // 弱注册表只刷新已确认的 Feed；离屏列表由 didMoveToWindow 补齐。
            DYPlusRefreshFullscreenFeeds();
        }];
}
