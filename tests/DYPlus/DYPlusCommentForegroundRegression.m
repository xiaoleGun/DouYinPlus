#define DYPLUS_COMMENT_FOREGROUND_TEST 1
#pragma clang diagnostic ignored "-Wunused-variable"
#import "../../Sources/DYPlus/Features/Glass/DYPlusCommentGlass.xm"

// 宿主主题与 iOS 场景可不同；实际生产主题入口仍编译自 DYPlusTheme.m。
static BOOL hostLight = YES;
@interface AWEUIThemeManager : NSObject
+ (BOOL)isLightTheme;
@end
@implementation AWEUIThemeManager
+ (BOOL)isLightTheme { return hostLight; }
@end
static BOOL DYPlusCommentGlassEnabled(void) {
    return DYPlusGlassOSAvailable() && DYPlusPrefBool(DYPlusKeyCommentGlass);
}
static NSUInteger foregroundChecks;
static void ForegroundCheck(NSString *name, BOOL passed) {
    foregroundChecks++;
    printf("comment-foreground-%s: %s\n", name.UTF8String, passed ? "PASS" : "FAIL");
    fflush(stdout);
    if (!passed) exit(1);
}
void DYPlusTestHostTheme(BOOL light) { hostLight = light; }
void DYPlusRunCommentForegroundRegression(UIWindow *window) {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    id saved = [defaults objectForKey:DYPlusKeyCommentGlass];
    [defaults setBool:YES forKey:DYPlusKeyCommentGlass];
    DYPlusConfigCacheInvalidate();
    UIView *root = [[UIView alloc] initWithFrame:CGRectMake(0, 300, 300, 400)];
    root.overrideUserInterfaceStyle = UIUserInterfaceStyleLight;
    [window addSubview:root];
    UILabel *label = [UILabel new];
    label.text = @"评论正文";
    label.textColor = UIColor.blackColor;
    [root addSubview:label];
    UILabel *accent = [UILabel new];
    accent.textColor = UIColor.systemBlueColor;
    [root addSubview:accent];
    UILabel *authorMark = [UILabel new];
    authorMark.text = @"作者";
    UIColor *nativeMarkColor = UIColor.whiteColor;
    authorMark.textColor = nativeMarkColor;
    UIView *nativePlate = [[UIView alloc] initWithFrame:CGRectMake(16,30,90,24)];
    nativePlate.backgroundColor = UIColor.systemPinkColor;
    [nativePlate addSubview:authorMark];
    UILabel *blackMark = [UILabel new];
    blackMark.text = @"作者"; blackMark.textColor = UIColor.blackColor;
    [nativePlate addSubview:blackMark];
    [root addSubview:nativePlate];
    UIButton *nativeButton = [UIButton buttonWithType:UIButtonTypeCustom];
    [nativeButton setTitle:@"宿主操作" forState:UIControlStateNormal];
    [nativeButton setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    [root addSubview:nativeButton];
    UITextView *input = [UITextView new];
    input.text = @"正在编辑的输入";
    input.textColor = UIColor.blackColor;
    input.selectedRange = NSMakeRange(2, 3);
    [root addSubview:input];
    UILabel *outside = [UILabel new];
    outside.textColor = UIColor.blackColor;
    [window addSubview:outside];
    hostLight = NO;
    DYPlusCommentAdoptForeground(root);
    ForegroundCheck(@"host-theme-colors-only-text-without-panel-override", DYPlusThemeIsDark() && root.overrideUserInterfaceStyle == UIUserInterfaceStyleLight
        && outside.overrideUserInterfaceStyle == UIUserInterfaceStyleUnspecified);
    CGFloat white=0, alpha=0;
    CGFloat red=0,green=0,blue=0;
    UIColor *resolved = [label.textColor resolvedColorWithTraitCollection:root.traitCollection];
    [resolved getRed:&red green:&green blue:&blue alpha:&alpha];
    white = (red+green+blue)/3;
    ForegroundCheck(@"dark-panel-neutral-text-white", white > 0.95);
    ForegroundCheck(@"colored-link-kept", [accent.textColor isEqual:UIColor.systemBlueColor]);
    ForegroundCheck(@"dark-author-mark-keeps-native-strength", [[authorMark.textColor resolvedColorWithTraitCollection:root.traitCollection]
        isEqual:[nativeMarkColor resolvedColorWithTraitCollection:root.traitCollection]]);
    NSAttributedString *incomingMark = [[NSAttributedString alloc] initWithString:@"作者回复过"
        attributes:@{NSForegroundColorAttributeName:nativeMarkColor}];
    NSAttributedString *mappedMark = DYPlusCommentMapAttributed(authorMark,incomingMark);
    UIColor *mappedMarkColor = [mappedMark attribute:NSForegroundColorAttributeName atIndex:0 effectiveRange:NULL];
    ForegroundCheck(@"dark-attributed-author-mark-keeps-native-strength", [[mappedMarkColor resolvedColorWithTraitCollection:root.traitCollection] isEqual:nativeMarkColor]);
    ForegroundCheck(@"input-content-and-selection-kept", [input.text isEqual:@"正在编辑的输入"] && NSEqualRanges(input.selectedRange, NSMakeRange(2,3)));
    ForegroundCheck(@"outside-color-write-not-managed", DYPlusCommentMapForeground(outside, UIColor.blackColor) == UIColor.blackColor);
    hostLight = YES;
    DYPlusCommentAdoptForeground(root);
    [[label.textColor resolvedColorWithTraitCollection:root.traitCollection] getRed:&red green:&green blue:&blue alpha:&alpha];
    white = (red+green+blue)/3;
    ForegroundCheck(@"host-light-neutral-text-black", !DYPlusThemeIsDark() && white < 0.05 && root.overrideUserInterfaceStyle == UIUserInterfaceStyleLight);
    UIColor *secondary = DYPlusCommentSemanticColor([UIColor colorWithWhite:0.45 alpha:1]);
    UIColor *tertiary = DYPlusCommentSemanticColor([UIColor colorWithWhite:0.5 alpha:0.3]);
    [[secondary resolvedColorWithTraitCollection:root.traitCollection] getRed:&red green:&green blue:&blue alpha:&alpha];
    ForegroundCheck(@"light-nickname-time-and-actions-use-deeper-secondary", fabs(red-0.41)<0.01 && alpha>0.99);
    [[tertiary resolvedColorWithTraitCollection:root.traitCollection] getRed:&red green:&green blue:&blue alpha:&alpha];
    ForegroundCheck(@"light-hints-and-placeholders-use-deeper-tertiary", fabs(red-0.46)<0.01 && fabs(alpha-0.35)<0.01);
    ForegroundCheck(@"light-and-dark-native-tag-white-and-black-kept", [authorMark.textColor isEqual:UIColor.whiteColor]
        && [blackMark.textColor isEqual:UIColor.blackColor] && [nativePlate.backgroundColor isEqual:UIColor.systemPinkColor]);
    ForegroundCheck(@"native-tags-not-added-to-foreground-scope", !DYPlusCommentForegroundManaged(authorMark)
        && !DYPlusCommentForegroundManaged(blackMark));
    ForegroundCheck(@"native-control-title-and-interaction-kept", [nativeButton titleColorForState:UIControlStateNormal] == UIColor.whiteColor
        && nativeButton.enabled && nativeButton.userInteractionEnabled);
    ForegroundCheck(@"native-tag-layout-kept", CGRectEqualToRect(nativePlate.frame,CGRectMake(16,30,90,24)));
    UILabel *reusedDecoration = [UILabel new];
    reusedDecoration.textColor = UIColor.whiteColor;
    [root addSubview:reusedDecoration];
    DYPlusCommentAdoptForeground(root);
    [nativePlate addSubview:reusedDecoration];
    DYPlusCommentAdoptForeground(root);
    ForegroundCheck(@"ordinary-label-reused-in-native-decoration-restores-host-color", [reusedDecoration.textColor isEqual:UIColor.whiteColor]
        && !DYPlusCommentForegroundManaged(reusedDecoration));
    UITraitCollection *highContrast = [UITraitCollection traitCollectionWithTraitsFromCollections:@[
        [UITraitCollection traitCollectionWithUserInterfaceStyle:UIUserInterfaceStyleLight],
        [UITraitCollection traitCollectionWithAccessibilityContrast:UIAccessibilityContrastHigh]]];
    [[tertiary resolvedColorWithTraitCollection:highContrast] getRed:&red green:&green blue:&blue alpha:&alpha];
    ForegroundCheck(@"increased-contrast-further-strengthens-light-hints", fabs(alpha-0.40)<0.01 && fabs(red-0.42)<0.01);
    UITraitCollection *darkTraits = [UITraitCollection traitCollectionWithUserInterfaceStyle:UIUserInterfaceStyleDark];
    ForegroundCheck(@"dark-auxiliary-colors-retain-system-hierarchy", [[secondary resolvedColorWithTraitCollection:darkTraits]
        isEqual:[UIColor.secondaryLabelColor resolvedColorWithTraitCollection:darkTraits]]
        && [[tertiary resolvedColorWithTraitCollection:darkTraits] isEqual:[UIColor.tertiaryLabelColor resolvedColorWithTraitCollection:darkTraits]]);
    ForegroundCheck(@"body-and-colored-emphasis-keep-original-rules", DYPlusCommentSemanticColor(UIColor.blackColor) == UIColor.labelColor
        && DYPlusCommentSemanticColor(UIColor.systemBlueColor) == UIColor.systemBlueColor);
    NSMutableAttributedString *text = [[NSMutableAttributedString alloc] initWithString:@"正文链接🙂"];
    [text addAttribute:NSForegroundColorAttributeName value:UIColor.blackColor range:NSMakeRange(0,2)];
    [text addAttribute:NSForegroundColorAttributeName value:UIColor.systemBlueColor range:NSMakeRange(2,2)];
    [text addAttribute:NSLinkAttributeName value:@"https://example.com" range:NSMakeRange(2,2)];
    label.attributedText = DYPlusCommentMapAttributed(label, text);
    ForegroundCheck(@"attributed-content-and-links-kept", [label.attributedText.string isEqual:text.string]
        && [[label.attributedText attribute:NSLinkAttributeName atIndex:2 effectiveRange:NULL] isEqual:@"https://example.com"]
        && [[label.attributedText attribute:NSForegroundColorAttributeName atIndex:2 effectiveRange:NULL] isEqual:UIColor.systemBlueColor]);
    label.text = @"下一条评论";
    for (NSUInteger i=0; i<100; i++) DYPlusCommentAdoptForeground(root);
    ForegroundCheck(@"reused-label-never-restores-previous-comment", [label.text isEqual:@"下一条评论"]);
    UILabel *late = [UILabel new];
    [root addSubview:late];
    late.textColor = DYPlusCommentMapForeground(late, UIColor.blackColor);
    ForegroundCheck(@"late-text-adopts-scope-on-first-write", DYPlusCommentForegroundManaged(late)
        && [late.textColor isEqual:[UIColor.labelColor resolvedColorWithTraitCollection:root.traitCollection]]);
    NSAttributedString *inputContent = [[NSAttributedString alloc] initWithString:@"输入内容链接"
        attributes:@{NSForegroundColorAttributeName:UIColor.blackColor}];
    input.attributedText = inputContent;
    input.selectedRange = NSMakeRange(1,2);
    DYPlusCommentAdoptForeground(root);
    ForegroundCheck(@"attributed-input-uses-system-foreground-and-keeps-selection", [input.attributedText.string isEqual:inputContent.string]
        && [[input.attributedText attribute:NSForegroundColorAttributeName atIndex:0 effectiveRange:NULL] isEqual:[UIColor.labelColor resolvedColorWithTraitCollection:root.traitCollection]]
        && NSEqualRanges(input.selectedRange,NSMakeRange(1,2)));
    __block NSUInteger themeUpdates = 0;
    id observer = [NSNotificationCenter.defaultCenter addObserverForName:DYPlusHostThemeDidChangeNotification object:nil
        queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *note) {
            themeUpdates++;
            DYPlusCommentAdoptForeground(root);
        }];
    hostLight = NO;
    for (NSUInteger i=0; i<100; i++) DYPlusScheduleHostThemeRefresh();
    [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
    ForegroundCheck(@"theme-switch-coalesces-and-refreshes-without-layout", themeUpdates == 1
        && root.overrideUserInterfaceStyle == UIUserInterfaceStyleLight
        && [label.textColor isEqual:[UIColor.labelColor resolvedColorWithTraitCollection:darkTraits]]);
    [NSNotificationCenter.defaultCenter removeObserver:observer];
    hostLight = YES;
    DYPlusCommentAdoptForeground(root);
    UIColor *latest = [UIColor colorWithWhite:0.3 alpha:1];
    label.textColor = DYPlusCommentMapForeground(label, latest);
    __block BOOL backgroundCompleted=NO;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{
        BOOL untouched=DYPlusCommentMapForeground(label,latest)==latest
            && DYPlusCommentMapAttributed(input,inputContent)==inputContent;
        dispatch_async(dispatch_get_main_queue(),^{
            ForegroundCheck(@"background-host-text-write-does-not-traverse-ui",untouched);
            backgroundCompleted=YES;
        });
    });
    NSDate *deadline=[NSDate dateWithTimeIntervalSinceNow:2];
    while (!backgroundCompleted && deadline.timeIntervalSinceNow>0)
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
    ForegroundCheck(@"background-text-write-completes-without-main-wait",backgroundCompleted);
    [defaults setBool:NO forKey:DYPlusKeyCommentGlass];
    DYPlusConfigCacheInvalidate();
    ForegroundCheck(@"disabled-write-passthrough-before-layout", DYPlusCommentMapForeground(label, UIColor.whiteColor) == UIColor.whiteColor);
    DYPlusCommentRestoreForeground(root);
    ForegroundCheck(@"disable-restores-latest-host-color-and-override", [label.textColor isEqual:latest]
        && root.overrideUserInterfaceStyle == UIUserInterfaceStyleLight);
    ForegroundCheck(@"disable-clears-scope", !DYPlusCommentForegroundManaged(label) && gForegroundScopes.count == 0);
    ForegroundCheck(@"disable-restores-original-author-mark", [authorMark.textColor isEqual:nativeMarkColor]);
    ForegroundCheck(@"disable-restores-latest-attributed-input", [input.attributedText isEqual:inputContent]
        && NSEqualRanges(input.selectedRange,NSMakeRange(1,2)));
    [root removeFromSuperview];
    [outside removeFromSuperview];
    if (saved) [defaults setObject:saved forKey:DYPlusKeyCommentGlass]; else [defaults removeObjectForKey:DYPlusKeyCommentGlass];
    DYPlusConfigCacheInvalidate();
    printf("COMMENT FOREGROUND SUMMARY: %lu PASS, 0 FAIL\n", (unsigned long)foregroundChecks);
    fflush(stdout);
}
