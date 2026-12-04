#import "Core/Runtime/DYPlusRuntime.h"
#import "Integration/Common/DYPlusMainHooksShared.h"
#import "Core/UI/DYPlusUIContext.h"
#import <objc/runtime.h>

%hook AWELongVideoControlModel
- (bool)allowDownload {
	return YES;
}
%end

%hook AWELongVideoControlModel
- (long long)preventDownloadType {
	return 0;
}
%end

%hook AWEPlayInteractionProgressContainerView
- (void)layoutSubviews {
	%orig;
    DYPlusScheduleInformationForView(self);
	if (DYPlusCachedBool(@"DYYYisEnableFullScreen")) {
		for (UIView *subview in self.subviews) {
			if ([subview class] == [UIView class]) {
				[subview setBackgroundColor:[UIColor clearColor]];
			}
		}
	}
}
%end

%hook AWEDPlayerProgressContainerView
- (void)layoutSubviews {
    %orig;
    DYPlusScheduleInformationForView(self);
    if (DYPlusCachedBool(@"DYYYisEnableFullScreen")) {
        for (UIView *subview in self.subviews) {
            if ([subview isMemberOfClass:[UIView class]]) {
                UIColor *bgColor = subview.backgroundColor;
                if (bgColor) {
                    CGFloat h, s, v, a;
                    if ([bgColor getHue:&h saturation:&s brightness:&v alpha:&a]) {
                        if (v < 0.2) {
                            subview.backgroundColor = [UIColor clearColor];
                        }
                    }
                }
            }
        }
    }
}
%end

%hook AFDFastSpeedView
- (void)layoutSubviews {
    DYPlusPrepareFastSpeedLayout(self);
    %orig;
    if (DYPlusCachedBool(@"DYYYisEnableFullScreen")) {
        for (UIView *subview in self.subviews) {
            if ([subview class] == [UIView class]) {
                [subview setBackgroundColor:[UIColor clearColor]];
            }
        }
    }
    DYPlusRefreshFastSpeedLayout(self);
}
- (void)didMoveToWindow {
    %orig;
    DYPlusRefreshFastSpeedLayout(self);
}
- (void)setFrame:(CGRect)frame {
    DYPlusPrepareFastSpeedLayout(self);
    %orig(frame);
    DYPlusRefreshFastSpeedLayout(self);
}
- (void)setCenter:(CGPoint)center {
    DYPlusPrepareFastSpeedLayout(self);
    %orig(center);
    DYPlusRefreshFastSpeedLayout(self);
}
- (void)setHidden:(BOOL)hidden {
    %orig(hidden);
    DYPlusRefreshFastSpeedLayout(self);
}
%end

@interface DYPlusAlbumProgressLayout : UIView @end
%group DYPlusAlbumProgressUpdates
%hook DYPlusAlbumProgressLayout
- (void)layoutSubviews {
    %orig;
    DYPlusScheduleInformationForView(self);
}
- (void)didMoveToWindow {
    %orig;
    DYPlusScheduleInformationForView(self);
}
%end
%end

%group DYPlusFastSpeedNativeUpdates
%hook AFDFastSpeedView
- (void)updateUIIfFastSpeed:(BOOL)fast shouldDragEnterPureMode:(BOOL)drag text:(id)text {
    DYPlusSetPlaybackOverlayActive(fast || dyplusLongPressLockedSpeedActive);
    DYPlusPrepareFastSpeedLayout(self);
    %orig(fast, drag, text);
    [self layoutIfNeeded];
    DYPlusRefreshFastSpeedLayout(self);
}
- (void)updateSpeedLockBottomWithText:(id)text Type:(NSInteger)type {
    DYPlusPrepareFastSpeedLayout(self);
    %orig(text, type);
    [self layoutIfNeeded];
    DYPlusRefreshFastSpeedLayout(self);
}
%end
%end

%hook AWEPlayInteractionCoCreatorNewInfoView
- (void)layoutSubviews {
	if (DYPlusCachedBool(@"DYYYHideGongChuang")) {
		if ([self respondsToSelector:@selector(removeFromSuperview)]) {
			[self removeFromSuperview];
		}
		self.hidden = YES;
		return;
	}
	%orig;
}
%end

%hook AWEPlayInteractionStrongifyShareContentView

- (void)layoutSubviews {
	%orig;

	if (DYPlusCachedBool(@"DYYYHideShareContentView")) {
		UIView *parentView = self.superview;
		if (parentView) {
			parentView.hidden = YES;
		} else {
			self.hidden = YES;
		}
	}
}

%end

%hook AWEPlayInteractionRelatedVideoView
- (void)layoutSubviews {
	if (DYPlusCachedBool(@"DYYYHideBottomRelated")) {
		if ([self respondsToSelector:@selector(removeFromSuperview)]) {
			[self removeFromSuperview];
		}
		self.hidden = YES;
		return;
	}
	%orig;
}
%end

%hook AWEPlayInteractionListenFeedView
- (void)layoutSubviews {
    %orig;

    if (DYPlusCachedBool(@"DYYYHideMusicButton")) {
        [self removeFromSuperview];
        return;
    }
}
%end

%hook AWEPlayInteractionFollowPromptView

- (void)layoutSubviews {
    %orig;

    NSString *accessibilityLabel = self.accessibilityLabel;

    if ([accessibilityLabel isEqualToString:@"关注"]) {
        if (DYPlusCachedBool(@"DYYYHideAvatarButton")) {
            [self removeFromSuperview];
            return;
        }
    }
}

%end

%hook AWEPlayInteractionElementMaskView
- (void)layoutSubviews {
	%orig;

	if (DYPlusCachedBool(@"DYYYHideGradient")) {
		[self removeFromSuperview];
		return;
	}
}
%end

%hook AWEPlayInteractionUserAvatarElement

- (void)onFollowViewClicked:(UITapGestureRecognizer *)gesture {
    if (DYPlusCachedBool(@"DYYYfollowTips")) {
        dispatch_async(dispatch_get_main_queue(), ^{
            UIAlertController *alertController = [UIAlertController
                                                  alertControllerWithTitle:@"关注确认"
                                                  message:@"是否确认关注？"
                                                  preferredStyle:UIAlertControllerStyleAlert];
            
            UIAlertAction *cancelAction = [UIAlertAction
                                           actionWithTitle:@"取消"
                                           style:UIAlertActionStyleCancel
                                           handler:nil];
            
            UIAlertAction *confirmAction = [UIAlertAction
                                            actionWithTitle:@"确定"
                                            style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction * _Nonnull action) {
                %orig(gesture);
            }];
            
            [alertController addAction:cancelAction];
            [alertController addAction:confirmAction];
            
            UIViewController *topController = [DYPlusManager getActiveTopController];
            if (topController) {
                [topController presentViewController:alertController animated:YES completion:nil];
            }
        });
    }else {
        %orig;
    }
}

%end

%hook AWEPlayInteractionUserAvatarFollowController
- (void)onFollowViewClicked:(UITapGestureRecognizer *)gesture {
	if (DYPlusCachedBool(@"DYYYfollowTips")) {

		dispatch_async(dispatch_get_main_queue(), ^{
		UIAlertController *alertController = [UIAlertController
											  alertControllerWithTitle:@"关注确认"
											  message:@"是否确认关注？"
											  preferredStyle:UIAlertControllerStyleAlert];

		UIAlertAction *cancelAction = [UIAlertAction
									   actionWithTitle:@"取消"
									   style:UIAlertActionStyleCancel
									   handler:nil];

		UIAlertAction *confirmAction = [UIAlertAction
										actionWithTitle:@"确定"
										style:UIAlertActionStyleDefault
										handler:^(UIAlertAction * _Nonnull action) {
			%orig(gesture);
		}];

		[alertController addAction:cancelAction];
		[alertController addAction:confirmAction];

		UIViewController *topController = [DYPlusManager getActiveTopController];
		if (topController) {
			[topController presentViewController:alertController animated:YES completion:nil];
		}
		});
	} else {
		%orig;
	}
}

%end

%hook AWEDemaciaChapterProgressSlider

- (void)layoutSubviews {
	%orig;

	if (DYPlusCachedBool(@"DYYYHideChapterProgress")) {
		[self removeFromSuperview];
	}
}

%end

%hook AWEStoryProgressSlideView

- (void)layoutSubviews {
	%orig;

	BOOL shouldHide = DYPlusCachedBool(@"DYYYHideStoryProgressSlide");
	if (!shouldHide)
		return;
	__block UIView *targetView = nil;
	[self.subviews enumerateObjectsUsingBlock:^(__kindof UIView *_Nonnull obj, NSUInteger idx, BOOL *_Nonnull stop) {
	  if ([obj isKindOfClass:NSClassFromString(@"UISlider")] || obj.frame.size.height < 5) {
		  targetView = obj.superview;
		  *stop = YES;
	  }
	}];

	if (targetView) {
		targetView.hidden = YES;
	} else {
	}
}

%end

%hook AWEPlayInteractionUserAvatarElement

- (void)layoutSubviews {
    %orig;
    
    // 检查是否启用了自定义相册图片
    if (DYPlusCachedBool(@"DYYYEnableCustomAlbum")) {
        NSString *customImagePath = DYPlusPreferenceString(@"DYYYCustomAlbumImagePath");
        
        if (customImagePath && [[NSFileManager defaultManager] fileExistsAtPath:customImagePath]) {
            // 查找相册按钮
            for (UIView *subview in self.subviews) {
                if ([subview isKindOfClass:[UIButton class]] && 
                    [subview.accessibilityIdentifier isEqualToString:@"avatar_album_button"]) {
                    
                    UIButton *albumButton = (UIButton *)subview;
                    
                    // 计算按钮大小
                    CGFloat buttonSize = 40.0; // 默认中号
                    
                    if (DYPlusCachedBool(@"DYYYCustomAlbumSizeSmall")) {
                        buttonSize = 30.0;
                    } else if (DYPlusCachedBool(@"DYYYCustomAlbumSizeMedium")) {
                        buttonSize = 40.0;
                    } else if (DYPlusCachedBool(@"DYYYCustomAlbumSizeLarge")) {
                        buttonSize = 50.0;
                    }
                    
                    // 调整按钮尺寸
                    albumButton.frame = CGRectMake(albumButton.frame.origin.x,
                                                  albumButton.frame.origin.y,
                                                  buttonSize,
                                                  buttonSize);
                    
                    // 加载自定义图片
                    UIImage *customImage = [UIImage imageWithContentsOfFile:customImagePath];
                    if (customImage) {
                        // 创建圆形图片
                        UIGraphicsBeginImageContextWithOptions(CGSizeMake(buttonSize, buttonSize), NO, 0);
                        
                        // 创建圆形裁剪路径
                        UIBezierPath *circlePath = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(0, 0, buttonSize, buttonSize)];
                        [circlePath addClip];
                        
                        // 绘制图片铺满整个圆形区域
                        [customImage drawInRect:CGRectMake(0, 0, buttonSize, buttonSize)];
                        
                        UIImage *roundedImage = UIGraphicsGetImageFromCurrentImageContext();
                        UIGraphicsEndImageContext();
                        
                        // 设置自定义图片
                        [albumButton setImage:roundedImage forState:UIControlStateNormal];
                        albumButton.backgroundColor = [UIColor clearColor];
                    }
                    
                    break;
                }
            }
        }
    }
}

%end

%hook AWEPlayInteractionSearchAnchorView

- (void)layoutSubviews {
	%orig;

	if (DYPlusCachedBool(@"DYYYHideInteractionSearch")) {
		[self removeFromSuperview];
		DYPlusRefreshFeedInformationOverlays();
		return;
	}
    DYPlusRefreshFeedInformationOverlays();
}
- (void)didMoveToSuperview {
    %orig;
    DYPlusRefreshFeedInformationOverlays();
}
- (void)setHidden:(BOOL)hidden {
    BOOL changed = (self.hidden != hidden);
    %orig(hidden);
    if (changed) DYPlusRefreshFeedInformationOverlays();
}
- (void)setAlpha:(CGFloat)alpha {
    BOOL changed = (fabs(self.alpha - alpha) > 0.001);
    %orig(alpha);
    if (changed) DYPlusRefreshFeedInformationOverlays();
}

%end

// 40.7.0 的独立拍同款入口与新版推荐栏；不依赖它们必须装进信息栈。
@interface AWEFeedSameStyleShootView : UIView
@end
@interface AWEFeedBottomBarRelatedSearchTipView : UIView
@end
%group DYPlusBottomActionViews
%hook AWEFeedSameStyleShootView
- (void)layoutSubviews {
    DYPlusPrepareFullscreenInformationLayout(self);
    %orig;
    DYPlusRefreshFeedInformationOverlays();
}
- (void)didMoveToSuperview {
    %orig;
    DYPlusRefreshFeedInformationOverlays();
}
- (void)setHidden:(BOOL)hidden {
    BOOL changed = (self.hidden != hidden);
    %orig(hidden);
    if (changed) DYPlusRefreshFeedInformationOverlays();
}
- (void)setAlpha:(CGFloat)alpha {
    BOOL changed = (fabs(self.alpha - alpha) > 0.001);
    %orig(alpha);
    if (changed) DYPlusRefreshFeedInformationOverlays();
}
%end
%hook AWEFeedBottomBarRelatedSearchTipView
- (void)layoutSubviews {
    DYPlusPrepareFullscreenInformationLayout(self);
    %orig;
    DYPlusRefreshFeedInformationOverlays();
}
- (void)didMoveToSuperview {
    %orig;
    DYPlusRefreshFeedInformationOverlays();
}
- (void)setHidden:(BOOL)hidden {
    BOOL changed = (self.hidden != hidden);
    %orig(hidden);
    if (changed) DYPlusRefreshFeedInformationOverlays();
}
- (void)setAlpha:(CGFloat)alpha {
    BOOL changed = (fabs(self.alpha - alpha) > 0.001);
    %orig(alpha);
    if (changed) DYPlusRefreshFeedInformationOverlays();
}
%end
%end

static char kDYPlusDescriptionOffsetAppliedKey;

%hook AWEPlayInteractionDescriptionScrollView

- (void)layoutSubviews {
	%orig;

	// 从用户设置中获取描述文本的垂直偏移量，避免无偏移时覆写父层与自身 transform
	NSString *descriptionOffsetValue = DYPlusPreferenceString(@"DYYYDescriptionVerticalOffset");
	CGFloat verticalOffset = descriptionOffsetValue.length > 0 ? [descriptionOffsetValue floatValue] : 0.0;
	UIView *grandParentView = self.superview ? self.superview.superview : nil;
	if (!grandParentView) {
		return;
	}
	if (verticalOffset != 0) {
		CGAffineTransform currentBase = DYPlusInformationOriginalTransform(grandParentView);
		CGAffineTransform wanted = CGAffineTransformMakeTranslation(0, verticalOffset);
		if (!CGAffineTransformEqualToTransform(currentBase, wanted)) {
			grandParentView.transform = wanted;
		}
		objc_setAssociatedObject(grandParentView, &kDYPlusDescriptionOffsetAppliedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
	} else if ([objc_getAssociatedObject(grandParentView, &kDYPlusDescriptionOffsetAppliedKey) boolValue]) {
		objc_setAssociatedObject(grandParentView, &kDYPlusDescriptionOffsetAppliedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
		CGAffineTransform currentBase = DYPlusInformationOriginalTransform(grandParentView);
		if (!CGAffineTransformIsIdentity(currentBase)) {
			grandParentView.transform = CGAffineTransformIdentity;
		}
	}
}

%end

%hook AWEStoryProgressContainerView
- (BOOL)isHidden {
	BOOL originalValue = %orig;
	BOOL customHide = DYPlusCachedBool(@"DYYYHideDotsIndicator");
	return originalValue || customHide;
}

- (void)setHidden:(BOOL)hidden {
	BOOL forceHide = DYPlusCachedBool(@"DYYYHideDotsIndicator");
	%orig(forceHide ? YES : hidden);
}
%end

%hook AWEPlayInteractionUserAvatarView
- (void)layoutSubviews {
	%orig;

	// 检查是否开启了隐藏关注提示的选项
	if (DYPlusCachedBool(@"DYYYHideFollowPromptView")) {
		// 遍历所有子视图
		for (UIView *subview in self.subviews) {
			// 查找普通UIView类型的子视图（这些通常包含提示信息）
			if ([subview isMemberOfClass:[UIView class]]) {
				// 遍历找到的视图中的子视图并将其透明度设为0（隐藏它们）
				for (UIView *childView in subview.subviews) {
					childView.alpha = 0.0;
				}
			}
		}
	}
}
%end

%hook AWEPlayInteractionTemplateButtonGroup
- (void)layoutSubviews {
	if (DYPlusCachedBool(@"DYYYHideTemplateGroup")) {
		if ([self respondsToSelector:@selector(removeFromSuperview)]) {
			[self removeFromSuperview];
		}
		self.hidden = YES;
		return;
	}
	%orig;
}
%end

%ctor {
    %init;
    Class speed = NSClassFromString(@"AFDFastSpeedView");
    Class album=NSClassFromString(@"AWEGCPAlbumProgressContainer");
    if (album && [album isSubclassOfClass:UIView.class]) %init(DYPlusAlbumProgressUpdates,DYPlusAlbumProgressLayout=album);
    Method update = class_getInstanceMethod(speed, @selector(updateUIIfFastSpeed:shouldDragEnterPureMode:text:));
    Method lock = class_getInstanceMethod(speed, @selector(updateSpeedLockBottomWithText:Type:));
    if (update && lock && strcmp(method_getTypeEncoding(update), "v32@0:8B16B20@24") == 0
        && strcmp(method_getTypeEncoding(lock), "v32@0:8@16q24") == 0) %init(DYPlusFastSpeedNativeUpdates);
    if (NSClassFromString(@"AWEFeedSameStyleShootView") && NSClassFromString(@"AWEFeedBottomBarRelatedSearchTipView")) %init(DYPlusBottomActionViews);
}
