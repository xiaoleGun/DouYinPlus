//
//  DYPlusSpeedHooks.xm
//  DYYY
//
//  倍速 hook（拆分自 DYYY.xm）。
//

#import "Integration/Common/DYPlusMainHooksShared.h"
#import "Core/UI/DYPlusUIContext.h"

%hook AWEAwemePlayVideoViewController

- (void)setIsAutoPlay:(BOOL)arg0 {
    %orig(arg0);
    DYPlusApplyPreparedPlaybackSpeedToPlayer(self);
}

%end

%hook AWEPlayInteractionSpeedController

static CGFloat currentLongPressSpeed = 0;
static BOOL isGestureActive = NO;

- (CGFloat)longPressFastSpeedValue {
    float longPressSpeed = DYPlusGetFloat(@"DYYYLongPressSpeed");
    if (longPressSpeed == 0) {
        longPressSpeed = 2.0;
    }
    return longPressSpeed;
}

- (void)changeSpeed:(double)speed {
    if (speed <= 1.0 && dyplusLongPressLockedSpeedActive) DYPlusSetPlaybackOverlayActive(NO);
    float longPressSpeed = DYPlusGetFloat(@"DYYYLongPressSpeed");

    if (isGestureActive && currentLongPressSpeed > 0) {
        %orig(currentLongPressSpeed);
        return;
    }

    if (speed == 2.0 && longPressSpeed != 0 && longPressSpeed != 2.0) {
        %orig(longPressSpeed);
        return;
    }

    if (speed <= 1.0 && dyplusLongPressLockedSpeedActive) {
        DYPlusEndLockedLongPressSpeedAndRestoreIfNeeded();
    }

    %orig(speed);
}

- (void)handleLongPressFastSpeed:(UILongPressGestureRecognizer *)gesture {
    BOOL enableSpeedGesture = DYPlusGetBool(@"DYYYEnableLongPressSpeedGesture");
    CGPoint location = [gesture locationInView:gesture.view];
    static CGFloat initialTouchY = 0;
    BOOL isBeginning = gesture.state == UIGestureRecognizerStateBegan;
    BOOL isEnding = gesture.state == UIGestureRecognizerStateEnded ||
                    gesture.state == UIGestureRecognizerStateCancelled ||
                    gesture.state == UIGestureRecognizerStateFailed;

    if (isBeginning) {
        DYPlusSetPlaybackOverlayActive(YES);
        dyplusLongPressFastSpeedActive = YES;
        dyplusLongPressLockedSpeedActive = NO;
    } else if (isEnding) {
        isGestureActive = NO;
        currentLongPressSpeed = 0;
        initialTouchY = 0;
        dyplusLongPressFastSpeedActive = NO;
    }

    %orig;

    if (isEnding) {
        DYPlusSetPlaybackOverlayActive(dyplusLongPressLockedSpeedActive);
        DYPlusScheduleConfiguredPlaybackSpeedRestore();
    }

    if (!enableSpeedGesture) {
        return;
    }

    if (isBeginning) {
        initialTouchY = location.y;
        isGestureActive = YES;

        float longPressSpeed = DYPlusGetFloat(@"DYYYLongPressSpeed");
        if (longPressSpeed == 0) {
            longPressSpeed = 2.0;
        }
        currentLongPressSpeed = longPressSpeed;
    }
    else if (gesture.state == UIGestureRecognizerStateChanged && isGestureActive) {
        CGFloat deltaY = location.y - initialTouchY;
        CGFloat threshold = 10.0;

        if (fabs(deltaY) > threshold) {
            CGFloat speedChange;
            speedChange = (deltaY > 0) ? 0.25 : -0.25;

            CGFloat newSpeed = currentLongPressSpeed + speedChange;
            newSpeed = MAX(0.5, MIN(3.0, newSpeed));

            if (newSpeed != currentLongPressSpeed) {
                currentLongPressSpeed = newSpeed;
                initialTouchY = location.y;
                [self changeSpeed:currentLongPressSpeed];
            }
        }
    }
}

- (void)handleLongPressLockedSpeedBegan {
    DYPlusSetPlaybackOverlayActive(YES);
    dyplusLongPressFastSpeedActive = YES;
    dyplusLongPressLockedSpeedActive = NO;
    %orig;
}

%end

static BOOL DYPlusExtractSpeedValue(id arg, double *outSpeed) {
    if (!arg || !outSpeed) {
        return NO;
    }
    if ([arg isKindOfClass:[NSNumber class]]) {
        *outSpeed = [(NSNumber *)arg doubleValue];
        return YES;
    }
    for (NSString *selName in @[@"currentSpeed", @"speed"]) {
        SEL selector = NSSelectorFromString(selName);
        Method method = class_getInstanceMethod([arg class], selector);
        if (!method || method_getNumberOfArguments(method) != 2) {
            continue;
        }
        char retType[8] = {0};
        method_getReturnType(method, retType, sizeof(retType));
        if (retType[0] == 'd') {
            *outSpeed = ((double (*)(id, SEL))objc_msgSend)(arg, selector);
            return YES;
        }
        if (retType[0] == 'f') {
            *outSpeed = (double)((float (*)(id, SEL))objc_msgSend)(arg, selector);
            return YES;
        }
    }
    return NO;
}

%group DYPlusLockedDoubleSpeed407
%hook AWEPlayInteractionSpeedController
- (void)handleLongPressLockedDoubleSpeedChanged:(CGPoint)point gesture:(UIGestureRecognizer *)gesture {
    DYPlusSetPlaybackOverlayActive(YES);
    dyplusLongPressFastSpeedActive = YES;
    dyplusLongPressLockedSpeedActive = NO;
    %orig(point, gesture);
}

- (void)handleLongPressLockedDoubleSpeedEnded:(CGPoint)point gesture:(UIGestureRecognizer *)gesture {
    DYPlusSetPlaybackOverlayActive(YES);
    %orig(point, gesture);
    dyplusLongPressFastSpeedActive = NO;
    dyplusLongPressLockedSpeedActive = YES;
}
%end
%end

%group DYPlusSpeedControlDidChangeObj
%hook AWEPlayInteractionSpeedController
- (void)longPressSpeedControlDidChangeSpeed:(id)speedArg {
    double speed = 0.0;
    BOOL hasSpeed = DYPlusExtractSpeedValue(speedArg, &speed);
    if (hasSpeed && speed <= 1.0 && dyplusLongPressLockedSpeedActive) {
        DYPlusSetPlaybackOverlayActive(NO);
    }
    %orig(speedArg);
    if (hasSpeed && speed <= 1.0 && dyplusLongPressLockedSpeedActive) {
        DYPlusEndLockedLongPressSpeedAndRestoreIfNeeded();
    }
}
%end
%end

@interface DYPlusLegacySpeedControlHost : NSObject @end
%group DYPlusSpeedControlDidChangeDouble
%hook DYPlusLegacySpeedControlHost
- (void)longPressSpeedControlDidChangeSpeed:(double)speed {
    if (speed <= 1.0 && dyplusLongPressLockedSpeedActive) DYPlusSetPlaybackOverlayActive(NO);
    %orig(speed);
    if (speed <= 1.0 && dyplusLongPressLockedSpeedActive) {
        DYPlusEndLockedLongPressSpeedAndRestoreIfNeeded();
    }
}
%end
%end

%ctor {
    // 初始化本文件的未分组 hook
    %init;

    Class speedCls = NSClassFromString(@"AWEPlayInteractionSpeedController");
    if (speedCls) {
        Method changedMethod = class_getInstanceMethod(speedCls, @selector(handleLongPressLockedDoubleSpeedChanged:gesture:));
        Method endedMethod = class_getInstanceMethod(speedCls, @selector(handleLongPressLockedDoubleSpeedEnded:gesture:));
        const char *changedTypes = changedMethod ? method_getTypeEncoding(changedMethod) : NULL;
        const char *endedTypes = endedMethod ? method_getTypeEncoding(endedMethod) : NULL;
        if (changedTypes && endedTypes &&
            strcmp(changedTypes, "v40@0:8{CGPoint=dd}16@32") == 0 &&
            strcmp(endedTypes, "v40@0:8{CGPoint=dd}16@32") == 0) {
            %init(DYPlusLockedDoubleSpeed407);
        }

        Method didChangeMethod = class_getInstanceMethod(speedCls, @selector(longPressSpeedControlDidChangeSpeed:));
        const char *didChangeTypes = didChangeMethod ? method_getTypeEncoding(didChangeMethod) : NULL;
        if (didChangeTypes && strcmp(didChangeTypes, "v24@0:8@16") == 0) {
            %init(DYPlusSpeedControlDidChangeObj);
        } else if (didChangeTypes && strcmp(didChangeTypes, "v24@0:8d16") == 0) {
            %init(DYPlusSpeedControlDidChangeDouble, DYPlusLegacySpeedControlHost = speedCls);
        }
    }
}
