#import "Core/UI/DYPlusTheme.h"
#import <objc/message.h>
#import <objc/runtime.h>
#import "Core/UI/DYPlusUIContext.h"

NSNotificationName const DYPlusHostThemeDidChangeNotification = @"DYPlusHostThemeDidChange";
void DYPlusScheduleHostThemeRefresh(void) {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ DYPlusScheduleHostThemeRefresh(); });
        return;
    }
    static BOOL pending;
    if (pending) return;
    pending = YES;
    [NSRunLoop.mainRunLoop performBlock:^{
        pending = NO;
        [NSNotificationCenter.defaultCenter postNotificationName:DYPlusHostThemeDidChangeNotification object:nil];
    }];
}

BOOL DYPlusThemeIsDark(void) {
    Class themeManagerClass = NSClassFromString(@"AWEUIThemeManager");
    if (themeManagerClass) {
        SEL isLightSelector = sel_registerName("isLightTheme");
        Method method = class_getClassMethod(themeManagerClass, isLightSelector);
        char type[8] = {0};
        if (method) method_getReturnType(method, type, sizeof(type));
        if (method && method_getNumberOfArguments(method) == 2 && (type[0] == 'B' || type[0] == 'c')) {
            BOOL (*isLightFn)(id, SEL) = (BOOL (*)(id, SEL))objc_msgSend;
            return !isLightFn(themeManagerClass, isLightSelector);
        }
    }

    if (@available(iOS 13.0, *)) {
        UIUserInterfaceStyle style = DYPlusActiveWindow().traitCollection.userInterfaceStyle;
        if (style == UIUserInterfaceStyleUnspecified) {
            style = UITraitCollection.currentTraitCollection.userInterfaceStyle;
        }
        return style == UIUserInterfaceStyleDark;
    }
    return NO;
}

UIColor *DYPlusThemeBackgroundColor(void) {
    return [UIColor colorWithWhite:0.0 alpha:0.2];
}

UIColor *DYPlusThemeSurfaceColor(void) {
    if (DYPlusThemeIsDark()) {
        return [UIColor colorWithRed:30.0 / 255.0
                               green:30.0 / 255.0
                                blue:30.0 / 255.0
                               alpha:1.0];
    }
    return UIColor.whiteColor;
}

UIColor *DYPlusThemePrimaryTextColor(void) {
    if (DYPlusThemeIsDark()) {
        return [UIColor colorWithRed:230.0 / 255.0
                               green:230.0 / 255.0
                                blue:235.0 / 255.0
                               alpha:1.0];
    }
    return [UIColor colorWithRed:45.0 / 255.0
                           green:47.0 / 255.0
                            blue:56.0 / 255.0
                           alpha:1.0];
}

UIColor *DYPlusThemeSecondaryTextColor(void) {
    if (DYPlusThemeIsDark()) {
        return [UIColor colorWithRed:160.0 / 255.0
                               green:160.0 / 255.0
                                blue:165.0 / 255.0
                               alpha:1.0];
    }
    return [UIColor colorWithRed:124.0 / 255.0
                           green:124.0 / 255.0
                            blue:130.0 / 255.0
                           alpha:1.0];
}

UIColor *DYPlusThemeSeparatorColor(void) {
    if (DYPlusThemeIsDark()) {
        return [UIColor colorWithRed:60.0 / 255.0
                               green:60.0 / 255.0
                                blue:60.0 / 255.0
                               alpha:1.0];
    }
    return [UIColor colorWithRed:230.0 / 255.0
                           green:230.0 / 255.0
                            blue:230.0 / 255.0
                           alpha:1.0];
}

UIColor *DYPlusThemeAccentColor(void) {
    return [UIColor colorWithRed:11.0 / 255.0
                           green:223.0 / 255.0
                            blue:154.0 / 255.0
                           alpha:1.0];
}

UIBlurEffectStyle DYPlusThemeBlurStyle(void) {
    return DYPlusThemeIsDark() ? UIBlurEffectStyleDark : UIBlurEffectStyleLight;
}

CGFloat DYPlusThemeBlurAlpha(void) {
    return DYPlusThemeIsDark() ? 0.3 : 0.2;
}
