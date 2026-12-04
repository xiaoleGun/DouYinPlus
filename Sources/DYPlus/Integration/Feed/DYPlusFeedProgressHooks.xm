#import "Core/Runtime/DYPlusRuntime.h"
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <math.h>
#import "Services/Media/DYPlusManager.h"
#import "Integration/Headers/DYPlusAwemeHeaders.h"
#import "Core/Utilities/DYPlusUtils.h"

@interface AWEFeedProgressSlider (DYPlusProgressLabel)
- (NSString *)dyplus_formatTimeFromSeconds:(CGFloat)seconds;
- (CGFloat)dyplus_modelDurationInSeconds;
- (CGFloat)dyplus_durationFromModel:(id)model;
- (CGFloat)dyplus_scheduleVerticalOffset;
- (void)dyplus_removeScheduleLabels;
- (void)dyplus_updateScheduleLabelsWithCurrentTime:(CGFloat)currentTime totalDuration:(CGFloat)totalDuration;
- (UIColor *)dyplus_labelColor;
@end

@interface AWEPlayInteractionProgressController (DYPlusProgressLabel)
- (void)dyplus_syncScheduleLabelsWithCurrentTime:(CGFloat)currentTime totalDuration:(CGFloat)totalDuration;
@end

@interface AWEDProgressCoreContainer : UIView
@end

@interface AWEDProgressCoreContainer (DYPlusProgressLabel)
- (void)dyplus_syncScheduleLabelsWithCurrentTime:(CGFloat)currentTime totalDuration:(CGFloat)totalDuration;
@end

@interface UIView (DYPlusProgressLabelLegacy)
- (void)dyplus_updateScheduleLabelsLegacyWithCurrentTime:(CGFloat)currentTime totalDuration:(CGFloat)totalDuration model:(id)model;
@end

static char kDYPlusSliderLastCurrentTimeKey;
static char kDYPlusSliderLastTotalDurationKey;
static char kDYPlusSliderHasCachedTimeKey;
static const NSInteger kDYPlusProgressLeftLabelTag = 10001;
static const NSInteger kDYPlusProgressRightLabelTag = 10002;

static NSString *DYPlusFormatProgressTime(CGFloat seconds) {
    CGFloat safeSeconds = (!isfinite(seconds) || seconds < 0) ? 0.0 : seconds;
    NSInteger total = (NSInteger)floor(safeSeconds);
    NSInteger hours = total / 3600;
    NSInteger minutes = (total % 3600) / 60;
    NSInteger secs = total % 60;
    if (hours > 0) {
        return [NSString stringWithFormat:@"%02ld:%02ld:%02ld", (long)hours, (long)minutes, (long)secs];
    }
    return [NSString stringWithFormat:@"%02ld:%02ld", (long)minutes, (long)secs];
}

static CGFloat DYPlusScheduleVerticalOffset(void) {
    CGFloat verticalOffset = -12.5;
    NSString *offsetValueString = DYPlusPreferenceString(@"DYYYTimelineVerticalPosition");
    if (offsetValueString.length > 0) {
        CGFloat configuredOffset = [offsetValueString floatValue];
        if (configuredOffset != 0) {
            verticalOffset = configuredOffset;
        }
    }
    return verticalOffset;
}

static UIColor *DYPlusScheduleLabelColor(void) {
    NSString *labelColorHex = DYPlusPreferenceString(@"DYYYProgressLabelColor");
    if (labelColorHex && labelColorHex.length > 0) {
        @try {
            UIColor *labelColor = [DYPlusManager colorWithHexString:labelColorHex];
            if (labelColor) {
                return labelColor;
            }
        } @catch (NSException *exception) {
        }
    }
    return [UIColor whiteColor];
}

static CGFloat DYPlusDurationFromModel(id model) {
    if (!model) {
        return 0;
    }
    if ([model respondsToSelector:@selector(videoDuration)]) {
        @try {
            CGFloat videoDurationMs = [[model valueForKey:@"videoDuration"] doubleValue];
            if (videoDurationMs > 0) {
                return videoDurationMs / 1000.0;
            }
        } @catch (__unused NSException *e) {}
    }
    if ([model respondsToSelector:@selector(video)]) {
        @try {
            id video = [model valueForKey:@"video"];
            if (video && [video respondsToSelector:@selector(duration)]) {
                CGFloat videoMs = [[video valueForKey:@"duration"] doubleValue];
                if (videoMs > 0) {
                    return videoMs > 3600.0 ? (videoMs / 1000.0) : videoMs;
                }
            }
        } @catch (__unused NSException *e) {}
    }
    if ([model respondsToSelector:@selector(duration)]) {
        @try {
            CGFloat duration = [[model valueForKey:@"duration"] doubleValue];
            if (duration > 0) {
                return duration > 3600.0 ? (duration / 1000.0) : duration;
            }
        } @catch (__unused NSException *e) {}
    }
    return 0;
}

static void DYPlusRemoveScheduleLabelsForSlider(UIView *slider) {
    UIView *parentView = slider.superview;
    if (!parentView) {
        return;
    }
    [[parentView viewWithTag:kDYPlusProgressLeftLabelTag] removeFromSuperview];
    [[parentView viewWithTag:kDYPlusProgressRightLabelTag] removeFromSuperview];
}

static void DYPlusResolveSliderTime(UIView *slider, CGFloat *currentTime, CGFloat *totalDuration, BOOL cacheIfNonZero) {
    if (!slider || !currentTime || !totalDuration) {
        return;
    }
    if (*currentTime > 0 || *totalDuration > 0) {
        if (cacheIfNonZero) {
            objc_setAssociatedObject(slider, &kDYPlusSliderLastCurrentTimeKey, @(*currentTime), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            objc_setAssociatedObject(slider, &kDYPlusSliderLastTotalDurationKey, @(*totalDuration), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            objc_setAssociatedObject(slider, &kDYPlusSliderHasCachedTimeKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        return;
    }
    if ([objc_getAssociatedObject(slider, &kDYPlusSliderHasCachedTimeKey) boolValue]) {
        *currentTime = [objc_getAssociatedObject(slider, &kDYPlusSliderLastCurrentTimeKey) doubleValue];
        *totalDuration = [objc_getAssociatedObject(slider, &kDYPlusSliderLastTotalDurationKey) doubleValue];
    }
}

static void DYPlusUpdateScheduleLabelsForSlider(UIView *slider, CGFloat currentTime, CGFloat totalDuration, id fallbackModel) {
    if (!slider) {
        return;
    }
    if (!DYPlusCachedBool(@"DYYYisShowScheduleDisplay")) {
        DYPlusRemoveScheduleLabelsForSlider(slider);
        return;
    }
    if (![NSThread isMainThread]) {
        __weak UIView *weakSlider = slider;
        __weak id weakModel = fallbackModel;
        dispatch_async(dispatch_get_main_queue(), ^{
            DYPlusUpdateScheduleLabelsForSlider(weakSlider, currentTime, totalDuration, weakModel);
        });
        return;
    }

    UIView *parentView = slider.superview;
    if (!parentView) {
        return;
    }

    DYPlusResolveSliderTime(slider, &currentTime, &totalDuration, YES);

    NSString *scheduleStyle = DYPlusPreferenceString(@"DYYYScheduleStyle");
    BOOL showRightRemainingTime = [scheduleStyle isEqualToString:@"进度条右侧剩余"];
    BOOL showRightCompleteTime = [scheduleStyle isEqualToString:@"进度条右侧完整"];
    BOOL showLeftRemainingTime = [scheduleStyle isEqualToString:@"进度条左侧剩余"];
    BOOL showLeftCompleteTime = [scheduleStyle isEqualToString:@"进度条左侧完整"];

    // 默认（scheduleStyle 为空）时左右都显示；只有明确指定右侧模式才只显示右侧；只有明确指定左侧模式才只显示左侧
    BOOL shouldShowLeftLabel = !showRightRemainingTime && !showRightCompleteTime;
    BOOL shouldShowRightLabel = !showLeftRemainingTime && !showLeftCompleteTime;

    CGFloat modelDuration = 0;
    if ([slider respondsToSelector:@selector(dyplus_modelDurationInSeconds)]) {
        modelDuration = [(AWEFeedProgressSlider *)slider dyplus_modelDurationInSeconds];
    }
    if (modelDuration <= 0 && fallbackModel) {
        modelDuration = DYPlusDurationFromModel(fallbackModel);
    }
    CGFloat effectiveTotalDuration = totalDuration > 0 ? totalDuration : modelDuration;
    if (effectiveTotalDuration < 0) {
        effectiveTotalDuration = 0;
    }

    CGFloat effectiveCurrentTime = currentTime;
    if (effectiveCurrentTime < 0) {
        effectiveCurrentTime = 0;
    }
    if (effectiveTotalDuration > 0 && effectiveCurrentTime > effectiveTotalDuration) {
        effectiveCurrentTime = effectiveTotalDuration;
    }

    CGRect sliderFrameInParent = [slider convertRect:slider.bounds toView:parentView];
    if (CGRectGetWidth(sliderFrameInParent) <= 1.0 || CGRectGetHeight(sliderFrameInParent) <= 1.0) {
        return;
    }
    CGFloat labelYPosition = CGRectGetMinY(sliderFrameInParent) + DYPlusScheduleVerticalOffset();
    CGFloat labelHeight = 15.0;
    UIFont *labelFont = [UIFont systemFontOfSize:8];
    UIColor *labelColor = DYPlusScheduleLabelColor();

    UILabel *leftLabel = (UILabel *)[parentView viewWithTag:kDYPlusProgressLeftLabelTag];
    if (leftLabel && ![leftLabel isKindOfClass:[UILabel class]]) {
        [leftLabel removeFromSuperview];
        leftLabel = nil;
    }

    if (shouldShowLeftLabel) {
        if (!leftLabel) {
            leftLabel = [[UILabel alloc] init];
            leftLabel.backgroundColor = [UIColor clearColor];
            leftLabel.tag = kDYPlusProgressLeftLabelTag;
            [parentView addSubview:leftLabel];
        }
        leftLabel.font = labelFont;
        leftLabel.textColor = labelColor;

        NSString *newLeftText = nil;
        if (showLeftRemainingTime) {
            newLeftText = DYPlusFormatProgressTime(MAX(effectiveTotalDuration - effectiveCurrentTime, 0));
        } else if (showLeftCompleteTime) {
            newLeftText = [NSString stringWithFormat:@"%@/%@", DYPlusFormatProgressTime(effectiveCurrentTime), DYPlusFormatProgressTime(effectiveTotalDuration)];
        } else {
            newLeftText = DYPlusFormatProgressTime(effectiveCurrentTime);
        }

        if (![leftLabel.text isEqualToString:newLeftText]) {
            leftLabel.text = newLeftText;
            [leftLabel sizeToFit];
        }
        leftLabel.frame = CGRectMake(CGRectGetMinX(sliderFrameInParent), labelYPosition, CGRectGetWidth(leftLabel.bounds), labelHeight);
    } else {
        [leftLabel removeFromSuperview];
    }

    UILabel *rightLabel = (UILabel *)[parentView viewWithTag:kDYPlusProgressRightLabelTag];
    if (rightLabel && ![rightLabel isKindOfClass:[UILabel class]]) {
        [rightLabel removeFromSuperview];
        rightLabel = nil;
    }

    if (shouldShowRightLabel) {
        if (!rightLabel) {
            rightLabel = [[UILabel alloc] init];
            rightLabel.backgroundColor = [UIColor clearColor];
            rightLabel.tag = kDYPlusProgressRightLabelTag;
            [parentView addSubview:rightLabel];
        }
        rightLabel.font = labelFont;
        rightLabel.textColor = labelColor;

        NSString *newRightText = nil;
        if (showRightRemainingTime) {
            newRightText = DYPlusFormatProgressTime(MAX(effectiveTotalDuration - effectiveCurrentTime, 0));
        } else if (showRightCompleteTime) {
            newRightText = [NSString stringWithFormat:@"%@/%@", DYPlusFormatProgressTime(effectiveCurrentTime), DYPlusFormatProgressTime(effectiveTotalDuration)];
        } else {
            newRightText = DYPlusFormatProgressTime(effectiveTotalDuration);
        }

        if (![rightLabel.text isEqualToString:newRightText]) {
            rightLabel.text = newRightText;
            [rightLabel sizeToFit];
        }
        CGFloat rightLabelX = MAX(CGRectGetMaxX(sliderFrameInParent) - CGRectGetWidth(rightLabel.bounds), CGRectGetMinX(sliderFrameInParent));
        rightLabel.frame = CGRectMake(rightLabelX, labelYPosition, CGRectGetWidth(rightLabel.bounds), labelHeight);
    } else {
        [rightLabel removeFromSuperview];
    }
}

static void DYPlusSyncScheduleLabelsForHost(id host, CGFloat currentTime, CGFloat totalDuration) {
    if (!host || ![host respondsToSelector:@selector(progressSlider)]) {
        return;
    }
    id progressSlider = nil;
    @try {
        progressSlider = [host valueForKey:@"progressSlider"];
    } @catch (__unused NSException *e) {}
    if (!progressSlider) {
        return;
    }
    if (!DYPlusCachedBool(@"DYYYisShowScheduleDisplay")) {
        if ([progressSlider respondsToSelector:@selector(dyplus_removeScheduleLabels)]) {
            [progressSlider dyplus_removeScheduleLabels];
        } else if ([progressSlider isKindOfClass:[UIView class]]) {
            DYPlusRemoveScheduleLabelsForSlider((UIView *)progressSlider);
        }
        return;
    }
    id model = nil;
    if ([host respondsToSelector:@selector(model)]) {
        @try {
            model = [host valueForKey:@"model"];
        } @catch (__unused NSException *e) {}
    }
    if ([progressSlider respondsToSelector:@selector(dyplus_updateScheduleLabelsWithCurrentTime:totalDuration:)]) {
        [progressSlider dyplus_updateScheduleLabelsWithCurrentTime:currentTime totalDuration:totalDuration];
    } else if ([progressSlider isKindOfClass:[UIView class]]) {
        [(UIView *)progressSlider dyplus_updateScheduleLabelsLegacyWithCurrentTime:currentTime totalDuration:totalDuration model:model];
    }
}

@implementation UIView (DYPlusProgressLabelLegacy)

- (NSString *)dyplus_legacyFormatTimeFromSeconds:(CGFloat)seconds {
    return DYPlusFormatProgressTime(seconds);
}

- (CGFloat)dyplus_legacyScheduleVerticalOffset {
    return DYPlusScheduleVerticalOffset();
}

- (CGFloat)dyplus_legacyModelDurationInSeconds:(id)model {
    return DYPlusDurationFromModel(model);
}

- (void)dyplus_updateScheduleLabelsLegacyWithCurrentTime:(CGFloat)currentTime totalDuration:(CGFloat)totalDuration model:(id)model {
    DYPlusUpdateScheduleLabelsForSlider(self, currentTime, totalDuration, model);
}

@end

%hook AWEFeedProgressSlider

%new
- (NSString *)dyplus_formatTimeFromSeconds:(CGFloat)seconds {
    return DYPlusFormatProgressTime(seconds);
}

%new
- (CGFloat)dyplus_modelDurationInSeconds {
    id delegate = self.progressSliderDelegate;
    if (delegate && [delegate respondsToSelector:@selector(model)]) {
        @try {
            id model = [delegate valueForKey:@"model"];
            CGFloat duration = [self dyplus_durationFromModel:model];
            if (duration > 0) {
                return duration;
            }
        } @catch (__unused NSException *e) {}
    }
    return 0;
}

%new
- (CGFloat)dyplus_durationFromModel:(id)model {
    return DYPlusDurationFromModel(model);
}

%new
- (CGFloat)dyplus_scheduleVerticalOffset {
    return DYPlusScheduleVerticalOffset();
}

%new
- (UIColor *)dyplus_labelColor {
    return DYPlusScheduleLabelColor();
}

%new
- (void)dyplus_removeScheduleLabels {
    DYPlusRemoveScheduleLabelsForSlider(self);
}

%new
- (void)dyplus_updateScheduleLabelsWithCurrentTime:(CGFloat)currentTime totalDuration:(CGFloat)totalDuration {
    DYPlusUpdateScheduleLabelsForSlider(self, currentTime, totalDuration, nil);
}

- (id)initWithFrame:(CGRect)frame {
    id result = %orig;
    [[NSNotificationCenter defaultCenter] addObserver:self
                                            selector:@selector(handleSettingChanged:)
                                                name:@"DYYYSettingChanged"
                                              object:nil];
    return result;
}

%new
- (void)handleSettingChanged:(NSNotification *)notification {
    @try {
        NSDictionary *userInfo = notification.userInfo;
        if (!userInfo) return;

        NSString *key = userInfo[@"key"];
        if (!key) return;

        if ([key isEqualToString:@"DYYYHideVideoProgress"] ||
            [key isEqualToString:@"DYYYisShowScheduleDisplay"] ||
            [key isEqualToString:@"DYYYScheduleStyle"] ||
            [key isEqualToString:@"DYYYProgressLabelColor"] ||
            [key isEqualToString:@"DYYYTimelineVerticalPosition"]) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if ([key isEqualToString:@"DYYYHideVideoProgress"] ||
                    [key isEqualToString:@"DYYYisShowScheduleDisplay"]) {
                    self.alpha = DYPlusCachedBool(@"DYYYHideVideoProgress") ? 0.0 : 1.0;
                }
                if (DYPlusCachedBool(@"DYYYisShowScheduleDisplay")) {
                    [self dyplus_updateScheduleLabelsWithCurrentTime:0 totalDuration:0];
                } else {
                    [self dyplus_removeScheduleLabels];
                }
            });
        }
    } @catch (NSException *exception) {
        NSLog(@"[DYYY] 处理设置更改异常: %@", exception);
    }
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self name:@"DYYYSettingChanged" object:nil];
    %orig;
}

- (void)layoutSubviews {
    %orig;

    if (DYPlusCachedBool(@"DYYYHideVideoProgress") && self.alpha > 0.001) {
        self.alpha = 0.0;
    }
    if (DYPlusCachedBool(@"DYYYisShowScheduleDisplay")) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self dyplus_updateScheduleLabelsWithCurrentTime:0 totalDuration:0];
        });
    }
}

- (void)setAlpha:(CGFloat)alpha {
    if (DYPlusCachedBool(@"DYYYHideVideoProgress")) {
        %orig(0.0);
    } else if (DYPlusCachedBool(@"DYYYisShowScheduleDisplay")) {
        %orig(1.0);
    } else {
        %orig(alpha);
    }
}

- (void)setLimitUpperActionArea:(BOOL)arg1 {
    %orig;

    if (DYPlusCachedBool(@"DYYYisShowScheduleDisplay")) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self dyplus_updateScheduleLabelsWithCurrentTime:0 totalDuration:0];
        });
    }
}

%end


%hook AWEPlayInteractionProgressController

%new
- (void)dyplus_syncScheduleLabelsWithCurrentTime:(CGFloat)currentTime totalDuration:(CGFloat)totalDuration {
    DYPlusSyncScheduleLabelsForHost(self, currentTime, totalDuration);
}

- (void)updateProgressSliderWithTime:(CGFloat)arg1 totalDuration:(CGFloat)arg2 {
    %orig;
    [self dyplus_syncScheduleLabelsWithCurrentTime:arg1 totalDuration:arg2];
}

- (void)setContainerHidden:(BOOL)hidden {
    %orig(hidden);
    if (DYPlusCachedBool(@"DYYYHideVideoProgress") && !hidden && [self.progressSlider isKindOfClass:[UIView class]]) {
        ((UIView *)self.progressSlider).alpha = 0.0;
    }
}

%end


%hook AWEDProgressCoreContainer

- (void)layoutSubviews {
    %orig;
    DYPlusScheduleInformationForView(self);
}

%new
- (void)dyplus_syncScheduleLabelsWithCurrentTime:(CGFloat)currentTime totalDuration:(CGFloat)totalDuration {
    DYPlusSyncScheduleLabelsForHost(self, currentTime, totalDuration);
}

- (void)updateProgressSliderWithTime:(CGFloat)arg1 totalDuration:(CGFloat)arg2 {
    %orig;
    [self dyplus_syncScheduleLabelsWithCurrentTime:arg1 totalDuration:arg2];
}

%end
