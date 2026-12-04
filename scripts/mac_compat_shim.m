// Mac-debug-only compatibility & diagnostic shim for running decrypted Douyin on Apple Silicon Mac.
// Compiled and injected exclusively by scripts/mac_debug_dyplus.sh; never linked into production DYPlus.dylib.

#import <CoreTelephony/CTCellularData.h>
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <dlfcn.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <ptrauth.h>

static NSString *const kTargetBundleID = @"com.ss.iphone.ugc.Aweme";
static NSObject *gLogLock;
static NSString *gLogPath;
static NSString *gVerifyLogPath;

static NSString *DYPlusLogsDirectory(void) {
    NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    if (docs.length == 0) return nil;
    NSString *dir = [docs stringByAppendingPathComponent:@"DYPlus/Logs"];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    return dir;
}

static void DYPlusVerifyLog(NSString *format, ...) NS_FORMAT_FUNCTION(1, 2);
static void DYPlusVerifyLog(NSString *format, ...) {
    if (!format) return;
    va_list ap;
    va_start(ap, format);
    NSString *msg = [[NSString alloc] initWithFormat:format arguments:ap];
    va_end(ap);

    NSLog(@"[DYPlusVerify] %@", msg);
    @synchronized(gLogLock) {
        if (!gVerifyLogPath) {
            NSString *dir = DYPlusLogsDirectory();
            if (dir) gVerifyLogPath = [dir stringByAppendingPathComponent:@"MacVerify.log"];
        }
        if (gVerifyLogPath.length > 0) {
            static NSDateFormatter *vfmt = nil;
            if (!vfmt) {
                vfmt = [[NSDateFormatter alloc] init];
                vfmt.dateFormat = @"HH:mm:ss.SSS";
            }
            NSString *line = [NSString stringWithFormat:@"%@ %@\n", [vfmt stringFromDate:[NSDate date]], msg];
            NSData *data = [line dataUsingEncoding:NSUTF8StringEncoding];
            if (data) {
                if (![[NSFileManager defaultManager] fileExistsAtPath:gVerifyLogPath]) {
                    [data writeToFile:gVerifyLogPath atomically:NO];
                } else {
                    NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:gVerifyLogPath];
                    if (fh) {
                        [fh seekToEndOfFile];
                        [fh writeData:data];
                        [fh closeFile];
                    }
                }
            }
        }
    }
}

static BOOL DYPlusIsRunningOnMac(void) {
    NSProcessInfo *pi = [NSProcessInfo processInfo];
    if ([pi respondsToSelector:@selector(isiOSAppOnMac)] && pi.isiOSAppOnMac) {
        return YES;
    }
    if ([pi respondsToSelector:@selector(isMacCatalystApp)] && pi.isMacCatalystApp) {
        return YES;
    }
    return NO;
}

static void DYPlusMacLog(NSString *format, ...) NS_FORMAT_FUNCTION(1, 2);
static void DYPlusMacLog(NSString *format, ...) {
    if (!format) return;
    va_list ap;
    va_start(ap, format);
    NSString *msg = [[NSString alloc] initWithFormat:format arguments:ap];
    va_end(ap);

    NSLog(@"[DYPlusMacCompat] %@", msg);

    @synchronized(gLogLock) {
        if (!gLogPath) {
            NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
            if (docs.length > 0) {
                NSString *dir = [docs stringByAppendingPathComponent:@"DYPlus/Logs"];
                [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
                gLogPath = [dir stringByAppendingPathComponent:@"MacCompat.log"];
            }
        }
        if (gLogPath.length > 0) {
            static NSDateFormatter *fmt = nil;
            if (!fmt) {
                fmt = [[NSDateFormatter alloc] init];
                fmt.dateFormat = @"yyyy-MM-dd HH:mm:ss.SSS";
            }
            NSString *line = [NSString stringWithFormat:@"%@ %@\n", [fmt stringFromDate:[NSDate date]], msg];
            NSData *data = [line dataUsingEncoding:NSUTF8StringEncoding];
            if (data) {
                if (![[NSFileManager defaultManager] fileExistsAtPath:gLogPath]) {
                    [data writeToFile:gLogPath atomically:NO];
                } else {
                    NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:gLogPath];
                    if (fh) {
                        [fh seekToEndOfFile];
                        [fh writeData:data];
                        [fh closeFile];
                    }
                }
            }
        }
    }
}

static BOOL DYPlusCallerIsHostApp(const void *retAddr) {
    if (!retAddr) return NO;
    const void *stripped = retAddr;
#if __has_feature(ptrauth_calls)
    stripped = ptrauth_strip(retAddr, ptrauth_key_return_address);
#endif
    Dl_info info;
    if (dladdr(stripped, &info) == 0 || !info.dli_fname) {
        return NO;
    }
    const char *path = info.dli_fname;
    if (strstr(path, "/Aweme.app/") == NULL) {
        return NO;
    }
    if (strstr(path, "/DYPlus.dylib") != NULL || strstr(path, "/DYPlusMacCompat.dylib") != NULL) {
        return NO;
    }
    return YES;
}

static IMP DYPlusReplaceInstanceMethod(Class cls, SEL sel, IMP newIMP) {
    if (!cls || !sel || !newIMP) return NULL;
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return NULL;
    const char *types = method_getTypeEncoding(m);
    if (class_addMethod(cls, sel, newIMP, types)) {
        return method_getImplementation(m);
    }
    return method_setImplementation(m, newIMP);
}

static IMP DYPlusReplaceClassMethod(Class cls, SEL sel, IMP newIMP) {
    if (!cls || !sel || !newIMP) return NULL;
    Class meta = object_getClass(cls);
    if (!meta) return NULL;
    Method m = class_getInstanceMethod(meta, sel);
    if (!m) return NULL;
    const char *types = method_getTypeEncoding(m);
    if (class_addMethod(meta, sel, newIMP, types)) {
        return method_getImplementation(m);
    }
    return method_setImplementation(m, newIMP);
}

#pragma mark - Bundle ID Hooks (Host-Scoped)

static id (*gOrigBundleIdentifier)(id, SEL) = NULL;
static id (*gOrigObjectForInfoKey)(id, SEL, NSString *) = NULL;
static id (*gOrigInfoDictionary)(id, SEL) = NULL;

static id DYPlus_mainBundleIdentifier(id self, SEL _cmd) {
    void *ra = __builtin_return_address(0);
    if (self == [NSBundle mainBundle] && DYPlusCallerIsHostApp(ra)) {
        return kTargetBundleID;
    }
    return gOrigBundleIdentifier ? gOrigBundleIdentifier(self, _cmd) : nil;
}

static id DYPlus_objectForInfoDictionaryKey(id self, SEL _cmd, NSString *key) {
    void *ra = __builtin_return_address(0);
    if (self == [NSBundle mainBundle] && [key isEqualToString:@"CFBundleIdentifier"] && DYPlusCallerIsHostApp(ra)) {
        return kTargetBundleID;
    }
    return gOrigObjectForInfoKey ? gOrigObjectForInfoKey(self, _cmd, key) : nil;
}

static id DYPlus_infoDictionary(id self, SEL _cmd) {
    NSDictionary *orig = gOrigInfoDictionary ? gOrigInfoDictionary(self, _cmd) : nil;
    void *ra = __builtin_return_address(0);
    if (orig && self == [NSBundle mainBundle] && DYPlusCallerIsHostApp(ra)) {
        NSMutableDictionary *copy = [orig mutableCopy];
        copy[@"CFBundleIdentifier"] = kTargetBundleID;
        return copy;
    }
    return orig;
}

static id DYPlus_fixedAwemeBundleID(__unused id self, __unused SEL _cmd) {
    return kTargetBundleID;
}

#pragma mark - Mac Cellular / Reachability Hooks

static BOOL DYPlus_returnNO(__unused id self, __unused SEL _cmd) {
    return NO;
}

static id DYPlus_returnEmptyArray(__unused id self, __unused SEL _cmd) {
    return @[];
}

static id DYPlus_returnEmptyString(__unused id self, __unused SEL _cmd) {
    return @"";
}

typedef void (*DYPlusSetBoolIMP)(id, SEL, BOOL);
typedef void (*DYPlusSetObjIMP)(id, SEL, id);
typedef BOOL (*DYPlusEnableBizHttpDnsIMP)(id, SEL, BOOL, id, id, id, BOOL, id);

static DYPlusSetBoolIMP gOrigSetEnableQuic = NULL;
static DYPlusSetObjIMP gOrigSetQuicHints = NULL;
static DYPlusSetBoolIMP gOrigSetScIpv6Detect = NULL;
static DYPlusSetObjIMP gOrigSetDomainHttpDns = NULL;
static DYPlusSetBoolIMP gOrigClassSetHttpDnsEnabled = NULL;
static DYPlusSetBoolIMP gOrigChrSetHttpDNSEnabled = NULL;
static DYPlusEnableBizHttpDnsIMP gOrigChrEnableBizHttpDns = NULL;
static DYPlusSetObjIMP gOrigChrSetPublicIPv6List = NULL;
static DYPlusSetBoolIMP gOrigBDWebSetQuicEnabled = NULL;

static void DYPlus_setEnableQuic(id self, SEL _cmd, __unused BOOL enabled) {
    if (gOrigSetEnableQuic) gOrigSetEnableQuic(self, _cmd, NO);
}

static void DYPlus_setQuicHints(id self, SEL _cmd, __unused id hints) {
    if (gOrigSetQuicHints) gOrigSetQuicHints(self, _cmd, @[]);
}

static void DYPlus_setScIpv6Detect(id self, SEL _cmd, __unused BOOL enabled) {
    if (gOrigSetScIpv6Detect) gOrigSetScIpv6Detect(self, _cmd, NO);
}

static void DYPlus_setDomainHttpDns(id self, SEL _cmd, __unused id domain) {
    if (gOrigSetDomainHttpDns) gOrigSetDomainHttpDns(self, _cmd, @"");
}

static void DYPlus_classSetHttpDnsEnabled(id self, SEL _cmd, __unused BOOL enabled) {
    if (gOrigClassSetHttpDnsEnabled) gOrigClassSetHttpDnsEnabled(self, _cmd, NO);
}

static void DYPlus_chrSetHttpDNSEnabled(id self, SEL _cmd, __unused BOOL enabled) {
    if (gOrigChrSetHttpDNSEnabled) gOrigChrSetHttpDNSEnabled(self, _cmd, NO);
}

static BOOL DYPlus_chrEnableBizHttpDns(id self, SEL _cmd, __unused BOOL enable, id domain, id authId, id authKey, BOOL tempKey, id tempTs) {
    if (gOrigChrEnableBizHttpDns) {
        return gOrigChrEnableBizHttpDns(self, _cmd, NO, domain, authId, authKey, tempKey, tempTs);
    }
    return NO;
}

static void DYPlus_chrSetPublicIPv6List(id self, SEL _cmd, __unused id list) {
    if (gOrigChrSetPublicIPv6List) gOrigChrSetPublicIPv6List(self, _cmd, @[]);
}

static void DYPlus_bdWebSetQuicEnabled(id self, SEL _cmd, __unused BOOL enabled) {
    if (gOrigBDWebSetQuicEnabled) gOrigBDWebSetQuicEnabled(self, _cmd, NO);
}

static CTCellularDataRestrictedState (*gOrigRestrictedState)(id, SEL) = NULL;
static CTCellularDataRestrictedState DYPlus_restrictedState(id self, SEL _cmd) {
    CTCellularDataRestrictedState st = gOrigRestrictedState ? gOrigRestrictedState(self, _cmd) : kCTCellularDataRestrictedStateUnknown;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        DYPlusMacLog(@"CTCellularData orig restrictedState=%lu (mac=%d)", (unsigned long)st, DYPlusIsRunningOnMac());
    });
    if (DYPlusIsRunningOnMac()) {
        return kCTCellularDataNotRestricted;
    }
    return st;
}

static NSInteger (*gOrigTTNetAuthStatus)(id, SEL) = NULL;
static NSInteger DYPlus_ttNetAuthStatus(id self, SEL _cmd) {
    NSInteger st = gOrigTTNetAuthStatus ? gOrigTTNetAuthStatus(self, _cmd) : 0;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        DYPlusMacLog(@"TTReachability orig currentNetworkAuthorizationStatus=%ld", (long)st);
    });
    if (DYPlusIsRunningOnMac() && st == 1) {
        return 2; // Restricted -> NotRestricted on Apple Silicon Mac
    }
    return st;
}

#pragma mark - Live Feed & Network Diagnostics

static void (*gOrigInitialFetchCompletion)(id, SEL, id, id) = NULL;
static void DYPlus_initialFetchCompletion(id self, SEL _cmd, id list, NSError *error) {
    NSUInteger count = [list respondsToSelector:@selector(count)] ? [list count] : 0;
    DYPlusMacLog(@"AWEFeedTableViewController initialFetchCompletion listCount=%lu error=%@", (unsigned long)count, error ?: @"nil");
    if (gOrigInitialFetchCompletion) {
        gOrigInitialFetchCompletion(self, _cmd, list, error);
    }
}

static void (*gOrigRefreshCompletion)(id, SEL, id, id, BOOL) = NULL;
static void DYPlus_refreshCompletion(id self, SEL _cmd, id list, NSError *error, BOOL anim) {
    NSUInteger count = [list respondsToSelector:@selector(count)] ? [list count] : 0;
    DYPlusMacLog(@"AWEFeedTableViewController refreshCompletion listCount=%lu error=%@ anim=%d", (unsigned long)count, error ?: @"nil", anim);
    if (gOrigRefreshCompletion) {
        gOrigRefreshCompletion(self, _cmd, list, error, anim);
    }
}

static void (*gOrigShowBadNet)(id, SEL) = NULL;
static void DYPlus_showBadNet(id self, SEL _cmd) {
    Class ttReach = objc_lookUpClass("TTReachability");
    BOOL connected = (ttReach && [ttReach respondsToSelector:@selector(isNetworkConnected)])
        ? ((BOOL (*)(Class, SEL))objc_msgSend)(ttReach, @selector(isNetworkConnected))
        : NO;
    id reach = (ttReach && [ttReach respondsToSelector:@selector(reachabilityForInternetConnection)])
        ? ((id (*)(Class, SEL))objc_msgSend)(ttReach, @selector(reachabilityForInternetConnection))
        : nil;
    NSInteger rStatus = (reach && [reach respondsToSelector:@selector(currentReachabilityStatus)])
        ? ((NSInteger (*)(id, SEL))objc_msgSend)(reach, @selector(currentReachabilityStatus))
        : -1;
    NSInteger aStatus = (reach && [reach respondsToSelector:@selector(currentNetworkAuthorizationStatus)])
        ? ((NSInteger (*)(id, SEL))objc_msgSend)(reach, @selector(currentNetworkAuthorizationStatus))
        : -1;
    DYPlusMacLog(@"AWEFeedTableViewController _showBadNetworkingState connected=%d reachStatus=%ld authStatus=%ld", connected, (long)rStatus, (long)aStatus);
    if (gOrigShowBadNet) {
        gOrigShowBadNet(self, _cmd);
    }
}

static void (*gOrigHotListTrack)(id, SEL, id, id) = NULL;
static void DYPlus_hotListTrack(id self, SEL _cmd, id model, NSError *error) {
    NSInteger awemeCount = -1;
    if (model && [model respondsToSelector:sel_registerName("awemeList")]) {
        id arr = ((id (*)(id, SEL))objc_msgSend)(model, sel_registerName("awemeList"));
        if ([arr respondsToSelector:@selector(count)]) {
            awemeCount = (NSInteger)[arr count];
        }
    }
    DYPlusMacLog(@"AWEHotListDataController trackWithModel=%@ awemeCount=%ld error=%@",
                 NSStringFromClass([model class]) ?: @"nil", (long)awemeCount, error ?: @"nil");
    if (gOrigHotListTrack) {
        gOrigHotListTrack(self, _cmd, model, error);
    }
}

static NSString *DYPlusDescribeTopUI(void) {
    NSMutableArray<NSString *> *chain = [NSMutableArray array];
    UIApplication *app = [UIApplication sharedApplication];
    for (UIScene *scene in app.connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        UIWindowScene *ws = (UIWindowScene *)scene;
        for (UIWindow *win in ws.windows) {
            if (win.hidden || win.alpha <= 0.01) continue;
            UIViewController *vc = win.rootViewController;
            NSMutableArray<NSString *> *parts = [NSMutableArray array];
            int guard = 0;
            while (vc && guard++ < 12) {
                [parts addObject:NSStringFromClass([vc class]) ?: @"?"];
                if (vc.presentedViewController) {
                    vc = vc.presentedViewController;
                } else if ([vc isKindOfClass:[UITabBarController class]]) {
                    vc = [(UITabBarController *)vc selectedViewController];
                } else if ([vc isKindOfClass:[UINavigationController class]]) {
                    vc = [(UINavigationController *)vc topViewController];
                } else {
                    break;
                }
            }
            if (parts.count > 0) {
                [chain addObject:[parts componentsJoinedByString:@" -> "]];
            }
        }
    }
    return chain.count > 0 ? [chain componentsJoinedByString:@" | "] : @"<no-windows>";
}

static UIWindow *DYPlusFindKeyWindow(void) {
    UIWindow *fallback = nil;
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        UIWindowScene *ws = (UIWindowScene *)scene;
        for (UIWindow *w in ws.windows) {
            if (w.hidden || w.alpha <= 0.01) continue;
            if (w.isKeyWindow) return w;
            if (!fallback) fallback = w;
        }
    }
    return fallback;
}

static void DYPlusCaptureWindowPNG(NSString *filename) {
    UIWindow *win = DYPlusFindKeyWindow();
    NSString *dir = DYPlusLogsDirectory();
    if (!win || CGRectIsEmpty(win.bounds) || !dir) {
        DYPlusVerifyLog(@"[UI] Capture FAILED %@ (win=%@)", filename, win);
        return;
    }
    [win layoutIfNeeded];
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
    fmt.scale = 1.0;
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:win.bounds.size format:fmt];
    UIImage *img = [renderer imageWithActions:^(__unused UIGraphicsImageRendererContext *ctx) {
        [win drawViewHierarchyInRect:win.bounds afterScreenUpdates:YES];
    }];
    NSData *png = UIImagePNGRepresentation(img);
    NSString *outPath = [dir stringByAppendingPathComponent:filename];
    BOOL ok = png && [png writeToFile:outPath atomically:YES];
    DYPlusVerifyLog(@"[UI] Captured %@ (%lux%lu, %lu bytes, ok=%d)",
                    filename, (unsigned long)img.size.width, (unsigned long)img.size.height,
                    (unsigned long)png.length, ok);
}

static void DYPlusCollectViewsOfClass(UIView *root, Class cls, NSMutableArray<UIView *> *out) {
    if (!root || !cls) return;
    if ([root isKindOfClass:cls]) [out addObject:root];
    for (UIView *sub in root.subviews) {
        DYPlusCollectViewsOfClass(sub, cls, out);
    }
}

static void DYPlusLogFeedGeometry(NSString *phase) {
    UIWindow *win = DYPlusFindKeyWindow();
    if (!win) {
        DYPlusVerifyLog(@"[UI:%@] no window", phase);
        return;
    }
    NSMutableArray<UIView *> *tabs = [NSMutableArray array];
    NSMutableArray<UIView *> *sliders = [NSMutableArray array];
    NSMutableArray<UIView *> *stacks = [NSMutableArray array];
    NSMutableArray<UIView *> *feeds = [NSMutableArray array];
    NSMutableArray<UIView *> *metals = [NSMutableArray array];
    DYPlusCollectViewsOfClass(win, objc_lookUpClass("AWENormalModeTabBar"), tabs);
    DYPlusCollectViewsOfClass(win, objc_lookUpClass("AWEFeedProgressSlider"), sliders);
    DYPlusCollectViewsOfClass(win, objc_lookUpClass("AWEElementStackView"), stacks);
    DYPlusCollectViewsOfClass(win, objc_lookUpClass("AWEFeedTableView"), feeds);
    DYPlusCollectViewsOfClass(win, objc_lookUpClass("TTMetalView"), metals);

    UIView *tab = tabs.firstObject;
    UITableView *feed = (UITableView *)feeds.firstObject;
    UIView *skinView = ([tab respondsToSelector:@selector(skinContainerView)]) ? [tab valueForKey:@"skinContainerView"] : nil;
    CGRect tabRect = tab ? [tab convertRect:tab.bounds toView:win] : CGRectZero;
    CGRect feedRect = feed ? [feed convertRect:feed.bounds toView:win] : CGRectZero;

    NSMutableArray<NSString *> *visSliders = [NSMutableArray array];
    for (UIView *sl in sliders) {
        CGRect sr = [sl convertRect:sl.bounds toView:win];
        if (!sl.hidden && sl.alpha > 0.01 && !CGRectIsEmpty(CGRectIntersection(sr, win.bounds))) {
            [visSliders addObject:[NSString stringWithFormat:@"%@(super=%@)",
                                   NSStringFromCGRect(sr), NSStringFromClass(sl.superview.class)]];
        }
    }
    UIView *activeMetal = nil;
    for (UIView *mv in metals) {
        CGRect mr = [mv convertRect:mv.bounds toView:win];
        if (!mv.hidden && mv.alpha > 0.01 && !CGRectIsEmpty(CGRectIntersection(mr, win.bounds))) {
            activeMetal = mv;
            break;
        }
    }
    CGRect metalRect = activeMetal ? [activeMetal convertRect:activeMetal.bounds toView:win] : CGRectZero;
    DYPlusVerifyLog(@"[UI:%@] win=%@ feed=%@(rowH=%.1f) metal=%@ tab=%@(hidden=%d skinHidden=%d bg=%@) sliders=%@ stackCount=%lu",
                    phase, NSStringFromCGRect(win.bounds),
                    NSStringFromCGRect(feedRect), feed ? feed.rowHeight : 0.0,
                    NSStringFromCGRect(metalRect),
                    NSStringFromCGRect(tabRect), tab ? tab.hidden : -1, skinView ? skinView.hidden : -1,
                    tab.backgroundColor, [visSliders componentsJoinedByString:@";"],
                    (unsigned long)stacks.count);
    for (NSUInteger i = 0; i < stacks.count && i < 6; i++) {
        UIView *st = stacks[i];
        if (st.hidden || st.alpha <= 0.01) continue;
        CGRect r = [st convertRect:st.bounds toView:win];
        if (!CGRectIsEmpty(CGRectIntersection(r, win.bounds))) {
            DYPlusVerifyLog(@"[UI:%@]   stack[%lu] rect=%@ alpha=%.2f", phase, (unsigned long)i, NSStringFromCGRect(r), st.alpha);
        }
    }
}

static void DYPlusVerifyCheckIMP(NSString *label, const char *clsName, SEL sel, BOOL isClassMethod) {
    Class cls = objc_getClass(clsName);
    if (!cls) {
        DYPlusVerifyLog(@"[IMP] FAIL %@ -> class missing (%s)", label, clsName);
        return;
    }
    Method m = isClassMethod ? class_getClassMethod(cls, sel) : class_getInstanceMethod(cls, sel);
    if (!m) {
        DYPlusVerifyLog(@"[IMP] FAIL %@ -> method missing (%s %c%s)", label, clsName, isClassMethod ? '+' : '-', sel_getName(sel));
        return;
    }
    IMP imp = method_getImplementation(m);
    const void *stripped = (const void *)imp;
#if __has_feature(ptrauth_calls)
    stripped = ptrauth_strip(stripped, ptrauth_key_function_pointer);
#endif
    Dl_info info;
    const char *fname = (dladdr(stripped, &info) != 0 && info.dli_fname) ? info.dli_fname : "<unknown>";
    const char *base = strrchr(fname, '/');
    base = base ? (base + 1) : fname;
    BOOL ok = (strcmp(base, "DYPlus.dylib") == 0);
    DYPlusVerifyLog(@"[IMP] %@ %@ -> %s (%s)", ok ? @"PASS" : @"FAIL", label, base, method_getTypeEncoding(m) ?: "");
}

static void DYPlusExtractText(UIView *view, NSMutableArray<NSString *> *out, int depth) {
    if (!view || depth > 24 || view.hidden || view.alpha < 0.01) return;
    if ([view isKindOfClass:[UILabel class]]) {
        NSString *t = [(UILabel *)view text];
        if (t.length > 0) [out addObject:t];
    } else if ([view isKindOfClass:[UITextView class]]) {
        NSString *t = [(UITextView *)view text];
        if (t.length > 0) [out addObject:t];
    }
    for (UIView *sub in view.subviews) {
        DYPlusExtractText(sub, out, depth + 1);
    }
}

static UIViewController *DYPlusActivePresenter(void) {
    UIWindow *win = DYPlusFindKeyWindow();
    UIViewController *vc = win.rootViewController;
    while (vc.presentedViewController && !vc.presentedViewController.isBeingDismissed) {
        vc = vc.presentedViewController;
    }
    return vc;
}

static void DYPlusRunFullVerificationSuite(void) {
    DYPlusVerifyLog(@"=== VERIFY_SUITE_START ===");

    // 1. Live IMP Ownership Audit across DYPlus hooks
    DYPlusVerifyCheckIMP(@"IMMenu 7-arg", "AWEIMCustomMenuComponent",
                         sel_registerName("msg_showMenuForBubbleFrameInScreen:tapLocationInScreen:menuItemList:menuPanelOptions:moreEmoticon:onCell:extra:"), NO);
    DYPlusVerifyCheckIMP(@"IMMenu 8-arg", "AWEIMCustomMenuComponent",
                         sel_registerName("msg_showMenuForBubbleFrameInScreen:highLocationInScreen:lowLocationInScreen:tryHighLocationFirst:menuItemList:menuPanelOptions:onCell:extra:"), NO);
    DYPlusVerifyCheckIMP(@"Speed lockedChanged", "AWEPlayInteractionSpeedController",
                         sel_registerName("handleLongPressLockedDoubleSpeedChanged:gesture:"), NO);
    DYPlusVerifyCheckIMP(@"Speed lockedEnded", "AWEPlayInteractionSpeedController",
                         sel_registerName("handleLongPressLockedDoubleSpeedEnded:gesture:"), NO);
    DYPlusVerifyCheckIMP(@"Speed controlDidChange", "AWEPlayInteractionSpeedController",
                         sel_registerName("longPressSpeedControlDidChangeSpeed:"), NO);
    DYPlusVerifyCheckIMP(@"CommentHdr General", "AWECommentCommerceSwiftImpl.CommentHeaderGeneralView", @selector(layoutSubviews), NO);
    DYPlusVerifyCheckIMP(@"CommentHdr Goods", "AWECommentCommerceSwiftImpl.CommentHeaderGoodsView", @selector(layoutSubviews), NO);
    DYPlusVerifyCheckIMP(@"LPItem setElementList:", "AWECommentLongPressPanelItemModel", sel_registerName("setElementList:"), NO);
    DYPlusVerifyCheckIMP(@"CLP Forward elementShouldShow", "AWECommentIMSwiftImpl.CommentLongPressPanelForwardElement", sel_registerName("elementShouldShow"), NO);
    DYPlusVerifyCheckIMP(@"CLP Copy elementShouldShow", "AWECommentLongPressPanelSwiftImpl.CommentLongPressPanelCopyElement", sel_registerName("elementShouldShow"), NO);
    DYPlusVerifyCheckIMP(@"CLP Report elementShouldShow", "AWECommentLongPressPanelSwiftImpl.CommentLongPressPanelReportElement", sel_registerName("elementShouldShow"), NO);
    DYPlusVerifyCheckIMP(@"CLP VideoReply elementShouldShow", "AWECommentStudioSwiftImpl.CommentLongPressPanelVideoReplyElement", sel_registerName("elementShouldShow"), NO);
    DYPlusVerifyCheckIMP(@"CLP PicSearch elementShouldShow", "AWECommentSearchSwiftImpl.CommentLongPressPanelPictureSearchElement", sel_registerName("elementShouldShow"), NO);
    DYPlusVerifyCheckIMP(@"CLP Search elementShouldShow", "AWECommentSearchSwiftImpl.CommentLongPressPanelSearchElement", sel_registerName("elementShouldShow"), NO);
    DYPlusVerifyCheckIMP(@"CLP SaveImage elementShouldShow", "AWECommentLongPressPanelSwiftImpl.CommentLongPressPanelSaveImageElement", sel_registerName("elementShouldShow"), NO);
    DYPlusVerifyCheckIMP(@"Progress setContainerHidden:", "AWEPlayInteractionProgressController", sel_registerName("setContainerHidden:"), NO);
    DYPlusVerifyCheckIMP(@"FeedCell configWithModel:", "AWEFeedViewCell", sel_registerName("configWithModel:"), NO);
    DYPlusVerifyCheckIMP(@"FeedCell configureWithModel:", "AWEFeedViewCell", sel_registerName("configureWithModel:"), NO);
    DYPlusVerifyCheckIMP(@"SearchUtil p_saveSearchHistoryWord", "AWESearchHistoryUtility",
                         sel_registerName("p_saveSearchHistoryWord:scene:historyKey:extraParams:"), YES);
    DYPlusVerifyCheckIMP(@"SearchUtil saveLocalHistory", "AWESearchHistoryUtility",
                         sel_registerName("saveLocalHistory:scene:historyWord:historyKey:extraParams:"), YES);
    DYPlusVerifyCheckIMP(@"SearchUtil saveCloudHistory", "AWESearchHistoryUtility",
                         sel_registerName("saveCloudHistory:historyKey:forException:extraParams:completion:"), YES);
    DYPlusVerifyCheckIMP(@"UserModel allFollowersCount", "AWEUserModel", @selector(allFollowersCount), NO);
    DYPlusVerifyCheckIMP(@"UserModel favoritedCount", "AWEUserModel", @selector(favoritedCount), NO);
    DYPlusVerifyCheckIMP(@"UserModel friendsCount", "AWEUserModel", @selector(friendsCount), NO);
    DYPlusVerifyCheckIMP(@"LivePlugin bottomOffset:", "AWELivePreStreamContainerPlugin", sel_registerName("bottomOffset:"), NO);
    DYPlusVerifyCheckIMP(@"SearchTip setHidden:", "AWEFeedRelatedSearchTipView", @selector(setHidden:), NO);
    DYPlusVerifyCheckIMP(@"SearchTip setAlpha:", "AWEFeedRelatedSearchTipView", @selector(setAlpha:), NO);
    DYPlusVerifyCheckIMP(@"GoodsCard viewDidAppear:", "AWEECFeedGoodsCardViewController", @selector(viewDidAppear:), NO);
    DYPlusVerifyCheckIMP(@"MallCard viewDidAppear:", "AWEFeedNearbyMallCardViewController", @selector(viewDidAppear:), NO);
    DYPlusVerifyCheckIMP(@"ShopCard viewDidAppear:", "AWEFeedNearbyShopCardViewController", @selector(viewDidAppear:), NO);
    DYPlusVerifyCheckIMP(@"VideoModel playURL", "AWEVideoModel", sel_registerName("playURL"), NO);
    DYPlusVerifyCheckIMP(@"VideoModel bitrateModels", "AWEVideoModel", sel_registerName("bitrateModels"), NO);

    // Resolve exported DYPlus helpers
    void (*fnInvalidate)(void) = (void (*)(void))dlsym(RTLD_DEFAULT, "DYPlusConfigCacheInvalidate");
    void (*fnUILogEvent)(NSString *, NSDictionary *) = (void (*)(NSString *, NSDictionary *))dlsym(RTLD_DEFAULT, "DYPlusUILogEvent");
    void (*fnPresentSettings)(UIViewController *) = (void (*)(UIViewController *))dlsym(RTLD_DEFAULT, "DYPlusPresentSettings");
    DYPlusVerifyLog(@"[SYM] Invalidate=%d UILogEvent=%d PresentSettings=%d", fnInvalidate != NULL, fnUILogEvent != NULL, fnPresentSettings != NULL);

    // 2A. Functional: LivePhoto Batch Cancel Single-Shot Test
    Class mgrCls = objc_lookUpClass("DYPlusManager");
    __block NSInteger lpCompletions = 0;
    NSArray *fakeLP = @[
        @{@"imageURL": @"https://127.0.0.1:1/a.heic", @"videoURL": @"https://127.0.0.1:1/a.mp4"},
        @{@"imageURL": @"https://127.0.0.1:1/b.heic", @"videoURL": @"https://127.0.0.1:1/b.mp4"},
    ];
    void (^lpComp)(NSInteger, NSInteger) = ^(NSInteger okCnt, NSInteger totCnt) {
        lpCompletions++;
        DYPlusVerifyLog(@"[FUNC] LivePhotoBatch completion #%ld (ok=%ld total=%ld)", (long)lpCompletions, (long)okCnt, (long)totCnt);
    };
    SEL lpSel = sel_registerName("downloadAllLivePhotosWithProgress:progress:completion:");
    if (mgrCls && [mgrCls respondsToSelector:lpSel]) {
        ((void (*)(Class, SEL, id, id, id))objc_msgSend)(mgrCls, lpSel, fakeLP, nil, lpComp);
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            SEL cancelSel = sel_registerName("cancelAllDownloads");
            if ([mgrCls respondsToSelector:cancelSel]) {
                ((void (*)(Class, SEL))objc_msgSend)(mgrCls, cancelSel);
                ((void (*)(Class, SEL))objc_msgSend)(mgrCls, cancelSel);
            }
        });
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            DYPlusVerifyLog(@"[FUNC] %@ LivePhotoCancelSingleShot count=%ld", lpCompletions == 1 ? @"PASS" : @"FAIL", (long)lpCompletions);
        });
    } else {
        DYPlusVerifyLog(@"[FUNC] FAIL LivePhotoBatch selector missing");
    }

    // 2B. Functional: Comment Long-Press Filter + elementShouldShow
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    id origCopyHide = [ud objectForKey:@"DYYYHideCommentLongPressCopy"];
    @try {
        [ud setBool:YES forKey:@"DYYYHideCommentLongPressCopy"];
        Class copyCls = objc_getClass("AWECommentLongPressPanelSwiftImpl.CommentLongPressPanelCopyElement");
        Class itemCls = objc_lookUpClass("AWECommentLongPressPanelItemModel");
        id dummyCopy = copyCls ? class_createInstance(copyCls, 0) : nil;
        id itemModel = itemCls ? [[itemCls alloc] init] : nil;
        BOOL filterListOK = NO;
        BOOL shouldShowOK = NO;
        if (dummyCopy && itemModel) {
            ((void (*)(id, SEL, id))objc_msgSend)(itemModel, sel_registerName("setElementList:"), @[ dummyCopy ]);
            NSArray *afterList = ((id (*)(id, SEL))objc_msgSend)(itemModel, sel_registerName("elementList"));
            filterListOK = (afterList.count == 0);
            BOOL shown = ((BOOL (*)(id, SEL))objc_msgSend)(dummyCopy, sel_registerName("elementShouldShow"));
            shouldShowOK = (shown == NO);
        }
        DYPlusVerifyLog(@"[FUNC] %@ CommentLongPress413 filterListOK=%d shouldShowNO=%d",
                        (filterListOK && shouldShowOK) ? @"PASS" : @"FAIL", filterListOK, shouldShowOK);
    } @catch (NSException *ex) {
        DYPlusVerifyLog(@"[FUNC] FAIL CommentLongPress413 exception=%@", ex);
    } @finally {
        if (origCopyHide) [ud setObject:origCopyHide forKey:@"DYYYHideCommentLongPressCopy"];
        else [ud removeObjectForKey:@"DYYYHideCommentLongPressCopy"];
    }

    // 2C. Functional: Incognito Search History Utility
    id origIncognito = [ud objectForKey:@"DYYYEnableIncognitoMode"];
    @try {
        [ud setBool:YES forKey:@"DYYYEnableIncognitoMode"];
        if (fnInvalidate) fnInvalidate();
        Class searchUtil = objc_lookUpClass("AWESearchHistoryUtility");
        SEL pSave = sel_registerName("p_saveSearchHistoryWord:scene:historyKey:extraParams:");
        BOOL saved = YES;
        if (searchUtil && [searchUtil respondsToSelector:pSave]) {
            saved = ((BOOL (*)(Class, SEL, id, id, id, id))objc_msgSend)(searchUtil, pSave, @"dyplus_probe", @"verify", @"verify", @{});
        }
        DYPlusVerifyLog(@"[FUNC] %@ IncognitoSearchHistory blocked=%d", (!saved) ? @"PASS" : @"FAIL", !saved);
    } @catch (NSException *ex) {
        DYPlusVerifyLog(@"[FUNC] FAIL IncognitoSearchHistory exception=%@", ex);
    } @finally {
        if (origIncognito) [ud setObject:origIncognito forKey:@"DYYYEnableIncognitoMode"];
        else [ud removeObjectForKey:@"DYYYEnableIncognitoMode"];
        if (fnInvalidate) fnInvalidate();
    }

    // 2D. Functional: UILog NaN/Inf safety
    @try {
        if (fnUILogEvent) {
            fnUILogEvent(@"verify_nan_inf", @{@"nan": @(NAN), @"inf": @(INFINITY), @"ok": @42});
        }
        DYPlusVerifyLog(@"[FUNC] PASS UILogNaNInf no exception");
    } @catch (NSException *ex) {
        DYPlusVerifyLog(@"[FUNC] FAIL UILogNaNInf exception=%@", ex);
    }

    // 2E. Functional: CityManager & FilterSettingsView
    @try {
        Class cityCls = objc_lookUpClass("DYPlusCityManager");
        id cityMgr = cityCls ? ((id (*)(Class, SEL))objc_msgSend)(cityCls, @selector(sharedInstance)) : nil;
        NSString *cityName = cityMgr ? ((id (*)(id, SEL, id))objc_msgSend)(cityMgr, sel_registerName("getCityNameWithCode:"), @"110100") : nil;
        NSString *randAddr = cityMgr ? ((id (*)(id, SEL, id))objc_msgSend)(cityMgr, sel_registerName("generateRandomFourLevelAddressForCityCode:"), @"110100") : nil;
        Class filterCls = objc_lookUpClass("DYPlusFilterSettingsView");
        BOOL filterResp = [filterCls instancesRespondToSelector:sel_registerName("showWithConfirmBlock:cancelBlock:")];
        BOOL cityOK = cityName.length > 0 && randAddr.length > 0;
        DYPlusVerifyLog(@"[FUNC] %@ CityManager(city=%@, addr=%@) FilterDialogMethod=%d",
                        (cityOK && filterResp) ? @"PASS" : @"FAIL", cityName, randAddr, filterResp);
    } @catch (NSException *ex) {
        DYPlusVerifyLog(@"[FUNC] FAIL CityManager exception=%@", ex);
    }

    // 2F. Functional: Standalone HideVideoProgress (DYYYHideVideoProgress without DYYYisShowScheduleDisplay)
    id origHideProg = [ud objectForKey:@"DYYYHideVideoProgress"];
    id origShowSched = [ud objectForKey:@"DYYYisShowScheduleDisplay"];
    id origSchedStyle = [ud objectForKey:@"DYYYScheduleStyle"];
    @try {
        Class sliderCls = objc_lookUpClass("AWEFeedProgressSlider");
        if (sliderCls) {
            UIView *host = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, 40)];
            UIView *slider = [[sliderCls alloc] initWithFrame:CGRectMake(14, 18, 292, 10)];
            [host addSubview:slider];

            [ud setBool:YES forKey:@"DYYYHideVideoProgress"];
            [ud setBool:NO forKey:@"DYYYisShowScheduleDisplay"];
            if (fnInvalidate) fnInvalidate();
            slider.alpha = 1.0;
            BOOL hiddenOK = (slider.alpha < 0.01);

            [ud setBool:NO forKey:@"DYYYHideVideoProgress"];
            if (fnInvalidate) fnInvalidate();
            slider.alpha = 1.0;
            BOOL restoredOK = (slider.alpha > 0.99);

            DYPlusVerifyLog(@"[FUNC] %@ HideVideoProgressStandalone hiddenOK=%d restoredOK=%d",
                            (hiddenOK && restoredOK) ? @"PASS" : @"FAIL", hiddenOK, restoredOK);

            // 2G. Functional: Schedule Display caches timestamps (no 00:00 flash on layout) & cleans up
            [ud setBool:YES forKey:@"DYYYisShowScheduleDisplay"];
            [ud removeObjectForKey:@"DYYYScheduleStyle"];
            if (fnInvalidate) fnInvalidate();
            SEL updateSel = sel_registerName("dyplus_updateScheduleLabelsWithCurrentTime:totalDuration:");
            ((void (*)(id, SEL, CGFloat, CGFloat))objc_msgSend)(slider, updateSel, 42.0, 120.0);
            UILabel *leftLbl = (UILabel *)[host viewWithTag:10001];
            UILabel *rightLbl = (UILabel *)[host viewWithTag:10002];
            BOOL initialOK = ([leftLbl.text isEqualToString:@"00:42"] && [rightLbl.text isEqualToString:@"02:00"]);

            ((void (*)(id, SEL, CGFloat, CGFloat))objc_msgSend)(slider, updateSel, 0.0, 0.0);
            BOOL noFlashOK = ([leftLbl.text isEqualToString:@"00:42"] && [rightLbl.text isEqualToString:@"02:00"]);

            [ud setBool:NO forKey:@"DYYYisShowScheduleDisplay"];
            if (fnInvalidate) fnInvalidate();
            ((void (*)(id, SEL, CGFloat, CGFloat))objc_msgSend)(slider, updateSel, 0.0, 0.0);
            BOOL cleanupOK = ([host viewWithTag:10001] == nil && [host viewWithTag:10002] == nil);

            DYPlusVerifyLog(@"[FUNC] %@ ScheduleDisplayNoZeroFlash initialOK=%d noFlashOK=%d cleanupOK=%d",
                            (initialOK && noFlashOK && cleanupOK) ? @"PASS" : @"FAIL", initialOK, noFlashOK, cleanupOK);
        } else {
            DYPlusVerifyLog(@"[FUNC] FAIL HideVideoProgressStandalone AWEFeedProgressSlider missing");
        }
    } @catch (NSException *ex) {
        DYPlusVerifyLog(@"[FUNC] FAIL ProgressChecks exception=%@", ex);
    } @finally {
        if (origHideProg) [ud setObject:origHideProg forKey:@"DYYYHideVideoProgress"];
        else [ud removeObjectForKey:@"DYYYHideVideoProgress"];
        if (origShowSched) [ud setObject:origShowSched forKey:@"DYYYisShowScheduleDisplay"];
        else [ud removeObjectForKey:@"DYYYisShowScheduleDisplay"];
        if (origSchedStyle) [ud setObject:origSchedStyle forKey:@"DYYYScheduleStyle"];
        else [ud removeObjectForKey:@"DYYYScheduleStyle"];
        if (fnInvalidate) fnInvalidate();
    }

    // 2H. Functional: GroupLiving=@NO must not block AWEIMCellLiveStatusContainerView -p_initUI
    id origGroupLiving = [ud objectForKey:@"DYYYGroupLiving"];
    @try {
        Class imLiveCls = objc_lookUpClass("AWEIMCellLiveStatusContainerView");
        SEL pInitSel = sel_registerName("p_initUI");
        if (imLiveCls && [imLiveCls instancesRespondToSelector:pInitSel]) {
            [ud setBool:NO forKey:@"DYYYGroupLiving"];
            if (fnInvalidate) fnInvalidate();
            UIView *vFalse = [[imLiveCls alloc] initWithFrame:CGRectMake(0, 0, 120, 40)];
            NSUInteger countFalseInit = vFalse.subviews.count;
            if (countFalseInit == 0) {
                ((void (*)(id, SEL))objc_msgSend)(vFalse, pInitSel);
                countFalseInit = vFalse.subviews.count;
            }

            [ud setBool:YES forKey:@"DYYYGroupLiving"];
            if (fnInvalidate) fnInvalidate();
            UIView *vTrue = [[imLiveCls alloc] initWithFrame:CGRectMake(0, 0, 120, 40)];
            NSUInteger countTrueInit = vTrue.subviews.count;
            if (countTrueInit == 0) {
                ((void (*)(id, SEL))objc_msgSend)(vTrue, pInitSel);
                countTrueInit = vTrue.subviews.count;
            }
            BOOL groupOK = (countFalseInit > countTrueInit);
            DYPlusVerifyLog(@"[FUNC] %@ GroupLivingFalseDoesNotBlock subviewsFalse=%lu subviewsTrue=%lu",
                            groupOK ? @"PASS" : @"FAIL", (unsigned long)countFalseInit, (unsigned long)countTrueInit);
        } else {
            DYPlusVerifyLog(@"[FUNC] FAIL GroupLivingFalseDoesNotBlock AWEIMCellLiveStatusContainerView missing");
        }
    } @catch (NSException *ex) {
        DYPlusVerifyLog(@"[FUNC] FAIL GroupLivingFalseDoesNotBlock exception=%@", ex);
    } @finally {
        if (origGroupLiving) [ud setObject:origGroupLiving forKey:@"DYYYGroupLiving"];
        else [ud removeObjectForKey:@"DYYYGroupLiving"];
        if (fnInvalidate) fnInvalidate();
    }

    // 2I. Functional: SkipLive preserves AWEAwemeModel transformers while contentFilter filters live models
    id origSkipLive = [ud objectForKey:@"DYYYisSkipLive"];
    @try {
        Class awemeCls = objc_lookUpClass("AWEAwemeModel");
        BOOL streamNotHooked = NO;
        BOOL subModelKeyNotHooked = NO;
        BOOL contentFilterOK = NO;
        if (awemeCls) {
            Method m1 = class_getClassMethod(awemeCls, sel_registerName("liveStreamURLJSONTransformer"));
            Method m2 = class_getClassMethod(awemeCls, sel_registerName("aweLiveRoom_subModelPropertyKey"));
            Dl_info i1, i2;
            const char *f1 = (m1 && dladdr((const void *)method_getImplementation(m1), &i1) && i1.dli_fname) ? i1.dli_fname : "";
            const char *f2 = (m2 && dladdr((const void *)method_getImplementation(m2), &i2) && i2.dli_fname) ? i2.dli_fname : "";
            streamNotHooked = (m1 != NULL && strstr(f1, "DYPlus.dylib") == NULL);
            subModelKeyNotHooked = (m2 != NULL && strstr(f2, "DYPlus.dylib") == NULL);

            [ud setBool:YES forKey:@"DYYYisSkipLive"];
            if (fnInvalidate) fnInvalidate();
            id m = [[awemeCls alloc] init];
            if ([m respondsToSelector:sel_registerName("setVideoFeedTag:")]) {
                ((void (*)(id, SEL, id))objc_msgSend)(m, sel_registerName("setVideoFeedTag:"), @"直播中");
                contentFilterOK = ((BOOL (*)(id, SEL))objc_msgSend)(m, sel_registerName("contentFilter"));
            }
        }
        DYPlusVerifyLog(@"[FUNC] %@ SkipLivePreservesModelTransformer streamNative=%d subKeyNative=%d filter=%d",
                        (streamNotHooked && subModelKeyNotHooked && contentFilterOK) ? @"PASS" : @"FAIL",
                        streamNotHooked, subModelKeyNotHooked, contentFilterOK);
    } @catch (NSException *ex) {
        DYPlusVerifyLog(@"[FUNC] FAIL SkipLivePreservesModelTransformer exception=%@", ex);
    } @finally {
        if (origSkipLive) [ud setObject:origSkipLive forKey:@"DYYYisSkipLive"];
        else [ud removeObjectForKey:@"DYYYisSkipLive"];
        if (fnInvalidate) fnInvalidate();
    }

    // 2J. Functional: Reorganized Settings Catalog (6 categories, 0 duplicate keys/titles, 0 dead keys)
    @try {
        Class providerCls = objc_lookUpClass("DYPlusSettingSectionProvider");
        NSArray<NSArray *> *catalog = providerCls ? ((id (*)(Class, SEL))objc_msgSend)(providerCls, sel_registerName("defaultSections")) : nil;
        NSMutableSet<NSString *> *seenKeys = [NSMutableSet set];
        NSMutableSet<NSString *> *seenTitles = [NSMutableSet set];
        BOOL dupKey = NO, dupTitle = NO, deadFound = NO;
        NSSet<NSString *> *deadSet = [NSSet setWithObjects:@"DYYYFilterFeedHDR", @"DYYYIPLabelVerticalOffset",
                                      @"DYYYHideHotContainer", @"DYYYHideGuideTipView", @"DYYYHideDiscoverFeedEntry",
                                      @"DYYYEnableNoiseFilter", nil];
        NSUInteger totalItems = 0;
        for (NSArray *section in catalog) {
            for (id item in section) {
                NSString *key = [item valueForKey:@"key"];
                NSString *title = [item valueForKey:@"title"];
                if (!key.length) continue;
                totalItems++;
                if ([seenKeys containsObject:key]) dupKey = YES;
                [seenKeys addObject:key];
                if (title.length) {
                    if ([seenTitles containsObject:title]) dupTitle = YES;
                    [seenTitles addObject:title];
                }
                if ([deadSet containsObject:key]) deadFound = YES;
            }
        }
        BOOL catOK = (catalog.count == 6 && totalItems > 200 && !dupKey && !dupTitle && !deadFound);
        DYPlusVerifyLog(@"[FUNC] %@ SettingsCatalogClean cats=%lu items=%lu dupKey=%d dupTitle=%d dead=%d",
                        catOK ? @"PASS" : @"FAIL", (unsigned long)catalog.count, (unsigned long)totalItems,
                        dupKey, dupTitle, deadFound);
    } @catch (NSException *ex) {
        DYPlusVerifyLog(@"[FUNC] FAIL SettingsCatalogClean exception=%@", ex);
    }

    // 2K. Functional: SwitchManager mutual exclusion, PIP key fix & DYYYSettingChanged broadcast
    id origRm = [ud objectForKey:@"DYYYEnabshijianjindu"];
    id origHd = [ud objectForKey:@"DYYYHideTimeProgress"];
    id origDbl = [ud objectForKey:@"DYYYEnableDoubleOpenAlertController"];
    id origPip = [ud objectForKey:@"DYYYEnablePipPlayer"];
    id origFsCheck = [ud objectForKey:@"DYYYisEnableFullScreen"];
    @try {
        Class swCls = objc_lookUpClass("DYPlusSwitchManager");
        Class itemCls = objc_lookUpClass("DYPlusSettingItem");
        id swMgr = swCls ? ((id (*)(Class, SEL))objc_msgSend)(swCls, sel_registerName("sharedManager")) : nil;
        UITableView *dummyTV = [[UITableView alloc] initWithFrame:CGRectMake(0, 0, 300, 300)];
        SEL itemSel = sel_registerName("itemWithTitle:key:type:");
        SEL toggleSel = sel_registerName("handleSwitchToggled:withItem:section:row:tableView:settingSections:");
        BOOL mutex1OK = NO, mutex2OK = NO, doublePipOK = NO, fsNotifyOK = NO;
        if (swMgr && itemCls && [swMgr respondsToSelector:toggleSel]) {
            id itemHd = ((id (*)(Class, SEL, id, id, NSInteger))objc_msgSend)(itemCls, itemSel, @"隐藏", @"DYYYHideTimeProgress", 0);
            id itemRm = ((id (*)(Class, SEL, id, id, NSInteger))objc_msgSend)(itemCls, itemSel, @"移除", @"DYYYEnabshijianjindu", 0);
            id itemDbl = ((id (*)(Class, SEL, id, id, NSInteger))objc_msgSend)(itemCls, itemSel, @"双击", @"DYYYEnableDoubleOpenAlertController", 0);
            id itemPip = ((id (*)(Class, SEL, id, id, NSInteger))objc_msgSend)(itemCls, itemSel, @"小窗", @"DYYYEnablePipPlayer", 0);
            id itemFs = ((id (*)(Class, SEL, id, id, NSInteger))objc_msgSend)(itemCls, itemSel, @"全屏", @"DYYYisEnableFullScreen", 0);
            NSArray *secs = @[ @[itemHd, itemRm, itemDbl, itemPip, itemFs] ];

            UISwitch *sw = [[UISwitch alloc] init];
            sw.on = YES;
            ((void (*)(id, SEL, id, id, NSInteger, NSInteger, id, id))objc_msgSend)(swMgr, toggleSel, sw, itemHd, 0, 0, dummyTV, secs);
            sw.on = YES;
            ((void (*)(id, SEL, id, id, NSInteger, NSInteger, id, id))objc_msgSend)(swMgr, toggleSel, sw, itemRm, 0, 1, dummyTV, secs);
            mutex1OK = ([ud boolForKey:@"DYYYEnabshijianjindu"] == YES && [ud boolForKey:@"DYYYHideTimeProgress"] == NO);

            sw.on = YES;
            ((void (*)(id, SEL, id, id, NSInteger, NSInteger, id, id))objc_msgSend)(swMgr, toggleSel, sw, itemHd, 0, 0, dummyTV, secs);
            mutex2OK = ([ud boolForKey:@"DYYYHideTimeProgress"] == YES && [ud boolForKey:@"DYYYEnabshijianjindu"] == NO);

            sw.on = YES;
            ((void (*)(id, SEL, id, id, NSInteger, NSInteger, id, id))objc_msgSend)(swMgr, toggleSel, sw, itemDbl, 0, 2, dummyTV, secs);
            doublePipOK = ([ud boolForKey:@"DYYYEnablePipPlayer"] == YES);

            __block BOOL sawFsNotify = NO;
            id obs = [[NSNotificationCenter defaultCenter] addObserverForName:@"DYYYSettingChanged" object:nil queue:nil usingBlock:^(NSNotification *n) {
                if ([n.userInfo[@"key"] isEqualToString:@"DYYYisEnableFullScreen"]) sawFsNotify = YES;
            }];
            sw.on = YES;
            ((void (*)(id, SEL, id, id, NSInteger, NSInteger, id, id))objc_msgSend)(swMgr, toggleSel, sw, itemFs, 0, 4, dummyTV, secs);
            [[NSNotificationCenter defaultCenter] removeObserver:obs];
            fsNotifyOK = sawFsNotify;
        }
        DYPlusVerifyLog(@"[FUNC] %@ SwitchManagerLogic mutex1=%d mutex2=%d doublePip=%d fsNotify=%d",
                        (mutex1OK && mutex2OK && doublePipOK && fsNotifyOK) ? @"PASS" : @"FAIL",
                        mutex1OK, mutex2OK, doublePipOK, fsNotifyOK);
    } @catch (NSException *ex) {
        DYPlusVerifyLog(@"[FUNC] FAIL SwitchManagerLogic exception=%@", ex);
    } @finally {
        if (origRm) [ud setObject:origRm forKey:@"DYYYEnabshijianjindu"]; else [ud removeObjectForKey:@"DYYYEnabshijianjindu"];
        if (origHd) [ud setObject:origHd forKey:@"DYYYHideTimeProgress"]; else [ud removeObjectForKey:@"DYYYHideTimeProgress"];
        if (origDbl) [ud setObject:origDbl forKey:@"DYYYEnableDoubleOpenAlertController"]; else [ud removeObjectForKey:@"DYYYEnableDoubleOpenAlertController"];
        if (origPip) [ud setObject:origPip forKey:@"DYYYEnablePipPlayer"]; else [ud removeObjectForKey:@"DYYYEnablePipPlayer"];
        if (origFsCheck) [ud setObject:origFsCheck forKey:@"DYYYisEnableFullScreen"]; else [ud removeObjectForKey:@"DYYYisEnableFullScreen"];
        if (fnInvalidate) fnInvalidate();
    }

    // 2L. Functional: Wired Switches Active (DYYYHideFeedTabJumpGuide & DYYYHideWords)
    id origJumpGuide = [ud objectForKey:@"DYYYHideFeedTabJumpGuide"];
    id origHideWords = [ud objectForKey:@"DYYYHideWords"];
    @try {
        Class jgCls = objc_lookUpClass("AWEFeedTabJumpGuideView");
        Class wordsCls = objc_lookUpClass("AWESearchAnchorListModel");
        BOOL jgOffOK = NO, jgOnOK = NO, wordsOK = NO;
        if (jgCls) {
            UIView *jgView = [[jgCls alloc] initWithFrame:CGRectMake(0, 0, 100, 40)];
            [ud setBool:NO forKey:@"DYYYHideFeedTabJumpGuide"];
            if (fnInvalidate) fnInvalidate();
            [jgView layoutSubviews];
            jgOffOK = (jgView.hidden == NO);

            [ud setBool:YES forKey:@"DYYYHideFeedTabJumpGuide"];
            if (fnInvalidate) fnInvalidate();
            [jgView layoutSubviews];
            jgOnOK = (jgView.hidden == YES);
        } else {
            jgOffOK = jgOnOK = YES;
        }
        if (wordsCls) {
            id wordsModel = [[wordsCls alloc] init];
            [ud setBool:YES forKey:@"DYYYHideWords"];
            if (fnInvalidate) fnInvalidate();
            wordsOK = ([wordsModel respondsToSelector:sel_registerName("hideWords")] &&
                       ((BOOL (*)(id, SEL))objc_msgSend)(wordsModel, sel_registerName("hideWords")) == YES);
        }
        DYPlusVerifyLog(@"[FUNC] %@ WiredSwitchesActive jumpOff=%d jumpOn=%d hideWords=%d",
                        (jgOffOK && jgOnOK && wordsOK) ? @"PASS" : @"FAIL", jgOffOK, jgOnOK, wordsOK);
    } @catch (NSException *ex) {
        DYPlusVerifyLog(@"[FUNC] FAIL WiredSwitchesActive exception=%@", ex);
    } @finally {
        if (origJumpGuide) [ud setObject:origJumpGuide forKey:@"DYYYHideFeedTabJumpGuide"]; else [ud removeObjectForKey:@"DYYYHideFeedTabJumpGuide"];
        if (origHideWords) [ud setObject:origHideWords forKey:@"DYYYHideWords"]; else [ud removeObjectForKey:@"DYYYHideWords"];
        if (fnInvalidate) fnInvalidate();
    }

    // 2M. Functional: DefaultQuality 4-tier AWEVideoModel/AWEVideoBSModel selection + fallback
    NSArray<NSString *> *qualityKeys = @[
        @"DYYYDefaultQuality",
        @"DYYYEnableVideoHighestQuality",
        @"DYYYDefaultQualityBest",
        @"DYYYDefaultQualityOriginal",
        @"DYYYDefaultQuality1080p",
        @"DYYYDefaultQuality720p"
    ];
    NSMutableDictionary<NSString *, id> *origQuality = [NSMutableDictionary dictionary];
    for (NSString *qk in qualityKeys) {
        id v = [ud objectForKey:qk];
        if (v) origQuality[qk] = v;
    }
    @try {
        Class prefsCls = objc_lookUpClass("DYPlusSettingsPreferences");
        Class vmCls = objc_lookUpClass("AWEVideoModel");
        Class bsCls = objc_lookUpClass("AWEVideoBSModel");
        Class urlCls = objc_lookUpClass("AWEURLModel");
        SEL setChoiceSel = sel_registerName("setChoiceValue:forKey:");
        SEL bmSel = sel_registerName("bitrateModels");
        SEL playSel = sel_registerName("playURL");

        id (^makeBS)(NSString *, NSInteger, NSInteger, NSString *) = ^id(NSString *gear, NSInteger qType, NSInteger bitrate, NSString *urlStr) {
            id u = [[urlCls alloc] init];
            [u setValue:@[urlStr] forKey:@"originURLList"];
            id bs = [[bsCls alloc] init];
            [bs setValue:gear forKey:@"gearName"];
            [bs setValue:@(qType) forKey:@"qualityType"];
            [bs setValue:@(bitrate) forKey:@"bitrate"];
            [bs setValue:u forKey:@"playAddr"];
            return bs;
        };

        BOOL m0 = NO, m1 = NO, m2 = NO, m3 = NO, fb1 = NO, fb3 = NO;
        if (prefsCls && vmCls && bsCls && urlCls && [prefsCls respondsToSelector:setChoiceSel]) {
            id bs4k = makeBS(@"original_4k_0", 2, 8000000, @"https://example.com/4k.mp4");
            id bs1080 = makeBS(@"normal_1080_0", 10, 3500000, @"https://example.com/1080.mp4");
            id bs720 = makeBS(@"normal_720_0", 20, 1800000, @"https://example.com/720.mp4");
            id bs540 = makeBS(@"normal_540_0", 30, 900000, @"https://example.com/540.mp4");

            id vm = [[vmCls alloc] init];
            [vm setValue:@[bs540, bs720, bs1080, bs4k] forKey:@"bitrateModels"];

            // Choice 0: 最高 -> 4k (8000000)
            ((void (*)(Class, SEL, NSInteger, id))objc_msgSend)(prefsCls, setChoiceSel, 0, @"DYYYDefaultQuality");
            NSArray *r0 = ((id (*)(id, SEL))objc_msgSend)(vm, bmSel);
            id p0 = ((id (*)(id, SEL))objc_msgSend)(vm, playSel);
            m0 = (r0.count == 1 && [[r0.firstObject valueForKey:@"gearName"] isEqualToString:@"original_4k_0"] && p0 == [bs4k valueForKey:@"playAddr"]);

            // Choice 1: 原画 -> 4k
            ((void (*)(Class, SEL, NSInteger, id))objc_msgSend)(prefsCls, setChoiceSel, 1, @"DYYYDefaultQuality");
            NSArray *r1 = ((id (*)(id, SEL))objc_msgSend)(vm, bmSel);
            id p1 = ((id (*)(id, SEL))objc_msgSend)(vm, playSel);
            m1 = (r1.count == 1 && [[r1.firstObject valueForKey:@"gearName"] isEqualToString:@"original_4k_0"] && p1 == [bs4k valueForKey:@"playAddr"]);

            // Choice 2: 1080p -> normal_1080_0
            ((void (*)(Class, SEL, NSInteger, id))objc_msgSend)(prefsCls, setChoiceSel, 2, @"DYYYDefaultQuality");
            NSArray *r2 = ((id (*)(id, SEL))objc_msgSend)(vm, bmSel);
            id p2 = ((id (*)(id, SEL))objc_msgSend)(vm, playSel);
            m2 = (r2.count == 1 && [[r2.firstObject valueForKey:@"gearName"] isEqualToString:@"normal_1080_0"] && p2 == [bs1080 valueForKey:@"playAddr"]);

            // Choice 3: 720p -> normal_720_0
            ((void (*)(Class, SEL, NSInteger, id))objc_msgSend)(prefsCls, setChoiceSel, 3, @"DYYYDefaultQuality");
            NSArray *r3 = ((id (*)(id, SEL))objc_msgSend)(vm, bmSel);
            id p3 = ((id (*)(id, SEL))objc_msgSend)(vm, playSel);
            m3 = (r3.count == 1 && [[r3.firstObject valueForKey:@"gearName"] isEqualToString:@"normal_720_0"] && p3 == [bs720 valueForKey:@"playAddr"]);

            // Fallback test when only 1080p + 540p exist
            id vmNo4kOr720 = [[vmCls alloc] init];
            [vmNo4kOr720 setValue:@[bs540, bs1080] forKey:@"bitrateModels"];
            ((void (*)(Class, SEL, NSInteger, id))objc_msgSend)(prefsCls, setChoiceSel, 1, @"DYYYDefaultQuality");
            NSArray *rf1 = ((id (*)(id, SEL))objc_msgSend)(vmNo4kOr720, bmSel);
            fb1 = (rf1.count == 1 && [[rf1.firstObject valueForKey:@"gearName"] isEqualToString:@"normal_1080_0"]);

            ((void (*)(Class, SEL, NSInteger, id))objc_msgSend)(prefsCls, setChoiceSel, 3, @"DYYYDefaultQuality");
            NSArray *rf3 = ((id (*)(id, SEL))objc_msgSend)(vmNo4kOr720, bmSel);
            fb3 = (rf3.count == 1 && [[rf3.firstObject valueForKey:@"gearName"] isEqualToString:@"normal_540_0"]);
        }
        DYPlusVerifyLog(@"[FUNC] %@ DefaultQualityBitrateSelection m0=%d m1=%d m2=%d m3=%d fb1=%d fb3=%d",
                        (m0 && m1 && m2 && m3 && fb1 && fb3) ? @"PASS" : @"FAIL",
                        m0, m1, m2, m3, fb1, fb3);
    } @catch (NSException *ex) {
        DYPlusVerifyLog(@"[FUNC] FAIL DefaultQualityBitrateSelection exception=%@", ex);
    } @finally {
        for (NSString *qk in qualityKeys) {
            if (origQuality[qk]) [ud setObject:origQuality[qk] forKey:qk];
            else [ud removeObjectForKey:qk];
        }
        if (fnInvalidate) fnInvalidate();
    }

    // 3. Rendered UI Verification Tour + Screenshots (default -> fullscreen_only -> fullscreen_glass -> restored)
    DYPlusCaptureWindowPNG(@"verify_01_home.png");
    UIViewController *rootVC = DYPlusFindKeyWindow().rootViewController;
    if (rootVC.presentedViewController && [NSStringFromClass([rootVC.presentedViewController class]) containsString:@"DUXSheet"]) {
        [rootVC dismissViewControllerAnimated:NO completion:nil];
    }

    id origFullScreen = [ud objectForKey:@"DYYYisEnableFullScreen"];
    id origGlassTab = [ud objectForKey:@"DYYYGlassTabBar"];

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [ud setBool:NO forKey:@"DYYYisEnableFullScreen"];
        [ud setBool:NO forKey:@"DYYYGlassTabBar"];
        if (fnInvalidate) fnInvalidate();
        [[NSNotificationCenter defaultCenter] postNotificationName:@"DYYYSettingChanged" object:nil userInfo:@{@"key": @"DYYYisEnableFullScreen", @"value": @NO}];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            DYPlusLogFeedGeometry(@"default_feed");
            DYPlusCaptureWindowPNG(@"verify_01b_feed_clean.png");

            [ud setBool:YES forKey:@"DYYYisEnableFullScreen"];
            [ud setBool:NO forKey:@"DYYYGlassTabBar"];
            if (fnInvalidate) fnInvalidate();
            [[NSNotificationCenter defaultCenter] postNotificationName:@"DYYYSettingChanged" object:nil userInfo:@{@"key": @"DYYYisEnableFullScreen", @"value": @YES}];
        });
    });

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        DYPlusLogFeedGeometry(@"fullscreen_only");
        DYPlusCaptureWindowPNG(@"verify_02a_fullscreen_only.png");

        [ud setBool:YES forKey:@"DYYYisEnableFullScreen"];
        [ud setBool:YES forKey:@"DYYYGlassTabBar"];
        if (fnInvalidate) fnInvalidate();
        [[NSNotificationCenter defaultCenter] postNotificationName:@"DYYYSettingChanged" object:nil userInfo:@{@"key": @"DYYYGlassTabBar", @"value": @YES}];
    });

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        DYPlusLogFeedGeometry(@"fullscreen_glass");
        DYPlusCaptureWindowPNG(@"verify_02_fullscreen_glass.png");

        if (origFullScreen) [ud setObject:origFullScreen forKey:@"DYYYisEnableFullScreen"]; else [ud removeObjectForKey:@"DYYYisEnableFullScreen"];
        if (origGlassTab) [ud setObject:origGlassTab forKey:@"DYYYGlassTabBar"]; else [ud removeObjectForKey:@"DYYYGlassTabBar"];
        if (fnInvalidate) fnInvalidate();
        [[NSNotificationCenter defaultCenter] postNotificationName:@"DYYYSettingChanged" object:nil userInfo:@{@"key": @"DYYYisEnableFullScreen", @"value": origFullScreen ?: @NO}];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            DYPlusLogFeedGeometry(@"restored_default");
            UIViewController *presenter = DYPlusActivePresenter();
            if (fnPresentSettings && presenter) {
                fnPresentSettings(presenter);
            } else {
                DYPlusVerifyLog(@"[UI] FAIL could not present settings (presenter=%@)", presenter);
            }
        });
    });

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(4.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UIViewController *top = DYPlusActivePresenter();
        UIViewController *settingsVC = top;
        if ([top isKindOfClass:[UINavigationController class]]) {
            settingsVC = [(UINavigationController *)top topViewController];
        }
        NSArray *titles = [settingsVC respondsToSelector:@selector(sectionTitles)] ? ((id (*)(id, SEL))objc_msgSend)(settingsVC, @selector(sectionTitles)) : nil;
        UITableView *tv = [settingsVC respondsToSelector:@selector(tableView)] ? ((id (*)(id, SEL))objc_msgSend)(settingsVC, @selector(tableView)) : nil;
        DYPlusVerifyLog(@"[UI] SettingsVC=%@ sections=%lu tableSections=%ld frame=%@",
                        NSStringFromClass([settingsVC class]), (unsigned long)titles.count,
                        (long)(tv ? tv.numberOfSections : -1), NSStringFromCGRect(settingsVC.view.bounds));
        DYPlusCaptureWindowPNG(@"verify_03_settings.png");

        if (tv.delegate && [tv.delegate respondsToSelector:@selector(tableView:didSelectRowAtIndexPath:)]) {
            [tv.delegate tableView:tv didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0]];
        }
    });

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(5.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        DYPlusCaptureWindowPNG(@"verify_03b_settings_expanded.png");
        UIViewController *root = DYPlusFindKeyWindow().rootViewController;
        if (root.presentedViewController) {
            [root dismissViewControllerAnimated:NO completion:nil];
        }
    });

    __block id activeFilterDialog = nil;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(6.1 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        Class filterCls = objc_lookUpClass("DYPlusFilterSettingsView");
        if (filterCls) {
            id dlg = [filterCls alloc];
            dlg = ((id (*)(id, SEL, id, id))objc_msgSend)(dlg, sel_registerName("initWithTitle:text:"),
                                                          @"关键词屏蔽测试", @"抖音插件41.3.0实机UI与功能验证测试文本");
            activeFilterDialog = dlg;
            ((void (*)(id, SEL, id, id))objc_msgSend)(dlg, sel_registerName("showWithConfirmBlock:cancelBlock:"), ^(NSString *selText) {
                DYPlusVerifyLog(@"[UI] FilterDialog confirm callback text=%@", selText);
            }, ^{
                DYPlusVerifyLog(@"[UI] FilterDialog cancel callback");
            });
        }
    });

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(6.9 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if ([activeFilterDialog isKindOfClass:[UIView class]]) {
            UIView *v = (UIView *)activeFilterDialog;
            NSMutableArray<NSString *> *btnLogs = [NSMutableArray array];
            for (UIView *sub in v.subviews) {
                for (UIView *inner in sub.subviews) {
                    if ([inner isKindOfClass:[UIButton class]]) {
                        [btnLogs addObject:[NSString stringWithFormat:@"btn(%@)=%@",
                                            [(UIButton *)inner currentTitle] ?: @"",
                                            NSStringFromCGRect(inner.frame)]];
                    }
                }
            }
            DYPlusVerifyLog(@"[UI] FilterDialog container=%@ buttons=%@", NSStringFromCGRect(v.bounds), [btnLogs componentsJoinedByString:@", "]);
        }
        DYPlusCaptureWindowPNG(@"verify_04_filter_dialog.png");
        if (activeFilterDialog && [activeFilterDialog respondsToSelector:@selector(dismiss)]) {
            ((void (*)(id, SEL))objc_msgSend)(activeFilterDialog, @selector(dismiss));
        }
        activeFilterDialog = nil;
    });

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(7.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        Class selfTestCls = objc_lookUpClass("DYPlusSelfTest");
        UIViewController *presenter = DYPlusActivePresenter();
        if (selfTestCls && presenter && [selfTestCls respondsToSelector:sel_registerName("presentFromViewController:")]) {
            ((void (*)(Class, SEL, id))objc_msgSend)(selfTestCls, sel_registerName("presentFromViewController:"), presenter);
            DYPlusVerifyLog(@"[UI] Presented DYPlusSelfTest");
        } else {
            DYPlusVerifyLog(@"[UI] FAIL DYPlusSelfTest missing or no presenter");
        }
    });

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(13.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UIViewController *top = DYPlusActivePresenter();
        NSMutableArray<NSString *> *texts = [NSMutableArray array];
        DYPlusExtractText(top.view, texts, 0);
        DYPlusVerifyLog(@"[SELFTEST] TopVC=%@ capturedLabels=%lu", NSStringFromClass([top class]), (unsigned long)texts.count);
        for (NSString *t in texts) {
            DYPlusVerifyLog(@"[SELFTEST]   %@", [t stringByReplacingOccurrencesOfString:@"\n" withString:@" | "]);
        }
        DYPlusCaptureWindowPNG(@"verify_05_selftest.png");

        UIViewController *root = DYPlusFindKeyWindow().rootViewController;
        if (root.presentedViewController) {
            [root dismissViewControllerAnimated:NO completion:nil];
        }
        DYPlusVerifyLog(@"=== VERIFY_SUITE_DONE ===");
    });
}

static void DYPlusRunRuntimeProbe(NSString *tag) {
    Class installCls = objc_lookUpClass("TTInstallIDManager");
    id installMgr = (installCls && [installCls respondsToSelector:@selector(sharedInstance)])
        ? ((id (*)(Class, SEL))objc_msgSend)(installCls, @selector(sharedInstance))
        : nil;
    NSString *did = (installMgr && [installMgr respondsToSelector:@selector(deviceID)])
        ? ((id (*)(id, SEL))objc_msgSend)(installMgr, @selector(deviceID))
        : nil;
    NSString *iid = (installMgr && [installMgr respondsToSelector:@selector(installID)])
        ? ((id (*)(id, SEL))objc_msgSend)(installMgr, @selector(installID))
        : nil;

    Class ttReach = objc_lookUpClass("TTReachability");
    BOOL connected = (ttReach && [ttReach respondsToSelector:@selector(isNetworkConnected)])
        ? ((BOOL (*)(Class, SEL))objc_msgSend)(ttReach, @selector(isNetworkConnected))
        : NO;
    id reach = (ttReach && [ttReach respondsToSelector:@selector(reachabilityForInternetConnection)])
        ? ((id (*)(Class, SEL))objc_msgSend)(ttReach, @selector(reachabilityForInternetConnection))
        : nil;
    NSInteger rStatus = (reach && [reach respondsToSelector:@selector(currentReachabilityStatus)])
        ? ((NSInteger (*)(id, SEL))objc_msgSend)(reach, @selector(currentReachabilityStatus))
        : -1;

    NSString *realBundle = [[NSBundle mainBundle] bundleIdentifier];
    NSString *btdBundle = [NSBundle respondsToSelector:@selector(btd_bundleIdentifier)]
        ? ((id (*)(Class, SEL))objc_msgSend)([NSBundle class], @selector(btd_bundleIdentifier))
        : @"<n/a>";

    DYPlusMacLog(@"[Probe:%@] did=%@ iid=%@ connected=%d reach=%ld realBundle=%@ btdBundle=%@ UI=%@",
                 tag, did ?: @"nil", iid ?: @"nil", connected, (long)rStatus, realBundle, btdBundle, DYPlusDescribeTopUI());

    if ([tag isEqualToString:@"t+12s"]) {
        BOOL hasDYPlus = objc_lookUpClass("DYPlusManager") != Nil;
        Class imMenu = objc_lookUpClass("AWEIMCustomMenuComponent");
        BOOL im7 = [imMenu instancesRespondToSelector:sel_registerName("msg_showMenuForBubbleFrameInScreen:tapLocationInScreen:menuItemList:menuPanelOptions:moreEmoticon:onCell:extra:")];
        BOOL im8 = [imMenu instancesRespondToSelector:sel_registerName("msg_showMenuForBubbleFrameInScreen:highLocationInScreen:lowLocationInScreen:tryHighLocationFirst:menuItemList:menuPanelOptions:onCell:extra:")];
        Class spd = objc_lookUpClass("AWEPlayInteractionSpeedController");
        BOOL spdOK = [spd instancesRespondToSelector:sel_registerName("handleLongPressLockedDoubleSpeedChanged:gesture:")] &&
                     [spd instancesRespondToSelector:sel_registerName("longPressSpeedControlDidChangeSpeed:")];
        BOOL hdrGen = objc_getClass("AWECommentCommerceSwiftImpl.CommentHeaderGeneralView") != Nil;
        BOOL hdrGoods = objc_getClass("AWECommentCommerceSwiftImpl.CommentHeaderGoodsView") != Nil;
        BOOL lpItem = [objc_lookUpClass("AWECommentLongPressPanelItemModel") instancesRespondToSelector:@selector(setElementList:)];
        BOOL prog = [objc_lookUpClass("AWEPlayInteractionProgressController") instancesRespondToSelector:@selector(setContainerHidden:)];
        BOOL cell = [objc_lookUpClass("AWEFeedViewCell") instancesRespondToSelector:@selector(configWithModel:)] &&
                    [objc_lookUpClass("AWEFeedViewCell") instancesRespondToSelector:@selector(configureWithModel:)];
        BOOL search = [objc_lookUpClass("AWESearchHistoryUtility") respondsToSelector:sel_registerName("p_saveSearchHistoryWord:scene:historyKey:extraParams:")];
        Class usr = objc_lookUpClass("AWEUserModel");
        BOOL usrOK = [usr instancesRespondToSelector:@selector(allFollowersCount)] &&
                     [usr instancesRespondToSelector:@selector(favoritedCount)] &&
                     [usr instancesRespondToSelector:@selector(friendsCount)];
        Class live = objc_lookUpClass("AWELivePreStreamContainerPlugin");
        BOOL liveOK = [live instancesRespondToSelector:@selector(bottomOffset:)] &&
                      [live instancesRespondToSelector:@selector(interactBottomContainer)];

        DYPlusMacLog(@"[41.3.0 Runtime Check] DYPlus=%d IM(7/8)=%d/%d Speed=%d CommentHdr(Gen/Goods)=%d/%d LPItem=%d Progress=%d FeedCell=%d SearchUtil=%d UserModel=%d LivePlugin=%d",
                     hasDYPlus, im7, im8, spdOK, hdrGen, hdrGoods, lpItem, prog, cell, search, usrOK, liveOK);
    }
}

__attribute__((constructor))
static void DYPlusMacCompatInit(void) {
    gLogLock = [NSObject new];
    @autoreleasepool {
        // 1. Always hook system Bundle ID methods scoped strictly to host binary/framework callers
        gOrigBundleIdentifier = (id (*)(id, SEL))DYPlusReplaceInstanceMethod([NSBundle class], @selector(bundleIdentifier), (IMP)DYPlus_mainBundleIdentifier);
        gOrigObjectForInfoKey = (id (*)(id, SEL, NSString *))DYPlusReplaceInstanceMethod([NSBundle class], @selector(objectForInfoDictionaryKey:), (IMP)DYPlus_objectForInfoDictionaryKey);
        gOrigInfoDictionary = (id (*)(id, SEL))DYPlusReplaceInstanceMethod([NSBundle class], @selector(infoDictionary), (IMP)DYPlus_infoDictionary);

        // 2. Hook explicit ByteDance bundle helpers if already loaded
        const char *classMethods[] = {
            "NSBundle", "btd_bundleIdentifier",
            "UIApplication", "btd_bundleIdentifier",
            "TTInstallSandBoxHelper", "bundleIdentifier",
            "BDASandBoxHelper", "bundleIdentifier",
            "AWETrackerProjectInfo", "bundleIdentifier",
        };
        int installedClassHooks = 0;
        for (size_t i = 0; i < sizeof(classMethods) / sizeof(classMethods[0]); i += 2) {
            Class c = objc_lookUpClass(classMethods[i]);
            SEL s = sel_registerName(classMethods[i + 1]);
            if (c && DYPlusReplaceClassMethod(c, s, (IMP)DYPlus_fixedAwemeBundleID)) {
                installedClassHooks++;
            }
        }

        // 3. Hook cellular restriction & TTReachability auth on Apple Silicon Mac
        Class ctCls = [CTCellularData class];
        if (ctCls) {
            gOrigRestrictedState = (CTCellularDataRestrictedState (*)(id, SEL))DYPlusReplaceInstanceMethod(
                ctCls, @selector(restrictedState), (IMP)DYPlus_restrictedState);
        }
        Class ttReach = objc_lookUpClass("TTReachability");
        if (ttReach) {
            gOrigTTNetAuthStatus = (NSInteger (*)(id, SEL))DYPlusReplaceInstanceMethod(
                ttReach, sel_registerName("currentNetworkAuthorizationStatus"), (IMP)DYPlus_ttNetAuthStatus);
        }

        // 4. Hook AWEFeedTableViewController & AWEHotListDataController network diagnostics
        Class feedVC = objc_lookUpClass("AWEFeedTableViewController");
        if (feedVC) {
            gOrigInitialFetchCompletion = (void (*)(id, SEL, id, id))DYPlusReplaceInstanceMethod(
                feedVC, sel_registerName("initialFetchCompletion:error:"), (IMP)DYPlus_initialFetchCompletion);
            gOrigRefreshCompletion = (void (*)(id, SEL, id, id, BOOL))DYPlusReplaceInstanceMethod(
                feedVC, sel_registerName("refreshCompletion:error:needAnimation:"), (IMP)DYPlus_refreshCompletion);
            gOrigShowBadNet = (void (*)(id, SEL))DYPlusReplaceInstanceMethod(
                feedVC, sel_registerName("_showBadNetworkingState"), (IMP)DYPlus_showBadNet);
        }
        Class hotList = objc_lookUpClass("AWEHotListDataController");
        if (hotList) {
            gOrigHotListTrack = (void (*)(id, SEL, id, id))DYPlusReplaceInstanceMethod(
                hotList, sel_registerName("trackWithModel:error:"), (IMP)DYPlus_hotListTrack);
        }

        // 5. Disable HttpDNS / QUIC / IPv6 probing on Mac to avoid Fake-IP VPN TUN timeouts
        int cronetHooks = 0;
        if (DYPlusIsRunningOnMac()) {
            NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
            if (docs.length > 0) {
                NSFileManager *fm = [NSFileManager defaultManager];
                [fm removeItemAtPath:[docs stringByAppendingPathComponent:@"hostcache_v1"] error:nil];
                [fm removeItemAtPath:[docs stringByAppendingPathComponent:@"hostcache_sync_v1"] error:nil];
            }

            Class netMgr = objc_lookUpClass("TTNetworkManager");
            if (netMgr) {
                if (DYPlusReplaceInstanceMethod(netMgr, sel_registerName("enableQuic"), (IMP)DYPlus_returnNO)) cronetHooks++;
                gOrigSetEnableQuic = (DYPlusSetBoolIMP)DYPlusReplaceInstanceMethod(netMgr, sel_registerName("setEnableQuic:"), (IMP)DYPlus_setEnableQuic);
                if (gOrigSetEnableQuic) cronetHooks++;

                if (DYPlusReplaceInstanceMethod(netMgr, sel_registerName("QuicHints"), (IMP)DYPlus_returnEmptyArray)) cronetHooks++;
                gOrigSetQuicHints = (DYPlusSetObjIMP)DYPlusReplaceInstanceMethod(netMgr, sel_registerName("setQuicHints:"), (IMP)DYPlus_setQuicHints);
                if (gOrigSetQuicHints) cronetHooks++;

                if (DYPlusReplaceInstanceMethod(netMgr, sel_registerName("scIpv6DetectEnabled"), (IMP)DYPlus_returnNO)) cronetHooks++;
                gOrigSetScIpv6Detect = (DYPlusSetBoolIMP)DYPlusReplaceInstanceMethod(netMgr, sel_registerName("setScIpv6DetectEnabled:"), (IMP)DYPlus_setScIpv6Detect);
                if (gOrigSetScIpv6Detect) cronetHooks++;

                if (DYPlusReplaceInstanceMethod(netMgr, sel_registerName("publicIPv6List"), (IMP)DYPlus_returnEmptyArray)) cronetHooks++;
                if (DYPlusReplaceInstanceMethod(netMgr, sel_registerName("DomainHttpDns"), (IMP)DYPlus_returnEmptyString)) cronetHooks++;
                gOrigSetDomainHttpDns = (DYPlusSetObjIMP)DYPlusReplaceInstanceMethod(netMgr, sel_registerName("setDomainHttpDns:"), (IMP)DYPlus_setDomainHttpDns);
                if (gOrigSetDomainHttpDns) cronetHooks++;

                if (DYPlusReplaceClassMethod(netMgr, sel_registerName("httpDnsEnabled"), (IMP)DYPlus_returnNO)) cronetHooks++;
                gOrigClassSetHttpDnsEnabled = (DYPlusSetBoolIMP)DYPlusReplaceClassMethod(netMgr, sel_registerName("setHttpDnsEnabled:"), (IMP)DYPlus_classSetHttpDnsEnabled);
                if (gOrigClassSetHttpDnsEnabled) cronetHooks++;
            }

            Class chrMgr = objc_lookUpClass("TTNetworkManagerChromium");
            if (chrMgr) {
                if (DYPlusReplaceInstanceMethod(chrMgr, sel_registerName("httpDNSEnabled"), (IMP)DYPlus_returnNO)) cronetHooks++;
                gOrigChrSetHttpDNSEnabled = (DYPlusSetBoolIMP)DYPlusReplaceInstanceMethod(chrMgr, sel_registerName("setHttpDNSEnabled:"), (IMP)DYPlus_chrSetHttpDNSEnabled);
                if (gOrigChrSetHttpDNSEnabled) cronetHooks++;

                gOrigChrEnableBizHttpDns = (DYPlusEnableBizHttpDnsIMP)DYPlusReplaceInstanceMethod(
                    chrMgr, sel_registerName("enableTTBizHttpDns:domain:authId:authKey:tempKey:tempKeyTimestamp:"), (IMP)DYPlus_chrEnableBizHttpDns);
                if (gOrigChrEnableBizHttpDns) cronetHooks++;

                if (DYPlusReplaceInstanceMethod(chrMgr, sel_registerName("publicIPv6List"), (IMP)DYPlus_returnEmptyArray)) cronetHooks++;
                gOrigChrSetPublicIPv6List = (DYPlusSetObjIMP)DYPlusReplaceInstanceMethod(chrMgr, sel_registerName("setPublicIPv6List:"), (IMP)DYPlus_chrSetPublicIPv6List);
                if (gOrigChrSetPublicIPv6List) cronetHooks++;
            }

            Class bdWebCfg = objc_lookUpClass("BDWebImageTTNetConfig");
            if (bdWebCfg) {
                if (DYPlusReplaceInstanceMethod(bdWebCfg, sel_registerName("quicEnabled"), (IMP)DYPlus_returnNO)) cronetHooks++;
                gOrigBDWebSetQuicEnabled = (DYPlusSetBoolIMP)DYPlusReplaceInstanceMethod(bdWebCfg, sel_registerName("setQuicEnabled:"), (IMP)DYPlus_bdWebSetQuicEnabled);
                if (gOrigBDWebSetQuicEnabled) cronetHooks++;
            }
        }

        DYPlusMacLog(@"Initialized (onMac=%d, classBundleHooks=%d, feedVC=%d, ttReach=%d, cronetHooks=%d)",
                     DYPlusIsRunningOnMac(), installedClassHooks, feedVC != Nil, ttReach != Nil, cronetHooks);

        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            DYPlusRunRuntimeProbe(@"t+4s");
        });
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(12 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            DYPlusRunRuntimeProbe(@"t+12s");
        });

        NSString *dir = DYPlusLogsDirectory();
        NSString *flagPath = dir ? [dir stringByAppendingPathComponent:@"run_verify.flag"] : nil;
        if (flagPath && [[NSFileManager defaultManager] fileExistsAtPath:flagPath]) {
            [[NSFileManager defaultManager] removeItemAtPath:flagPath error:nil];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(10 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                DYPlusRunFullVerificationSuite();
            });
        }
    }
}
