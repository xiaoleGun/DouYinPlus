#import "Core/Runtime/DYPlusRuntime.h"
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "Services/Media/DYPlusManager.h"
#import "Core/Utilities/DYPlusUtils.h"
#import "Features/Live/DYPlusLiveBottomAvoidance.h"
#import "Integration/Headers/DYPlusAwemeHeaders.h"


// 使用 C 函数处理递归逻辑
static BOOL containsSubviewOfClass(UIView *view, Class targetClass) {
    if ([view isKindOfClass:targetClass]) {
        return YES;
    }
    
    for (UIView *subview in view.subviews) {
        if (containsSubviewOfClass(subview, targetClass)) {
            return YES;
        }
    }
    
    return NO;
}

%hook AWEElementStackView

static void DYPlusApplyElementStackScale(UIView *stack, NSString *prefKey, BOOL alignLeft) {
    if (!stack) {
        return;
    }
    NSString *scaleValue = DYPlusPreferenceString(prefKey);
    CGFloat scale = scaleValue.length > 0 ? [scaleValue floatValue] : 1.0;
    CGAffineTransform currentBase = DYPlusInformationOriginalTransform(stack);
    if (scale <= 0.0 || fabs(scale - 1.0) < 0.001) {
        if (!CGAffineTransformIsIdentity(currentBase)) {
            stack.transform = CGAffineTransformIdentity;
        }
        return;
    }
    CGFloat ty = 0.0;
    for (UIView *subview in stack.subviews) {
        CGFloat viewHeight = CGRectGetHeight(subview.bounds);
        ty += (viewHeight - viewHeight * scale) * 0.5;
    }
    CGFloat boundsWidth = CGRectGetWidth(stack.bounds);
    CGFloat tx = (boundsWidth - boundsWidth * scale) * 0.5;
    if (alignLeft) {
        tx -= boundsWidth * (1.0 - scale);
    }
    CGAffineTransform wanted = CGAffineTransformMake(scale, 0, 0, scale, tx, ty);
    if (!CGAffineTransformEqualToTransform(currentBase, wanted)) {
        stack.transform = wanted;
    }
}

%new
- (UIViewController *)firstAvailableUIViewController {
    UIResponder *responder = [self nextResponder];
    while (responder != nil) {
        if ([responder isKindOfClass:[UIViewController class]]) {
            return (UIViewController *)responder;
        }
        responder = [responder nextResponder];
    }
    return nil;
}

- (void)layoutSubviews {
    DYPlusPrepareFullscreenInformationLayout(self);
    DYPlusLivePrepareTextBottomAvoidance(self);
    %orig;
    UIViewController *vc = [self firstAvailableUIViewController];
    if ([vc isKindOfClass:%c(AWECommentInputViewController)]) {
        NSString *transparentValue = [[NSUserDefaults standardUserDefaults] stringForKey:@"DYYYGlobalTransparency"];
        if (transparentValue.length > 0) {
            CGFloat alphaValue = transparentValue.floatValue;
            if (alphaValue >= 0.0 && alphaValue <= 1.0) {
                self.alpha = alphaValue;
            }
        }
    }
    if ([vc isKindOfClass:%c(AWELiveNewPreStreamViewController)]) {
        NSString *transparentValue = [[NSUserDefaults standardUserDefaults] stringForKey:@"DYYYGlobalTransparency"];
        if (transparentValue.length > 0) {
            CGFloat alphaValue = transparentValue.floatValue;
            if (alphaValue >= 0.0 && alphaValue <= 1.0) {
                self.alpha = alphaValue;
            }
        }
    }
    // 处理视频流直播间文案缩放
    UIResponder *nextResponder = [self nextResponder];
    if ([nextResponder isKindOfClass:[UIView class]]) {
        UIView *parentView = (UIView *)nextResponder;
        UIViewController *viewController = [DYPlusUtils findViewControllerFromView:parentView];
        if ([viewController isKindOfClass:%c(AWELiveNewPreStreamViewController)]) {
            DYPlusApplyElementStackScale(self, @"DYYYNicknameScale", YES);
        }
    }

    UIViewController *viewController = [self firstAvailableUIViewController];
    if ([viewController isKindOfClass:%c(AWEPlayInteractionViewController)]) {
        // 先判断是否有accessibilityLabel
        BOOL isRightElement = NO;
        BOOL isLeftElement = NO;

        if (self.accessibilityLabel) {
            if ([self.accessibilityLabel isEqualToString:@"right"]) {
                isRightElement = YES;
            } else if ([self.accessibilityLabel isEqualToString:@"left"]) {
                isLeftElement = YES;
            }
        } else {
            for (UIView *subview in self.subviews) {
                // 使用 C 函数替代 %new 方法
                if (containsSubviewOfClass(subview, %c(AWEPlayInteractionUserAvatarView))) {
                    isRightElement = YES;
                    break;
                }
                if (containsSubviewOfClass(subview, %c(AWEFeedAnchorContainerView))) {
                    isLeftElement = YES;
                    break;
                }
            }
        }

        // 右侧元素的处理逻辑
        if (isRightElement) {
            DYPlusApplyElementStackScale(self, @"DYYYElementScale", NO);
        }
        // 左侧元素的处理逻辑
        else if (isLeftElement) {
            DYPlusApplyElementStackScale(self, @"DYYYNicknameScale", YES);
        }
    }
    // 先完成宿主与字号缩放，再定位；不能让后面的 transform 写入抹掉直播位移。
    DYPlusLiveScheduleForView(self);
    DYPlusScheduleFullscreenInformation(viewController.viewIfLoaded);
}

%end
