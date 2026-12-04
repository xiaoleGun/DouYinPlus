#import "Integration/Common/DYPlusHookShared.h"
#import <objc/runtime.h>

static void DYPlusHideLiveView(UIView *view) {
	if (!view) {
		return;
	}
	view.hidden = YES;
	view.alpha = 0.0;
	view.userInteractionEnabled = NO;
}

%hook AWEFeedLiveMarkView
- (void)setHidden:(BOOL)hidden {
    if (DYPlusCachedBool(@"DYYYHideAvatarButton")) {
        hidden = YES;
    }

    %orig(hidden);
}
%end

%hook IESLiveActivityBannnerView
- (void)layoutSubviews {
	%orig;
	if (DYPlusCachedBool(@"DYYYHideGiftPavilion")) {
		self.hidden = YES;
	}
}

%end

%hook IESLiveFeedDrawerEntranceView
- (void)layoutSubviews {
	%orig;

	if (DYPlusCachedBool(@"DYYYHideLivePlayground")) {
		self.hidden = YES;
	}
}

%end

%hook IESLiveAudienceViewController
- (BOOL)prefersStatusBarHidden {
	if (DYPlusCachedBool(@"DYYYisHideStatusbar")) {
		return YES;
	} else {
		if (class_getInstanceMethod([self class], @selector(prefersStatusBarHidden)) !=
		    class_getInstanceMethod([%c(IESLiveAudienceViewController) class], @selector(prefersStatusBarHidden))) {
			return %orig;
		}
		return NO;
	}
}
%end

%hook AWELiveFeedStatusLabel
- (void)layoutSubviews {
	%orig;
	if (DYPlusCachedBool(@"DYYYHideEnterLive")) {
		UIView *parentView = self.superview;
		UIView *grandparentView = parentView.superview;

		if (grandparentView) {
			grandparentView.hidden = YES;
		} else if (parentView) {
			parentView.hidden = YES;
		} else {
			self.hidden = YES;
		}
	}
}
%end

%hook AWEIMCellLiveStatusContainerView

- (void)p_initUI {
	if (!DYPlusCachedBool(@"DYYYGroupLiving"))
		%orig;
}
%end

%hook AWELiveStatusIndicatorView

- (void)layoutSubviews {
	if (DYPlusCachedBool(@"DYYYGroupLiving")) {
		DYPlusHideLiveView(self);
		return;
	}
	%orig;
}
%end

%hook AWELiveSkylightCatchView
- (void)layoutSubviews {

	if (DYPlusCachedBool(@"DYYYHideLiveCapsuleView") || DYPlusCachedBool(@"DYYYHidenLiveCapsuleView")) {
		DYPlusHideLiveView(self);
		return;
	}
	%orig;
}

%end

%hook IESLiveButton

- (void)layoutSubviews {
	%orig;

	// 处理清屏按钮
	if (DYPlusCachedBool(@"DYYYHideLiveRoomClear")) {
		if ([self.accessibilityLabel isEqualToString:@"退出清屏"]) {
			DYPlusHideLiveView(self.superview);
			DYPlusHideLiveView(self);
		}
	}

	// 投屏按钮
	if (DYPlusCachedBool(@"DYYYHideLiveRoomMirroring")) {
		if ([self.accessibilityLabel isEqualToString:@"投屏"]) {
			DYPlusHideLiveView(self.superview);
			DYPlusHideLiveView(self);
		}
	}

	// 横屏按钮,可点击
	if (DYPlusCachedBool(@"DYYYHideLiveRoomFullscreen")) {
		if ([self.accessibilityLabel isEqualToString:@"横屏"] && self.superview) {
			for (UIView *subview in self.subviews) {
			subview.hidden = YES;
			}
		}
	}
}

%end

%hook IESLiveLayoutPlaceholderView
- (void)layoutSubviews {
	%orig;
	if (DYPlusCachedBool(@"DYYYHideLiveRoomClose")) {
		self.hidden = YES;
	}
}
%end

%hook AWELiveFlowAlertView
- (void)layoutSubviews {
	%orig;
	if (DYPlusCachedBool(@"DYYYHideCellularAlert")) {
		self.hidden = YES;
	}
}
%end

%hook IESECLivePluginLayoutView
- (void)layoutSubviews {
	%orig;
	if (DYPlusCachedBool(@"DYYYHideLiveGoodsMsg")) {
		DYPlusHideLiveView(self);
	}
}
%end

%hook HTSLiveDiggView
- (void)setIconImageView:(UIImageView *)arg1 {
	if (DYPlusCachedBool(@"DYYYHideLiveLikeAnimation")) {
		%orig(nil);
	} else {
		%orig(arg1);
	}
}
%end

%hook AWEFeedLiveTabRevisitControlView

- (void)layoutSubviews {
	%orig;

	if (DYPlusCachedBool(@"DYYYHideLiveDiscovery")) {
		DYPlusHideLiveView(self);
		return;
	}
}
%end

%hook IESLiveKTVSongIndicatorView
- (void)layoutSubviews {
	%orig;
	if (DYPlusCachedBool(@"DYYYHideKTVSongIndicator")) {
		DYPlusHideLiveView(self);
	}
}
%end

%hook AWELiveGuideElement

- (BOOL)enableAutoEnterRoom {
	if (DYPlusCachedBool(@"DYYYDisableAutoEnterLive")) {
		return NO;
	}
	return %orig;
}

- (BOOL)enableNewAutoEnter {
	if (DYPlusCachedBool(@"DYYYDisableAutoEnterLive")) {
		return NO;
	}
	return %orig;
}

%end

%hook AWENewLiveSkylightViewController
// 隐藏顶部直播视图 - 添加条件判断
- (void)showSkylight:(BOOL)arg0 animated:(BOOL)arg1 actionMethod:(unsigned long long)arg2 {
	if (DYPlusCachedBool(@"DYYYHidenLiveView")) {
		return;
	}
	%orig(arg0, arg1, arg2);
}

- (void)updateIsSkylightShowing:(BOOL)arg0 {
	if (DYPlusCachedBool(@"DYYYHidenLiveView")) {
		%orig(NO);
	} else {
		%orig(arg0);
	}
}

%end

%hook AWELiveAutoEnterStyleAView

- (void)layoutSubviews {
	%orig;  // 调用原始方法

	// 检查是否启用隐藏直播视图功能
	if (DYPlusCachedBool(@"DYYYHidenLiveView")) {
		DYPlusHideLiveView(self);
		return;
	}
}

%end

static char kDYPlusLiveQualityAppliedTokenKey;

%hook HTSLiveStreamQualityFragment

- (void)setupStreamQuality:(id)arg1 {
	%orig;

	if (!DYPlusCachedBool(@"DYYYEnableLiveHighestQuality")) {
		return;
	}
	if (![self respondsToSelector:@selector(setResolutionWithIndex:isManual:beginChange:completion:)]) {
		return;
	}

	NSArray *qualities = [self respondsToSelector:@selector(streamQualityArray)] ? self.streamQualityArray : nil;
	if ((!qualities || qualities.count == 0) && [self respondsToSelector:@selector(getQualities)]) {
		qualities = [self getQualities];
	}
	if (!qualities || qualities.count == 0) {
		return;
	}

	NSInteger targetIndex = 0;
	SEL titlesSelector = NSSelectorFromString(@"resolutionTitles");
	if ([self respondsToSelector:titlesSelector]) {
		id rawTitles = ((id (*)(id, SEL))objc_msgSend)(self, titlesSelector);
		if ([rawTitles isKindOfClass:[NSArray class]]) {
			NSArray *titles = (NSArray *)rawTitles;
			if (titles.count == qualities.count) {
				for (NSUInteger idx = 0; idx < titles.count; idx++) {
					id titleObj = titles[idx];
					if ([titleObj isKindOfClass:[NSString class]] && ![(NSString *)titleObj containsString:@"自动"]) {
						targetIndex = (NSInteger)idx;
						break;
					}
				}
			}
		}
	}

	SEL currentKeySelector = NSSelectorFromString(@"currentKey");
	SEL currentIdxSelector = NSSelectorFromString(@"getCurrentSelectedIndexWithQualities:forKey:");
	if ([self respondsToSelector:currentKeySelector] && [self respondsToSelector:currentIdxSelector]) {
		id currentKey = ((id (*)(id, SEL))objc_msgSend)(self, currentKeySelector);
		if (currentKey) {
			NSInteger currentIndex = ((NSInteger (*)(id, SEL, id, id))objc_msgSend)(self, currentIdxSelector, qualities, currentKey);
			if (currentIndex == targetIndex) {
				return;
			}
		}
	}

	NSString *token = [NSString stringWithFormat:@"%p:%lu:%ld", (__bridge void *)arg1, (unsigned long)qualities.count, (long)targetIndex];
	NSString *previousToken = objc_getAssociatedObject(self, &kDYPlusLiveQualityAppliedTokenKey);
	if ([previousToken isEqualToString:token]) {
		return;
	}
	objc_setAssociatedObject(self, &kDYPlusLiveQualityAppliedTokenKey, token, OBJC_ASSOCIATION_COPY_NONATOMIC);

	[self setResolutionWithIndex:targetIndex isManual:NO beginChange:nil completion:nil];
}

%end

%hook HTSLiveStreamPcdnManager

+ (void)start {
	BOOL disablePCDN = DYPlusCachedBool(@"DYYYDisableLivePCDN");
	if (!disablePCDN) {
		%orig;
	}
}

+ (void)configAndStartLiveIO {
	BOOL disablePCDN = DYPlusCachedBool(@"DYYYDisableLivePCDN");
	if (!disablePCDN) {
		%orig;
	}
}

%end

