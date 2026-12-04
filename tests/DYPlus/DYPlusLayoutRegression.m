#define DYPLUS_LIVE_AVOIDANCE_TEST 1
#define DYPLUS_GLASS_TABBAR_TEST 1
#import "../../Sources/DYPlus/Features/Live/DYPlusLiveBottomAvoidance.xm"
#import "../../Sources/DYPlus/Features/Glass/DYPlusGlassTabBar.xm"
#import <Metal/Metal.h>
#import <AVFoundation/AVFoundation.h>

// 编译生产 helper 原文；只有 Logos 安装入口和音频驱动被隔离。
void DYPlusAudioVisualizerLayout(__unused UIView *view) {}
void DYPlusTestHostTheme(BOOL light);
@implementation AWELivePreStream4LayerContainerView
@end
@implementation AWELiveNewPreStreamViewController
@end
@implementation AFDCancelMuteAwemeView
@end
@interface AWELiveCancelMuteAwemeView : UIView @end
@implementation AWELiveCancelMuteAwemeView @end
@interface IESLiveStackView : UIStackView @end
@implementation IESLiveStackView @end
@interface DYPlusTestLivePlugin : NSObject
@property(nonatomic,strong) UIView *roomContainerView;
@end
@implementation DYPlusTestLivePlugin @end
static NSUInteger measurementReads;
@interface DYPlusMeasurementLeaf : UIView
@property(nonatomic,weak) UIView *reenterRoot;
@end
@implementation DYPlusMeasurementLeaf
- (id)text {measurementReads++;if (self.reenterRoot) DYPlusScheduleFullscreenInformation(self.reenterRoot);return nil;}
@end

@interface DYPlusTestMetalSource : UIView
@property(nonatomic, strong) id<MTLCommandQueue> queue;
- (void)renderBlue:(BOOL)blue;
@end
@implementation DYPlusTestMetalSource
+ (Class)layerClass { return CAMetalLayer.class; }
- (void)renderBlue:(BOOL)blue {
    CAMetalLayer *layer=(id)self.layer;
    if (!layer.device) {layer.device=MTLCreateSystemDefaultDevice();layer.pixelFormat=MTLPixelFormatBGRA8Unorm;self.queue=[layer.device newCommandQueue];}
    layer.drawableSize=CGSizeMake(MAX(1,self.bounds.size.width),MAX(1,self.bounds.size.height));
    id<CAMetalDrawable> drawable=[layer nextDrawable];
    if (!drawable) {printf("METAL DRAWABLE: unavailable\n");fflush(stdout);return;}
    MTLRenderPassDescriptor *pass=[MTLRenderPassDescriptor renderPassDescriptor];
    pass.colorAttachments[0].texture=drawable.texture;pass.colorAttachments[0].loadAction=MTLLoadActionClear;pass.colorAttachments[0].storeAction=MTLStoreActionStore;
    pass.colorAttachments[0].clearColor=blue ? MTLClearColorMake(0,0.3,1,1) : MTLClearColorMake(1,0,0.1,1);
    id<MTLCommandBuffer> buffer=[self.queue commandBuffer];
    [[buffer renderCommandEncoderWithDescriptor:pass] endEncoding];[buffer presentDrawable:drawable];[buffer commit];[buffer waitUntilCompleted];
    printf("METAL FRAME: %s status=%lu error=%s\n",blue ? "blue" : "red",(unsigned long)buffer.status,buffer.error.description.UTF8String ?: "none");fflush(stdout);
}
@end
@implementation AWEElementStackView
@end
@interface DYPlusTestStableView : UIView
@end
@implementation DYPlusTestStableView
- (void)setFrame:(CGRect)frame {
    [super setFrame:DYPlusInformationFrameForHostWrite(self,frame)];
    DYPlusInformationDidWriteGeometry(self);
    DYPlusLiveInformationDidWriteGeometry(self);
}
- (void)setTransform:(CGAffineTransform)transform {
    [super setTransform:DYPlusInformationTransformForHostWrite(self,transform)];
    DYPlusInformationDidWriteGeometry(self);
    DYPlusLiveInformationDidWriteGeometry(self);
}
- (void)setCenter:(CGPoint)center { [super setCenter:DYPlusInformationCenterForHostWrite(self,center)]; DYPlusInformationDidWriteGeometry(self); }
- (void)setBounds:(CGRect)bounds { [super setBounds:bounds]; DYPlusInformationDidWriteGeometry(self); }
@end
@interface DYPlusTestStableStack : AWEElementStackView
@end
@implementation DYPlusTestStableStack
- (void)setFrame:(CGRect)frame {
    [super setFrame:DYPlusInformationFrameForHostWrite(self,frame)];
    DYPlusInformationDidWriteGeometry(self);
    DYPlusLiveInformationDidWriteGeometry(self);
}
- (void)setTransform:(CGAffineTransform)transform {
    [super setTransform:DYPlusInformationTransformForHostWrite(self,transform)];
    DYPlusInformationDidWriteGeometry(self);
    DYPlusLiveInformationDidWriteGeometry(self);
}
- (void)setCenter:(CGPoint)center { [super setCenter:DYPlusInformationCenterForHostWrite(self,center)]; DYPlusInformationDidWriteGeometry(self); }
- (void)setBounds:(CGRect)bounds { [super setBounds:bounds]; DYPlusInformationDidWriteGeometry(self); }
@end
@interface YYLabel : UIView
@property(nonatomic, copy) NSString *text;
@end
@implementation YYLabel
@end
static NSUInteger liveTextReads;
@interface DYPlusTestCountingText : UIView
@property(nonatomic) BOOL reenter;
@end
@implementation DYPlusTestCountingText
- (NSString *)text {
    liveTextReads++;
    if (self.reenter) DYPlusLiveRefreshForInteractionView(self);
    return @"直播底部测试信息";
}
@end
@interface AWELivePreStreamView : UIView
@end
@implementation AWELivePreStreamView
@end
@implementation TTMetalView
@end
@implementation AWELandscapeFeedEntryView
@end
@interface DYPlusTestLinkedLiveController : AWELiveNewPreStreamViewController
@property(nonatomic, strong) UIViewController *interactionController;
@end
@implementation DYPlusTestLinkedLiveController
@end
@implementation AWEAwemeDetailTableView
@end
@implementation AWEAwemeDetailTableViewController
@end
@implementation AWEDPlayerViewController_Merge
@dynamic contentView, model, hasInlandscape;
@end
@implementation AWEPlayVideoViewController
@dynamic model, playerBackgroundView;
@end
@implementation AWEPlayInteractionViewController
@dynamic view;
@end
@implementation AWEFeedRelatedSearchTipView
@dynamic superview, hidden;
@end
@implementation AWEPlayInteractionSearchAnchorView
@end
@implementation AFDFastSpeedView
@end
@interface AWEFeedBottomBarRelatedSearchTipView : UIView
@end
@implementation AWEFeedBottomBarRelatedSearchTipView
@end
@interface AWEFeedSameStyleShootView : UIView
@end
@implementation AWEFeedSameStyleShootView
@end
@interface DYPlusTestFastSpeedView : AFDFastSpeedView
@property(nonatomic, strong) UILabel *bottomTextView;
@property(nonatomic, strong) UILabel *bottomSpeedTextView;
@property(nonatomic, strong) UIView *bottomBackGroundView;
@property(nonatomic, strong) UIView *bottomBlackView;
@end
@implementation DYPlusTestFastSpeedView
@end
@interface DYPlusTestNamedPlayInteractionViewController : AWEPlayInteractionViewController
@property(nonatomic, strong) UIView *leftContainerView;
@property(nonatomic, strong) UIView *bottomContainerView;
@property(nonatomic, strong) UIView *rightContainerView;
@end
@implementation DYPlusTestNamedPlayInteractionViewController
@end
@interface DYPlusTestLiveModel : NSObject
@property(nonatomic) BOOL isLive;
@property(nonatomic,strong) id room;
@end
@implementation DYPlusTestLiveModel
@end
@interface DYPlusTestModelPlayInteraction : DYPlusTestNamedPlayInteractionViewController
@property(nonatomic,strong) DYPlusTestLiveModel *model;
@end
@implementation DYPlusTestModelPlayInteraction
@end
@interface DYPlusTestNamedLiveContainer : AWELivePreStream4LayerContainerView
@property(nonatomic, strong) UIView *leftContainer;
@property(nonatomic, strong) UIView *bottomContainer;
@end
@implementation DYPlusTestNamedLiveContainer
@end
@implementation AWEDPlayerProgressContainerView
@end
@implementation AWEStoryProgressContainerView
@end
@interface AWEGCPAlbumProgressContainer : DYPlusTestStableView @end
@implementation AWEGCPAlbumProgressContainer @end
@interface AWEGCPAlbumProgressView : UIView @end
@implementation AWEGCPAlbumProgressView @end
@interface DYPlusTestCommerceView : UIView @end
@implementation DYPlusTestCommerceView
- (void)setFrame:(CGRect)frame { [super setFrame:DYPlusCommerceViewportFrame(self,frame)]; }
@end
@implementation AWEStoryContainerCollectionView
@end
@interface DYPlusTestStoryViewController : UIViewController
@end
@implementation DYPlusTestStoryViewController
@end
@interface DYPlusTestMetadataPlayer : UIViewController
@property(nonatomic, strong) id model;
@end
@implementation DYPlusTestMetadataPlayer
@end
@interface DYPlusTestVideoFeedSource : NSObject <UITableViewDataSource, UITableViewDelegate>
@property(nonatomic, strong) UITableViewCell *cell;
@property(nonatomic, strong) UITableViewCell *secondCell;
@property(nonatomic) CGFloat nativeHeight;
@end
@implementation DYPlusTestVideoFeedSource
- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section { return self.secondCell ? 2 : 1; }
- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    return path.row == 0 ? self.cell : self.secondCell;
}
- (CGFloat)tableView:(UITableView *)table heightForRowAtIndexPath:(NSIndexPath *)index {
    CGFloat full=DYPlusFullscreenPageHeight(table);
    return full>0 ? full : self.nativeHeight;
}
@end
@interface AWEUserHomeViewController : UIViewController
@end
@implementation AWEUserHomeViewController
@end

@interface DYPlusTestFeedController : UITabBarController
@property(nonatomic) NSUInteger captureCount;
@property(nonatomic) NSUInteger pageCount;
@end
@implementation DYPlusTestFeedController
- (void)plusTabBarButtonDidClick:(id)button { self.captureCount++; }
- (void)tabBarButtonDidTouchUpInside:(id)button gestureRecognizer:(id)gesture { self.pageCount++; }
@end
@interface DYPlusTestTabBar : DYPlusNavigationTabBar
@property(nonatomic, weak) UIViewController *hostController;
@end
@implementation DYPlusTestTabBar
- (UIResponder *)nextResponder { return self.hostController ?: [super nextResponder]; }
@end

static NSUInteger layoutChecks;
static void LayoutCheck(NSString *name, BOOL success) {
    layoutChecks++;
    printf("layout-%s: %s\n", name.UTF8String, success ? "PASS" : "FAIL");
    fflush(stdout);
    if (!success) exit(1);
}
static void DYPlusDrainContrast(DYPlusTabForegroundSampler *sample) {
    NSDate *deadline=[NSDate dateWithTimeIntervalSinceNow:1.2];
    while ((sample.pendingApply || gContrastBatchPending) && deadline.timeIntervalSinceNow>0)
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
}
static AWEElementStackView *TextStack(CGRect frame) {
    AWEElementStackView *stack = [[AWEElementStackView alloc] initWithFrame:frame];
    UILabel *label = [[UILabel alloc] initWithFrame:stack.bounds];
    label.text = @"@直播作者\n直播标题";
    label.numberOfLines = 0;
    [stack addSubview:label];
    return stack;
}
static BOOL ClearsBar(UIView *view) {
    CGFloat bottom = CGRectGetMaxY([view convertRect:view.bounds toView:view.window]);
    CGFloat top = CGRectGetMinY([gPlatter convertRect:gPlatter.bounds toView:view.window]);
    return fabs(bottom - (top-2)) < 0.5;
}

// 在测试宿主里安装与生产 Logos 相同的布局驱动，包含 UIKit 下一轮布局回调。
static void DYPlusTestFeedLayout(UIView *view, SEL selector) {
    struct objc_super parent = { view, UITableView.class };
    ((void (*)(struct objc_super *, SEL))objc_msgSendSuper)(&parent, selector);
    DYPlusRefreshFullscreenFeedLayout(view);
}
static void DYPlusTestFeedSetFrame(UIView *view, SEL selector, CGRect frame) {
    struct objc_super parent = { view, UITableView.class };
    ((void (*)(struct objc_super *, SEL, CGRect))objc_msgSendSuper)(&parent, selector, DYPlusFullscreenFeedFrame(view, frame));
}

void DYPlusRunLayoutRegression(UIWindow *window) {
    if (@available(iOS 26.0, *)) {
        Class homeTableClass = NSClassFromString(@"AWEFeedTableView");
        if (!homeTableClass) {
            homeTableClass = objc_allocateClassPair(UITableView.class, "AWEFeedTableView", 0);
            class_addMethod(homeTableClass, @selector(layoutSubviews), (IMP)DYPlusTestFeedLayout,
                method_getTypeEncoding(class_getInstanceMethod(UITableView.class, @selector(layoutSubviews))));
            class_addMethod(homeTableClass, @selector(setFrame:), (IMP)DYPlusTestFeedSetFrame,
                method_getTypeEncoding(class_getInstanceMethod(UITableView.class, @selector(setFrame:))));
            objc_registerClassPair(homeTableClass);
        }
        NSUserDefaults *preferences = NSUserDefaults.standardUserDefaults;
        id oldFullscreen = [preferences objectForKey:@"DYYYisEnableFullScreen"];
        [preferences setBool:NO forKey:@"DYYYisEnableFullScreen"];
        DYPlusConfigCacheInvalidate();
        UIView *host = [[UIView alloc] initWithFrame:window.bounds];
        [window addSubview:host];
        CGFloat nativeHeight = host.bounds.size.height - 83;
        UITableView *table = [[homeTableClass alloc] initWithFrame:CGRectMake(0, 0, host.bounds.size.width, nativeHeight)
                                                            style:UITableViewStylePlain];
        table.rowHeight = nativeHeight;
        CGFloat originalEstimate = table.estimatedRowHeight;
        table.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
        table.backgroundColor = UIColor.blackColor;
        [host addSubview:table];
        DYPlusTestVideoFeedSource *source = [DYPlusTestVideoFeedSource new];
        source.nativeHeight = nativeHeight;
        source.cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
        source.secondCell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
        table.dataSource = source;
        table.delegate = source;
        [table reloadData];
        [table layoutIfNeeded];
        AWEDPlayerViewController_Merge *player = [AWEDPlayerViewController_Merge new];
        player.view.frame = table.bounds;
        [source.cell.contentView addSubview:player.view];
        AWEPlayVideoViewController *videoController = [AWEPlayVideoViewController new];
        [player addChildViewController:videoController];
        videoController.view.frame = player.view.bounds;
        [player.view addSubview:videoController.view];
        [videoController didMoveToParentViewController:player];
        UILabel *caption = [[UILabel alloc] initWithFrame:CGRectMake(12, nativeHeight - 60, 200, 40)];
        [source.cell.contentView addSubview:caption];
        CGRect originalCaption = caption.frame;
        CGRect originalTable = table.frame;
        table.contentOffset = CGPointMake(0, nativeHeight);
        [preferences setBool:YES forKey:@"DYYYisEnableFullScreen"];
        DYPlusConfigCacheInvalidate();
        table.frame = DYPlusFullscreenFeedFrame(table, table.frame);
        DYPlusRefreshFullscreenFeedLayout(table);
        printf("fullscreen-sync-readiness: window=%d busy=%d tracking=%d decelerating=%d\n", table.window != nil,
            table.hasUncommittedUpdates, table.tracking, table.decelerating);
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.1]];
        DYPlusRefreshFullscreenFeedLayout(table);
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.1]];
        CGFloat fullHeight = host.bounds.size.height;
        LayoutCheck(@"restored-immersive-viewport-covers-window", table.bounds.size.height == fullHeight);
        CGRect first = [table rectForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0]];
        CGRect second = [table rectForRowAtIndexPath:[NSIndexPath indexPathForRow:1 inSection:0]];
        printf("fullscreen-paging-geometry: viewport=%g first=%s second=%s offset=%g\n", (double)fullHeight,
            NSStringFromCGRect(first).UTF8String, NSStringFromCGRect(second).UTF8String, (double)table.contentOffset.y);
        fflush(stdout);
        LayoutCheck(@"real-fullscreen-cached-rows-match-paging", first.size.height == fullHeight && second.origin.y == fullHeight
            && second.size.height == fullHeight);
        LayoutCheck(@"real-fullscreen-retains-current-page", fabs(table.contentOffset.y - fullHeight) < 0.5);
        for (NSUInteger i=0; i<100; i++) {
            table.frame = DYPlusFullscreenFeedFrame(table, originalTable);
            DYPlusRefreshFullscreenFeedLayout(table);
        }
        LayoutCheck(@"real-fullscreen-100-native-frame-writes-no-jump", fabs(table.contentOffset.y - fullHeight) < 0.5);
        LayoutCheck(@"real-fullscreen-no-renderer-reparent", videoController.view.superview == player.view && host.subviews.count == 1);
        LayoutCheck(@"real-fullscreen-caption-not-scaled", CGRectEqualToRect(caption.frame, originalCaption) && CGAffineTransformIsIdentity(caption.transform));
        UIView *canvas = [[UIView alloc] initWithFrame:CGRectMake(0, 0, table.bounds.size.width, fullHeight)];
        [source.secondCell.contentView addSubview:canvas];
        UIView *renderer = [[UIView alloc] initWithFrame:canvas.bounds];
        [canvas addSubview:renderer];
        renderer.bounds=CGRectMake(0,0,9,16);
        CGRect portrait = DYPlusVideoPresentationFrame(renderer,canvas.bounds);
        renderer.bounds=CGRectMake(0,0,16,9);
        CGRect landscape = DYPlusVideoPresentationFrame(renderer,canvas.bounds);
        LayoutCheck(@"real-fullscreen-portrait-aspect-preserved", fabs(portrait.size.width / portrait.size.height - 9.0 / 16.0) < 0.001);
        LayoutCheck(@"standard-portrait-fills-full-height-no-top-bottom-bars", fabs(portrait.size.height-fullHeight) < 0.5
            && portrait.origin.y == 0 && portrait.origin.x < 0);
        renderer.bounds=CGRectMake(0,0,4,5);
        CGRect shortPortrait = DYPlusVideoPresentationFrame(renderer,canvas.bounds);
        LayoutCheck(@"portrait-fullscreen-preserves-source-ratio", CGRectContainsRect(shortPortrait, canvas.bounds)
            && fabs(shortPortrait.size.width/shortPortrait.size.height-0.8) < 0.001);
        renderer.bounds=CGRectMake(0,0,9,22);
        CGRect tallPortrait = DYPlusVideoPresentationFrame(renderer,canvas.bounds);
        LayoutCheck(@"tall-video-never-spills-into-next-page", CGRectContainsRect(canvas.bounds, tallPortrait));
        LayoutCheck(@"real-fullscreen-landscape-contained-no-crop", CGRectContainsRect(canvas.bounds, landscape)
            && fabs(landscape.size.width / landscape.size.height - 16.0 / 9.0) < 0.001);
        CGPoint center = DYPlusAspectFitVideoCenter(renderer, CGPointMake(10, 20));
        for (NSUInteger i=0; i<100; i++) center = DYPlusAspectFitVideoCenter(renderer, center);
        LayoutCheck(@"real-fullscreen-absolute-center-no-accumulation", CGPointEqualToPoint(center,CGPointMake(10,20)));
        DYPlusTestMetadataPlayer *metadata = [DYPlusTestMetadataPlayer new];
        metadata.model = @{ @"video": @{ @"width":@1080, @"height":@1920 } };
        metadata.view.frame = canvas.bounds;
        [source.secondCell.contentView addSubview:metadata.view];
        UIView *nativePlayer = [[UIView alloc] initWithFrame:CGRectMake(0,-30,canvas.bounds.size.width,nativeHeight)];
        [metadata.view addSubview:nativePlayer];
        CGRect playerInput = nativePlayer.frame;
        nativePlayer.frame = DYPlusFullscreenPlayerFrame(nativePlayer, playerInput);
        LayoutCheck(@"native-player-frame-keeps-host-crop-matrix", CGRectEqualToRect(nativePlayer.frame, playerInput));
        UIView *nativeRenderer = [[UIView alloc] initWithFrame:nativePlayer.bounds];
        [nativePlayer addSubview:nativeRenderer];
        nativeRenderer.bounds=CGRectMake(0,0,1080,1920);
        CGRect sourceFrame = DYPlusVideoPresentationFrame(nativeRenderer,metadata.view.bounds);
        LayoutCheck(@"source-metadata-not-old-viewport-decides-video-ratio", fabs(sourceFrame.size.width/sourceFrame.size.height-9.0/16) < 0.001);
        metadata.model = @{ @"video": @{ @"width":@1920, @"height":@1080 } };
        CGRect landscapeCanvas = DYPlusFullscreenPlayerFrame(nativePlayer, playerInput);
        LayoutCheck(@"landscape-player-uses-fullscreen-canvas", CGRectEqualToRect(landscapeCanvas, playerInput));
        nativeRenderer.bounds=CGRectMake(0,0,1920,1080);
        CGRect landscapeSource = DYPlusVideoPresentationFrame(nativeRenderer,metadata.view.bounds);
        LayoutCheck(@"landscape-source-centered-without-changing-ratio", CGRectContainsRect(metadata.view.bounds, landscapeSource)
            && fabs(CGRectGetMidY(landscapeSource)-CGRectGetMidY(metadata.view.bounds)) < 0.5
            && fabs(landscapeSource.size.width/landscapeSource.size.height-16.0/9) < 0.001);
        metadata.model = @{ @"video": @{ @"width":@1080, @"height":@1920 } };
        DYPlusSetMediaLayoutSuspended(YES);
        LayoutCheck(@"comment-transition-player-layout-untouched", CGRectEqualToRect(DYPlusFullscreenPlayerFrame(nativePlayer,playerInput),playerInput)
            && CGRectEqualToRect(DYPlusAspectFitVideoFrame(nativeRenderer,playerInput),playerInput));
        DYPlusSetMediaLayoutSuspended(NO);
        metadata.view.transform = CGAffineTransformMakeScale(0.8,0.8);
        LayoutCheck(@"pinch-and-ancestor-scale-not-overridden", CGRectEqualToRect(DYPlusAspectFitVideoFrame(nativeRenderer,playerInput),playerInput));
        metadata.view.transform=CGAffineTransformIdentity;
        CGRect decoderFrame=CGRectMake(0,40,402,714);
        CGPoint decoderCenter=CGPointMake(201,397);
        BOOL untouched=YES;
        for (NSUInteger i=0;i<100;i++) {
            metadata.model=@{@"video":@{@"width":@(i%2 ? 1920 : 1080),@"height":@(i%2 ? 1080 : 1920)}};
            untouched &= CGRectEqualToRect(DYPlusAspectFitVideoFrame(nativeRenderer,decoderFrame),decoderFrame)
                && CGPointEqualToPoint(DYPlusAspectFitVideoCenter(nativeRenderer,decoderCenter),decoderCenter);
        }
        LayoutCheck(@"metadata-and-layout-repeats-cannot-stretch-renderer",untouched);
        [metadata.view removeFromSuperview];
        TTMetalView *actualMedia=[[TTMetalView alloc] initWithFrame:CGRectMake(0,0,table.bounds.size.width,table.bounds.size.width*16/9)];
        [source.secondCell.contentView addSubview:actualMedia];
        CGRect nativeMedia=actualMedia.frame;
        UIView *mediaParent=actualMedia.superview;
        BOOL nativeFeedClip=table.clipsToBounds;
        actualMedia.frame=DYPlusAspectFitVideoFrame(actualMedia,actualMedia.frame);
        LayoutCheck(@"renderer-frame-never-resized-after-host-render-matrix", CGRectEqualToRect(actualMedia.frame,nativeMedia));
        LayoutCheck(@"immersive-preserves-media-hierarchy-and-native-clipping", actualMedia.superview==mediaParent
            && table.clipsToBounds==nativeFeedClip && source.secondCell.layer.zPosition==0
            && fabs(table.contentOffset.y-fullHeight)<0.5 && CGRectEqualToRect(caption.frame,originalCaption));
        DYPlusSetMediaLayoutSuspended(YES);
        LayoutCheck(@"comment-media-layout-stays-native-without-paging-height-switch", CGRectEqualToRect(DYPlusAspectFitVideoFrame(actualMedia,nativeMedia),nativeMedia)
            && fabs(DYPlusFullscreenPageHeight(table)-fullHeight)<0.5);
        DYPlusSetMediaLayoutSuspended(NO);
        [actualMedia removeFromSuperview];

        UITabBarController *tabs = [UITabBarController new];
        AWEPlayInteractionViewController *interaction = [AWEPlayInteractionViewController new];
        tabs.viewControllers = @[interaction];
        tabs.tabBar.frame = CGRectMake(0, fullHeight - 83, table.bounds.size.width, 83);
        [host addSubview:tabs.tabBar];
        interaction.view.frame = canvas.bounds;
        [source.secondCell.contentView addSubview:interaction.view];
        AWEElementStackView *description = TextStack(CGRectMake(12, fullHeight - 204, 280, 164));
        AWEElementStackView *related = TextStack(CGRectMake(0, fullHeight - 40, table.bounds.size.width, 40));
        AWEElementStackView *right = TextStack(CGRectMake(320, fullHeight - 450, 80, 410));
        [interaction.view addSubview:description];
        [interaction.view addSubview:related];
        [interaction.view addSubview:right];
        CGRect relatedNative = related.frame, descriptionNative = description.frame;
        CGFloat spacing = CGRectGetMinY(related.frame) - CGRectGetMaxY(description.frame);
        DYPlusRefreshFullscreenInformation(interaction.view);
        LayoutCheck(@"real-fullscreen-related-search-above-bar", fabs(CGRectGetMaxY(related.frame) - (nativeHeight-2)) < 0.5);
        LayoutCheck(@"real-fullscreen-caption-above-related-search", CGRectGetMaxY(description.frame) <= CGRectGetMinY(related.frame));
        LayoutCheck(@"real-fullscreen-information-spacing-preserved", fabs(CGRectGetMinY(related.frame) - CGRectGetMaxY(description.frame) - spacing) < 0.5);
        LayoutCheck(@"real-fullscreen-whole-interaction-not-resized", interaction.view.bounds.size.height == fullHeight);
        related.frame=DYPlusInformationFrameForHostWrite(related,CGRectOffset(relatedNative,0,25));
        DYPlusInformationDidWriteGeometry(related);
        LayoutCheck(@"information-host-frame-write-cannot-cross-bar-before-refresh",CGRectGetMaxY(related.frame)<=nativeHeight-2+0.5);
        DYPlusRefreshFullscreenInformation(interaction.view);

        CGAffineTransform lifted = related.transform;
        for (NSUInteger i=0; i<100; i++) DYPlusRefreshFullscreenInformation(interaction.view);
        LayoutCheck(@"real-fullscreen-information-100-layouts-no-drift", CGAffineTransformEqualToTransform(lifted, related.transform));
        for (NSUInteger i=0; i<100; i++) {
            related.frame = relatedNative;
            description.frame = descriptionNative;
            DYPlusRefreshFullscreenInformation(interaction.view);
        }
        LayoutCheck(@"real-fullscreen-information-host-frame-rewrites-no-drift", fabs(CGRectGetMaxY(related.frame) - (nativeHeight-2)) < 0.5);
        DYPlusPrepareFullscreenInformationLayout(description);
        description.transform = CGAffineTransformMakeScale(0.8, 0.8);
        DYPlusRefreshFullscreenInformation(interaction.view);
        LayoutCheck(@"real-fullscreen-user-caption-scale-retained", fabs(description.transform.a - 0.8) < 0.001);
        DYPlusPrepareFullscreenInformationLayout(interaction.view);
        related.hidden = YES;
        description.transform = CGAffineTransformIdentity;
        description.frame = CGRectMake(12, fullHeight-340, 280, 110);
        ((UIView *)description.subviews.firstObject).frame = description.bounds;
        DYPlusRefreshFullscreenInformation(interaction.view);
        LayoutCheck(@"high-caption-keeps-native-position", fabs(CGRectGetMaxY(description.frame)-(fullHeight-230)) < 0.5);
        UIView *actualPlatter = [[UIView alloc] initWithFrame:CGRectMake(20,12,table.bounds.size.width-40,62)];
        [tabs.tabBar addSubview:actualPlatter];
        DYPlusSetFeedBottomOverlay(actualPlatter);
        LayoutCheck(@"window-context-finds-visible-floating-platter",DYPlusFeedBottomBoundaryView(window)==actualPlatter);
        DYPlusRememberFeedBottomBoundary(window);

        DYPlusRefreshFeedInformationOverlays();
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
        CGFloat actualBoundary = nativeHeight+12-2;
        LayoutCheck(@"information-above-floating-platter-is-not-pulled-down", CGRectGetMaxY(description.frame)<=actualBoundary);
        table.contentOffset = CGPointMake(0,fullHeight*0.65);
        DYPlusRefreshFullscreenInformation(interaction.view);
        LayoutCheck(@"swiping-does-not-pin-caption-to-screen-or-jump", fabs(CGRectGetMaxY(description.frame)-(fullHeight-230)) < 0.5);
        table.contentOffset = CGPointMake(0,fullHeight);
        related.hidden = NO;
        UIView *wrapper = [[UIView alloc] initWithFrame:interaction.view.bounds];
        [interaction.view addSubview:wrapper];
        DYPlusPrepareFullscreenInformationLayout(interaction.view);
        [related removeFromSuperview];
        [wrapper addSubview:related];
        related.frame = CGRectMake(0,fullHeight-52,table.bounds.size.width,36);
        ((UIView *)related.subviews.firstObject).frame = related.bounds;
        AWEDPlayerProgressContainerView *progress = [[AWEDPlayerProgressContainerView alloc] initWithFrame:CGRectMake(0,fullHeight-12,table.bounds.size.width,8)];
        UIView *line = [[UIView alloc] initWithFrame:CGRectMake(10,3,table.bounds.size.width-20,2)];
        line.backgroundColor=UIColor.whiteColor;
        [progress addSubview:line];
        [wrapper addSubview:progress];
        DYPlusRefreshFullscreenInformation(interaction.view);
        CGRect lineRect = [line convertRect:line.bounds toView:interaction.view];
        LayoutCheck(@"nested-progress-line-not-empty-wrapper-aligned", fabs(CGRectGetMaxY(lineRect)-actualBoundary) < 0.5);
        LayoutCheck(@"caption-search-progress-packed-in-order", CGRectGetMaxY(description.frame) <= CGRectGetMinY(related.frame)
            && CGRectGetMaxY(related.frame) <= CGRectGetMinY(lineRect));
        progress.hidden = YES;
        DYPlusRefreshFullscreenInformation(interaction.view);
        LayoutCheck(@"hidden-progress-no-placeholder", fabs(CGRectGetMaxY(related.frame)-actualBoundary) < 0.5);
        [progress removeFromSuperview];
        AWEElementStackView *albumInfo=TextStack(CGRectMake(12,fullHeight-180,table.bounds.size.width-24,150));
        [interaction.view addSubview:albumInfo];
        AWEGCPAlbumProgressContainer *albumProgress=[[AWEGCPAlbumProgressContainer alloc] initWithFrame:CGRectMake(0,90,albumInfo.bounds.size.width,4)];
        AWEGCPAlbumProgressView *albumLine=[[AWEGCPAlbumProgressView alloc] initWithFrame:albumProgress.bounds];
        [albumProgress addSubview:albumLine];[albumInfo addSubview:albumProgress];
        DYPlusRefreshFullscreenInformation(interaction.view);
        CGRect albumLineRect=[albumLine convertRect:albumLine.bounds toView:interaction.view];
        CGRect albumTextRect=[albumInfo.subviews.firstObject convertRect:albumInfo.subviews.firstObject.bounds toView:interaction.view];
        LayoutCheck(@"album-progress-inside-author-container-does-not-cross-text",CGRectGetMaxY(albumTextRect)<=CGRectGetMinY(albumLineRect)-4+0.5
            && fabs(CGRectGetMaxY(albumLineRect)-actualBoundary)<0.5);
        for (NSUInteger i=0;i<100;i++) DYPlusRefreshFullscreenInformation(interaction.view);
        LayoutCheck(@"nested-album-progress-remains-stable-after-100-refreshes",CGRectEqualToRect(albumLineRect,[albumLine convertRect:albumLine.bounds toView:interaction.view]));
        for (NSUInteger i=0;i<20;i++) {
            albumProgress.frame=CGRectMake(0,(i%2)?50:120,albumInfo.bounds.size.width,4);
            CGRect rewritten=[albumLine convertRect:albumLine.bounds toView:interaction.view];
            LayoutCheck(@"album-host-frame-write-stays-at-anchor-before-next-layout",fabs(CGRectGetMaxY(rewritten)-actualBoundary)<0.5);
        }
        [albumInfo removeFromSuperview];
        DYPlusTestCommerceView *commerce=[[DYPlusTestCommerceView alloc] initWithFrame:interaction.view.bounds];
        [interaction.view addSubview:commerce];CGRect nativeCommerce=commerce.frame;
        DYPlusScheduleCommerceViewport(commerce);
        LayoutCheck(@"commerce-viewport-change-is-deferred",CGRectEqualToRect(commerce.frame,nativeCommerce));
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
        LayoutCheck(@"commerce-controls-viewport-ends-above-floating-tab",fabs(CGRectGetMaxY(commerce.frame)-actualBoundary)<0.5
            && commerce.frame.size.width==nativeCommerce.size.width && CGAffineTransformIsIdentity(commerce.transform));
        UIView *dynamicTemplate=[[UIView alloc] initWithFrame:commerce.bounds];[commerce addSubview:dynamicTemplate];
        LayoutCheck(@"commerce-native-template-resize-enabled-only-in-managed-card",DYPlusCommerceViewportNeedsReflow(dynamicTemplate)
            && !DYPlusCommerceViewportNeedsReflow(interaction.view));
        CGRect fittedCommerce=commerce.frame;
        for (NSUInteger i=0;i<100;i++) commerce.frame=nativeCommerce;
        LayoutCheck(@"commerce-host-layout-rewrites-do-not-oscillate",CGRectEqualToRect(commerce.frame,fittedCommerce));
        [preferences setBool:NO forKey:@"DYYYisEnableFullScreen"];[preferences setBool:NO forKey:@"DYYYGlassTabBar"];DYPlusConfigCacheInvalidate();
        commerce.frame=commerce.frame;
        LayoutCheck(@"disabled-commerce-viewport-restores-original-host-frame",CGRectEqualToRect(commerce.frame,nativeCommerce));
        LayoutCheck(@"disabled-commerce-stops-forcing-template-resize",!DYPlusCommerceViewportNeedsReflow(dynamicTemplate));
        [preferences setBool:YES forKey:@"DYYYisEnableFullScreen"];DYPlusConfigCacheInvalidate();
        [commerce removeFromSuperview];
        DYPlusTestCommerceView *offsetCard=[[DYPlusTestCommerceView alloc] initWithFrame:CGRectMake(12,fullHeight*0.55,table.bounds.size.width-24,fullHeight*0.45)];
        [interaction.view addSubview:offsetCard];
        DYPlusScheduleCommerceViewport(offsetCard);
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
        LayoutCheck(@"inset-lower-commerce-card-clears-bar-without-moving-origin",fabs(CGRectGetMaxY(offsetCard.frame)-actualBoundary)<0.5
            && fabs(offsetCard.frame.origin.y-fullHeight*0.55)<0.5);
        CGRect beforeBarMove=offsetCard.frame;
        actualPlatter.frame=CGRectOffset(actualPlatter.frame,0,-10);
        DYPlusRefreshFeedInformationOverlays();
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
        LayoutCheck(@"commerce-viewport-follows-bar-boundary-change",fabs(offsetCard.frame.size.height-beforeBarMove.size.height+10)<0.5);
        actualPlatter.frame=CGRectOffset(actualPlatter.frame,0,10);
        [offsetCard removeFromSuperview];
        [related removeFromSuperview];
        [interaction.view addSubview:related];
        [wrapper removeFromSuperview];
        DYPlusSetFeedBottomOverlay(nil);
        tabs.tabBar.hidden = YES;
        DYPlusRefreshFullscreenInformation(interaction.view);
        LayoutCheck(@"hidden-bar-retains-known-information-anchor", !CGAffineTransformIsIdentity(related.transform));
        tabs.tabBar.hidden = NO;
        DYPlusRefreshFullscreenInformation(interaction.view);
        LayoutCheck(@"real-fullscreen-visible-bar-restores-information-boundary", fabs(CGRectGetMaxY(related.frame) - (nativeHeight-2)) < 0.5);
        DYPlusTestNamedPlayInteractionViewController *named = [DYPlusTestNamedPlayInteractionViewController new];
        [interaction addChildViewController:named];
        named.view.frame = interaction.view.bounds;
        [interaction.view addSubview:named.view];
        [named didMoveToParentViewController:interaction];
        named.leftContainerView = [[UIView alloc] initWithFrame:CGRectMake(12,fullHeight-150,280,100)];
        named.bottomContainerView = [[UIView alloc] initWithFrame:CGRectMake(12,fullHeight-35,280,32)];
        UILabel *namedAuthor = [[UILabel alloc] initWithFrame:CGRectMake(0,0,280,80)];
        namedAuthor.text = @"具名作者与文案";
        UILabel *namedBottom = [[UILabel alloc] initWithFrame:CGRectMake(0,0,280,20)];
        namedBottom.text = @"附加信息";
        [named.leftContainerView addSubview:namedAuthor];
        [named.bottomContainerView addSubview:namedBottom];
        [named.view addSubview:named.leftContainerView];
        [named.view addSubview:named.bottomContainerView];
        CGFloat nativeGap = CGRectGetMinY(named.bottomContainerView.frame) - CGRectGetMaxY(named.leftContainerView.frame) + 20;
        DYPlusRefreshFullscreenInformation(named.view);
        CGRect namedAuthorRect = [namedAuthor convertRect:namedAuthor.bounds toView:named.view];
        CGRect namedBottomRect = [namedBottom convertRect:namedBottom.bounds toView:named.view];
        LayoutCheck(@"documented-plain-containers-align-content-not-bottom-padding", fabs(CGRectGetMaxY(namedBottomRect)-(nativeHeight-2)) < 0.5);
        LayoutCheck(@"documented-containers-preserve-native-gap", fabs(CGRectGetMinY(namedBottomRect)-CGRectGetMaxY(namedAuthorRect)-nativeGap) < 0.5);
        LayoutCheck(@"documented-containers-never-scaled", named.leftContainerView.transform.a == 1 && named.bottomContainerView.transform.d == 1);
        NSMutableArray *wideLeaves=[NSMutableArray array];
        for (NSUInteger i=0;i<1500;i++) {
            UIView *leaf=[[DYPlusMeasurementLeaf alloc] initWithFrame:CGRectMake(0,0,2,2)];
            [named.leftContainerView addSubview:leaf];[wideLeaves addObject:leaf];
        }
        CGAffineTransform oldPlacement=named.leftContainerView.transform;measurementReads=0;
        DYPlusRefreshFullscreenInformation(named.view);
        LayoutCheck(@"wide-feed-measurement-is-bounded",measurementReads<800);
        LayoutCheck(@"partial-feed-measurement-keeps-placement",CGAffineTransformEqualToTransform(oldPlacement,named.leftContainerView.transform));
        for (UIView *leaf in wideLeaves) [leaf removeFromSuperview];
        DYPlusMeasurementLeaf *feedback=[[DYPlusMeasurementLeaf alloc] initWithFrame:CGRectMake(0,0,2,2)];
        feedback.reenterRoot=named.view;[named.leftContainerView addSubview:feedback];measurementReads=0;
        for (NSUInteger i=0;i<100;i++) DYPlusScheduleFullscreenInformation(named.view);
        LayoutCheck(@"layout-callback-burst-does-not-measure-inline",measurementReads==0);
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.08]];
        NSUInteger settledReads=measurementReads;
        LayoutCheck(@"layout-burst-is-coalesced",settledReads>0 && settledReads<30);
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.08]];
        LayoutCheck(@"measurement-feedback-does-not-requeue-itself",measurementReads==settledReads);
        [feedback removeFromSuperview];

        DYPlusPrepareFullscreenInformationLayout(named.view);
        [namedBottom removeFromSuperview];
        named.bottomContainerView.frame = CGRectMake(0,fullHeight-40,table.bounds.size.width,40);
        AWEPlayInteractionSearchAnchorView *search = [[AWEPlayInteractionSearchAnchorView alloc] initWithFrame:named.bottomContainerView.bounds];
        UILabel *searchText = [[UILabel alloc] initWithFrame:CGRectInset(search.bounds,12,9)];
        searchText.text = @"搜索推荐";
        [search addSubview:searchText];
        [named.bottomContainerView addSubview:search];
        named.rightContainerView = [[DYPlusTestStableStack alloc] initWithFrame:CGRectMake(320,fullHeight-320,80,280)];
        UILabel *stableRightLabel = [[UILabel alloc] initWithFrame:named.rightContainerView.bounds];
        stableRightLabel.text = @"右侧交互";
        [named.rightContainerView addSubview:stableRightLabel];
        [named.view addSubview:named.rightContainerView];
        CGRect nativeRight = named.rightContainerView.frame;
        DYPlusRefreshFullscreenInformation(named.view);
        CGRect searchRect = [search convertRect:search.bounds toView:named.view];
        LayoutCheck(@"search-background-padding-clears-bottom-bar",fabs(CGRectGetMaxY(searchRect)-(nativeHeight-2))<0.5);
        LayoutCheck(@"right-actions-avoid-search-inside-bottom-container", fabs(CGRectGetMaxY(named.rightContainerView.frame)-(CGRectGetMinY(searchRect)-8)) < 0.5);
        CGRect anchoredRight = named.rightContainerView.frame;
        DYPlusPrepareFullscreenInformationLayout(named.view);
        LayoutCheck(@"layout-prepare-never-resets-right-side-downward", CGRectEqualToRect(named.rightContainerView.frame,anchoredRight));
        [UIView animateWithDuration:0.2 animations:^{
            named.rightContainerView.transform = CGAffineTransformIdentity;
            LayoutCheck(@"native-transform-reset-keeps-right-anchor-immediately", CGRectEqualToRect(named.rightContainerView.frame,anchoredRight));
            named.rightContainerView.frame = nativeRight;
            LayoutCheck(@"native-frame-write-keeps-right-anchor-before-layout-finishes", CGRectEqualToRect(named.rightContainerView.frame,anchoredRight));
        }];
        CGAffineTransform avoided = named.rightContainerView.transform;
        for (NSUInteger i=0; i<100; i++) DYPlusRefreshFullscreenInformation(named.view);
        LayoutCheck(@"right-search-avoidance-100-refreshes-no-drift", CGAffineTransformEqualToTransform(avoided,named.rightContainerView.transform));
        CGRect beforeReturn=named.rightContainerView.frame;
        tabs.tabBar.hidden=YES;
        DYPlusRefreshFullscreenInformation(named.view);
        named.rightContainerView.frame=CGRectOffset(nativeRight,0,250);
        named.rightContainerView.center=CGPointMake(named.rightContainerView.center.x,named.rightContainerView.center.y+250);
        LayoutCheck(@"profile-return-hidden-bar-frame-and-center-never-flash-down", CGRectEqualToRect(named.rightContainerView.frame,beforeReturn));
        for (NSUInteger i=0;i<100;i++) DYPlusRefreshFeedInformationOverlays();
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
        LayoutCheck(@"profile-return-keeps-search-avoidance-during-hidden-bar", CGRectEqualToRect(named.rightContainerView.frame,beforeReturn));
        tabs.tabBar.hidden=NO;
        named.rightContainerView.frame=nativeRight;
        DYPlusRefreshFullscreenInformation(named.view);
        LayoutCheck(@"profile-return-visible-bar-settles-without-drift", CGRectEqualToRect(named.rightContainerView.frame,beforeReturn));
        search.hidden = YES;
        DYPlusRefreshFullscreenInformation(named.view);
        LayoutCheck(@"hidden-search-releases-right-action-space", fabs(CGRectGetMaxY(named.rightContainerView.frame)-(nativeHeight-8)) < 0.5);
        search.hidden = NO;
        search.alpha = 0;
        DYPlusRefreshFullscreenInformation(named.view);
        LayoutCheck(@"transparent-search-never-reserves-space", fabs(CGRectGetMaxY(named.rightContainerView.frame)-(nativeHeight-8)) < 0.5);
        search.alpha = 1;
        search.frame = CGRectMake(0,0,260,40);
        searchText.frame = search.bounds;
        DYPlusRefreshFullscreenInformation(named.view);
        LayoutCheck(@"nonoverlapping-search-does-not-lift-right-actions", fabs(CGRectGetMaxY(named.rightContainerView.frame)-(nativeHeight-8)) < 0.5);
        [search removeFromSuperview];
        AWEFeedBottomBarRelatedSearchTipView *newSearch = [[AWEFeedBottomBarRelatedSearchTipView alloc] initWithFrame:named.bottomContainerView.bounds];
        UILabel *newSearchText = [[UILabel alloc] initWithFrame:newSearch.bounds];
        newSearchText.text = @"新版搜索推荐";
        [newSearch addSubview:newSearchText];
        [named.bottomContainerView addSubview:newSearch];
        named.rightContainerView.hidden = YES;
        AWEFeedSameStyleShootView *shoot = [[AWEFeedSameStyleShootView alloc] initWithFrame:CGRectMake(320,fullHeight-70,80,60)];
        UILabel *shootText = [[UILabel alloc] initWithFrame:shoot.bounds];
        shootText.text = @"拍同款";
        [shoot addSubview:shootText];
        [named.view addSubview:shoot];
        DYPlusRefreshFullscreenInformation(named.view);
        searchRect = [newSearch convertRect:newSearch.bounds toView:named.view];
        LayoutCheck(@"standalone-same-style-button-avoids-new-search-bar", fabs(CGRectGetMaxY(shoot.frame)-(CGRectGetMinY(searchRect)-8)) < 0.5
            && shoot.bounds.size.width == 80 && shoot.bounds.size.height == 60 && shoot.transform.a == 1);
        [newSearch removeFromSuperview];
        DYPlusRefreshFeedInformationOverlays();
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
        LayoutCheck(@"removed-search-restores-standalone-action-boundary", fabs(CGRectGetMaxY(shoot.frame)-(nativeHeight-8)) < 0.5);
        BOOL stableRefresh=YES;
        for (NSUInteger i=0;i<100;i++) {
            DYPlusRefreshFeedInformationOverlays();
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
            stableRefresh&=fabs(CGRectGetMaxY(shoot.frame)-(nativeHeight-8))<0.5;
        }
        LayoutCheck(@"nested-information-global-refresh-order-stable-100-times", stableRefresh);
        UIView *collection=[[UIView alloc] initWithFrame:CGRectMake(0,0,table.bounds.size.width,40)];
        UILabel *collectionTitle=[[UILabel alloc] initWithFrame:collection.bounds];collectionTitle.text=@"合集 · 第14集";
        [collection addSubview:collectionTitle];[named.bottomContainerView addSubview:collection];
        AFDCancelMuteAwemeView *mute=[[AFDCancelMuteAwemeView alloc] initWithFrame:CGRectMake(330,fullHeight-68,60,60)];
        [named.view addSubview:mute];
        DYPlusRefreshFullscreenInformation(named.view);
        CGRect collectionRect=[collection convertRect:collection.bounds toView:named.view];
        CGRect muteRect=[mute convertRect:mute.bounds toView:named.view];
        LayoutCheck(@"cancel-mute-avoids-full-width-collection", CGRectGetMaxY(muteRect)+8<=CGRectGetMinY(collectionRect)+0.5);
        [mute removeFromSuperview];[collection removeFromSuperview];


        DYPlusTestFastSpeedView *fast = [[DYPlusTestFastSpeedView alloc] initWithFrame:named.view.bounds];
        [named.view addSubview:fast];
        fast.bottomBlackView = [[UIView alloc] initWithFrame:fast.bounds];
        [fast addSubview:fast.bottomBlackView];
        fast.bottomBackGroundView = [[DYPlusTestStableView alloc] initWithFrame:CGRectMake(110,fullHeight-45,180,34)];
        fast.bottomTextView = [[UILabel alloc] initWithFrame:CGRectMake(0,10,180,24)];
        fast.bottomTextView.text = @"2 倍速播放中";
        [fast.bottomBackGroundView addSubview:fast.bottomTextView];
        [fast addSubview:fast.bottomBackGroundView];
        fast.bottomSpeedTextView = [[UILabel alloc] initWithFrame:CGRectMake(140,fullHeight-43,120,28)];
        fast.bottomSpeedTextView.text = @"锁定 3 倍速";
        fast.bottomSpeedTextView.hidden = YES;
        [fast addSubview:fast.bottomSpeedTextView];
        CGRect originalFastLayer = fast.frame, originalMask = fast.bottomBlackView.frame;
        CGRect nativeSpeedBackdrop = fast.bottomBackGroundView.frame;
        DYPlusRefreshFastSpeedLayout(fast);
        CGRect speedRect = [fast.bottomTextView convertRect:fast.bottomTextView.bounds toView:named.view];
        LayoutCheck(@"fast-forward-caption-centers-in-bottom-bar-region", fabs(CGRectGetMidY(speedRect)-(nativeHeight+41.5)) < 0.5);
        LayoutCheck(@"fast-forward-fullscreen-layer-and-mask-not-moved", CGRectEqualToRect(fast.frame,originalFastLayer)
            && CGRectEqualToRect(fast.bottomBlackView.frame,originalMask) && CGAffineTransformIsIdentity(fast.bottomBlackView.transform));
        for (NSUInteger i=0; i<100; i++) {
            fast.bottomBackGroundView.frame = nativeSpeedBackdrop;
            DYPlusRefreshFastSpeedLayout(fast);
        }
        speedRect = [fast.bottomTextView convertRect:fast.bottomTextView.bounds toView:named.view];
        LayoutCheck(@"fast-forward-100-host-frame-writes-never-drift-to-screen-bottom", fabs(CGRectGetMidY(speedRect)-(nativeHeight+41.5)) < 0.5);
        for (NSNumber *height in @[@(nativeHeight),@(fullHeight),@(nativeHeight),@(fullHeight)]) {
            DYPlusPrepareFastSpeedLayout(fast);
            fast.frame = CGRectMake(0,0,table.bounds.size.width,height.doubleValue);
            fast.bottomBackGroundView.frame = CGRectMake(110,height.doubleValue-45,180,34);
            DYPlusRefreshFastSpeedLayout(fast);
            speedRect = [fast.bottomTextView convertRect:fast.bottomTextView.bounds toView:named.view];
            LayoutCheck(@"fast-forward-host-viewport-changes-keep-bottom-anchor", fabs(CGRectGetMidY(speedRect)-(nativeHeight+41.5)) < 0.5);
        }
        DYPlusPrepareFastSpeedLayout(fast);
        fast.center = CGPointMake(fast.center.x,fast.center.y+24);
        CGRect shiftedSpeedLayer = fast.frame;
        DYPlusRefreshFastSpeedLayout(fast);
        speedRect = [fast.bottomTextView convertRect:fast.bottomTextView.bounds toView:named.view];
        LayoutCheck(@"fast-forward-host-center-write-keeps-caption-anchor", fabs(CGRectGetMidY(speedRect)-(nativeHeight+41.5)) < 0.5
            && CGRectEqualToRect(fast.frame,shiftedSpeedLayer));
        DYPlusPrepareFastSpeedLayout(fast);
        fast.center = CGPointMake(fast.center.x,fast.center.y-24);
        DYPlusRefreshFastSpeedLayout(fast);
        DYPlusPrepareFastSpeedLayout(fast);
        fast.bottomBackGroundView.hidden = YES;
        fast.bottomSpeedTextView.hidden = NO;
        DYPlusRefreshFastSpeedLayout(fast);
        speedRect = [fast.bottomSpeedTextView convertRect:fast.bottomSpeedTextView.bounds toView:named.view];
        LayoutCheck(@"locked-speed-centers-in-bottom-bar-region", fabs(CGRectGetMidY(speedRect)-(nativeHeight+41.5)) < 0.5);
        CGRect nativeBarFrame = tabs.tabBar.frame;
        tabs.tabBar.frame = CGRectOffset(nativeBarFrame,0,-30);
        DYPlusRefreshFeedInformationOverlays();
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
        speedRect = [fast.bottomSpeedTextView convertRect:fast.bottomSpeedTextView.bounds toView:named.view];
        LayoutCheck(@"active-fast-forward-refreshes-when-bottom-bar-moves", fabs(CGRectGetMidY(speedRect)-(nativeHeight-30+41.5)) < 0.5);
        tabs.tabBar.frame = nativeBarFrame;
        tabs.tabBar.hidden = YES;
        DYPlusRefreshFeedInformationOverlays();
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
        LayoutCheck(@"hidden-bar-restores-native-speed-caption", CGAffineTransformIsIdentity(fast.bottomSpeedTextView.transform));
        tabs.tabBar.hidden = NO;
        DYPlusRefreshFeedInformationOverlays();
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
        speedRect = [fast.bottomSpeedTextView convertRect:fast.bottomSpeedTextView.bounds toView:named.view];
        LayoutCheck(@"shown-bar-reanchors-active-speed-caption", fabs(CGRectGetMidY(speedRect)-(nativeHeight+41.5)) < 0.5);
        CGFloat settledInfoBottom = CGRectGetMaxY([namedAuthor convertRect:namedAuthor.bounds toView:named.view]);
        DYPlusRememberFeedBottomBoundary(named.view);
        DYPlusSetPlaybackOverlayActive(YES);
        tabs.tabBar.hidden = YES;
        DYPlusRefreshFeedInformationOverlays();
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
        speedRect = [fast.bottomSpeedTextView convertRect:fast.bottomSpeedTextView.bounds toView:named.view];
        LayoutCheck(@"pure-fast-forward-hidden-bar-keeps-caption-at-saved-center", fabs(CGRectGetMidY(speedRect)-(nativeHeight+41.5)) < 0.5);
        CGRect fadingBar=tabs.tabBar.frame;
        tabs.tabBar.hidden=NO;tabs.tabBar.frame=CGRectOffset(fadingBar,0,40);
        DYPlusRefreshFastSpeedLayout(fast);
        LayoutCheck(@"speed-transition-ignores-moving-native-bar",fabs(CGRectGetMidY([fast.bottomSpeedTextView convertRect:fast.bottomSpeedTextView.bounds toView:named.view])-(nativeHeight+41.5))<0.5);
        CGAffineTransform speedFade=fast.bottomSpeedTextView.transform;
        fast.bottomSpeedTextView.alpha=0;DYPlusRefreshFastSpeedLayout(fast);
        LayoutCheck(@"speed-caption-fade-does-not-remove-anchor",CGAffineTransformEqualToTransform(speedFade,fast.bottomSpeedTextView.transform));
        fast.bottomSpeedTextView.alpha=1;tabs.tabBar.frame=fadingBar;tabs.tabBar.hidden=YES;

        LayoutCheck(@"pure-fast-forward-never-drops-normal-information", fabs(CGRectGetMaxY([namedAuthor convertRect:namedAuthor.bounds toView:named.view])-settledInfoBottom) < 0.5);
        CGAffineTransform infoBeforeFade = named.leftContainerView.transform;
        named.leftContainerView.alpha = 0;
        DYPlusRefreshFeedInformationOverlays();
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
        LayoutCheck(@"speed-fade-out-keeps-hidden-information-model-position", CGAffineTransformEqualToTransform(infoBeforeFade,named.leftContainerView.transform));
        named.leftContainerView.alpha = 1;
        DYPlusRefreshFeedInformationOverlays();
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
        DYPlusSetPlaybackOverlayActive(NO);
        DYPlusRefreshFeedInformationOverlays();
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
        LayoutCheck(@"fast-forward-return-waits-for-real-bar-without-dropping-information", fabs(CGRectGetMaxY([namedAuthor convertRect:namedAuthor.bounds toView:named.view])-settledInfoBottom) < 0.5);
        tabs.tabBar.hidden = NO;
        DYPlusRefreshFeedInformationOverlays();
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
        DYPlusSetMediaLayoutSuspended(YES);
        tabs.tabBar.hidden = YES;
        DYPlusPrepareFullscreenInformationLayout(named.view);
        DYPlusRefreshFeedInformationOverlays();
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
        LayoutCheck(@"comment-open-preserves-information-position", fabs(CGRectGetMaxY([namedAuthor convertRect:namedAuthor.bounds toView:named.view])-settledInfoBottom) < 0.5);
        DYPlusSetMediaLayoutSuspended(NO);
        DYPlusRefreshFeedInformationOverlays();
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
        LayoutCheck(@"comment-close-before-bar-return-preserves-information-position", fabs(CGRectGetMaxY([namedAuthor convertRect:namedAuthor.bounds toView:named.view])-settledInfoBottom) < 0.5);
        tabs.tabBar.hidden = NO;
        DYPlusRefreshFeedInformationOverlays();
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];

        UIView *readEntry = [[UIView alloc] initWithFrame:CGRectMake(100,CGRectGetMinY(named.leftContainerView.frame)-46,180,38)];
        UILabel *readText = [[UILabel alloc] initWithFrame:readEntry.bounds];
        readText.text = @"阅读文章";
        [readEntry addSubview:readText]; [named.view addSubview:readEntry];
        DYPlusRefreshFullscreenInformation(named.view);
        CGRect authorAfterRead = [namedAuthor convertRect:namedAuthor.bounds toView:named.view];
        LayoutCheck(@"read-article-entry-does-not-cover-author-information", CGRectGetMaxY(readEntry.frame)+8 <= CGRectGetMinY(authorAfterRead)+0.5);
        [readEntry removeFromSuperview];
        UIView *nativeBackdrop = [[UIView alloc] initWithFrame:CGRectMake(0,0,table.bounds.size.width,nativeHeight)];
        nativeBackdrop.backgroundColor = [UIColor colorWithWhite:0.1 alpha:1];
        [source.secondCell.contentView insertSubview:nativeBackdrop atIndex:0];
        DYPlusRefreshFullscreenBackground(named.view);
        UIView *nativeTail=source.secondCell.contentView.subviews.firstObject;
        LayoutCheck(@"native-information-background-keeps-original-geometry", nativeBackdrop.superview==source.secondCell.contentView
            && nativeBackdrop.frame.size.height==nativeHeight);
        LayoutCheck(@"native-solid-background-continues-through-immersive-bottom", nativeTail!=nativeBackdrop
            && fabs(CGRectGetMaxY(nativeTail.frame)-fullHeight)<0.5 && CGRectGetMinY(nativeTail.frame)==nativeHeight
            && [nativeTail.backgroundColor isEqual:nativeBackdrop.backgroundColor] && !nativeTail.userInteractionEnabled);

        TTMetalView *landscapeRenderer = [[TTMetalView alloc] initWithFrame:CGRectMake(0,fullHeight*0.5-113,table.bounds.size.width,226)];
        [source.secondCell.contentView addSubview:landscapeRenderer];
        AWELandscapeFeedEntryView *landscapeEntry = [[AWELandscapeFeedEntryView alloc] initWithFrame:CGRectMake(100,CGRectGetMaxY(landscapeRenderer.frame)+8,180,36)];
        [source.secondCell.contentView addSubview:landscapeEntry];
        CGRect originalEntry=landscapeEntry.frame;
        DYPlusRefreshLandscapeEntry(landscapeEntry);
        LayoutCheck(@"fullscreen-entry-stays-below-real-landscape-image", fabs(CGRectGetMinY(landscapeEntry.frame)-CGRectGetMaxY(landscapeRenderer.frame)-8) < 0.5);
        landscapeRenderer.frame = CGRectOffset(landscapeRenderer.frame,0,24);
        DYPlusRefreshLandscapeEntriesForView(landscapeRenderer);
        LayoutCheck(@"fullscreen-entry-avoids-renderer-move-without-caption-reflow", CGRectGetMinY(landscapeEntry.frame)>=CGRectGetMaxY(landscapeRenderer.frame)+8-0.5
            && landscapeEntry.bounds.size.height==originalEntry.size.height);
        [landscapeEntry removeFromSuperview]; [landscapeRenderer removeFromSuperview];
        CGFloat originalHostHeight = host.bounds.size.height;
        DYPlusSetFeedNativeBottomBar(tabs.tabBar);
        host.frame = CGRectMake(0,0,host.bounds.size.width,nativeHeight);
        host.clipsToBounds = YES;
        CGRect windowFilled = DYPlusFullscreenFeedFrame(table,table.frame);
        LayoutCheck(@"feed-fills-window-even-when-native-parent-excludes-bottom-bar", fabs(windowFilled.size.height-fullHeight) < 0.5 && !host.clipsToBounds);
        DYPlusSetMediaLayoutSuspended(YES);
        host.transform = CGAffineTransformMakeScale(0.8,0.8);
        LayoutCheck(@"comment-transition-never-changes-fullscreen-paging-step", fabs(DYPlusFullscreenPageHeight(table)-fullHeight) < 0.5);
        host.transform = CGAffineTransformIdentity;
        DYPlusSetMediaLayoutSuspended(NO);
        tabs.tabBar.hidden = YES;
        LayoutCheck(@"comment-return-with-hidden-bar-keeps-fullscreen-paging-step", fabs(DYPlusFullscreenPageHeight(table)-fullHeight) < 0.5);
        tabs.tabBar.hidden = NO;
        DYPlusFeedBottomAnchorY(named.view,YES);
        host.frame = CGRectMake(0,0,host.bounds.size.width,originalHostHeight);
        host.clipsToBounds = NO;
        DYPlusSetFeedNativeBottomBar(nil);
        DYPlusSetFeedBottomOverlay(actualPlatter);
        DYPlusRefreshFeedInformationOverlays();
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
        speedRect = [fast.bottomSpeedTextView convertRect:fast.bottomSpeedTextView.bounds toView:named.view];
        LayoutCheck(@"fast-forward-anchors-to-actual-glass-platter", fabs(CGRectGetMidY(speedRect)-(nativeHeight+12+31)) < 0.5);
        DYPlusPrepareFastSpeedLayout(fast);
        [window addSubview:fast];
        fast.frame = window.bounds;
        DYPlusRefreshFastSpeedLayout(fast);
        speedRect = [fast.bottomSpeedTextView convertRect:fast.bottomSpeedTextView.bounds toView:window];
        CGFloat platterTop = CGRectGetMinY([actualPlatter convertRect:actualPlatter.bounds toView:window]);
        LayoutCheck(@"window-level-fast-forward-still-uses-visible-feed-bottom-bar", fabs(CGRectGetMidY(speedRect)-(platterTop+31)) < 0.5);
        DYPlusSetFeedBottomOverlay(nil);
        DYPlusRefreshFeedInformationOverlays();
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
        [fast removeFromSuperview];
        [named.view removeFromSuperview];
        [named removeFromParentViewController];
        [preferences setBool:NO forKey:@"DYYYisEnableFullScreen"];
        DYPlusConfigCacheInvalidate();
        table.frame = DYPlusFullscreenFeedFrame(table, table.frame);
        DYPlusRefreshFullscreenFeedLayout(table);
        DYPlusRefreshFullscreenFeeds();
        LayoutCheck(@"fullscreen-off-keeps-native-background", nativeBackdrop.superview==source.secondCell.contentView);
        [nativeBackdrop removeFromSuperview];
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.1]];
        LayoutCheck(@"real-fullscreen-off-restores-native-viewport", CGRectEqualToRect(table.frame, originalTable));
        printf("fullscreen-off-geometry: row=%s offset=%g content=%g\n", NSStringFromCGRect([table rectForRowAtIndexPath:[NSIndexPath indexPathForRow:1 inSection:0]]).UTF8String,
            (double)table.contentOffset.y, (double)table.contentSize.height);
        fflush(stdout);
        LayoutCheck(@"real-fullscreen-off-retains-current-page", fabs(table.contentOffset.y - nativeHeight) < 0.5);
        LayoutCheck(@"real-fullscreen-off-restores-row-configuration", table.rowHeight == nativeHeight
            && table.estimatedRowHeight == originalEstimate);
        LayoutCheck(@"real-fullscreen-never-changes-background-theme", [table.backgroundColor isEqual:UIColor.blackColor]);
        [host removeFromSuperview];
        if (oldFullscreen) [preferences setObject:oldFullscreen forKey:@"DYYYisEnableFullScreen"];
        else [preferences removeObjectForKey:@"DYYYisEnableFullScreen"];
        DYPlusConfigCacheInvalidate();
    }
    UIView *viewportParent = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 390, 844)];
    UIView *viewport = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 390, 795)];
    [viewportParent addSubview:viewport];
    CGRect filled = DYPlusFullscreenViewportFrame(viewport, viewport.frame);
    LayoutCheck(@"viewport-one-step-full-height", CGRectGetHeight(filled) == 844);
    CGRect doubleInset = CGRectMake(0, 0, 390, 746);
    LayoutCheck(@"viewport-double-inset-same-result", CGRectEqualToRect(filled, DYPlusFullscreenViewportFrame(viewport, doubleInset)));
    for (NSUInteger i = 0; i < 100; i++) filled = DYPlusFullscreenViewportFrame(viewport, filled);
    LayoutCheck(@"viewport-100-updates-no-height-steps", CGRectGetHeight(filled) == 844);
    CGRect speedFrame = CGRectMake(0, 0, 390, 844);
    LayoutCheck(@"viewport-speed-ui-same-anchor", CGRectEqualToRect(filled, DYPlusFullscreenViewportFrame(viewport, speedFrame)));
    viewportParent.transform = CGAffineTransformMakeScale(0.8, 0.8);
    LayoutCheck(@"viewport-parent-bounds-not-transformed-frame", CGRectGetHeight(DYPlusFullscreenViewportFrame(viewport, viewport.frame)) == 844);
    viewportParent.transform = CGAffineTransformIdentity;
    CGRect narrow = CGRectMake(10, 10, 180, 100);
    LayoutCheck(@"viewport-thumbnail-untouched", CGRectEqualToRect(narrow, DYPlusFullscreenViewportFrame(viewport, narrow)));
    CGRect underHeader = CGRectMake(0, 64, 390, 700);
    CGRect headerFilled = DYPlusFullscreenViewportFrame(viewport, underHeader);
    LayoutCheck(@"viewport-header-origin-preserved", CGRectGetMinY(headerFilled) == 64 && CGRectGetHeight(headerFilled) == 780);
    viewportParent.bounds = CGRectMake(0, 0, 390, 700);
    LayoutCheck(@"viewport-parent-resize-converges", CGRectGetHeight(DYPlusFullscreenViewportFrame(viewport, filled)) == 700);
    viewport.transform = CGAffineTransformMakeScale(0.8, 0.8);
    LayoutCheck(@"viewport-pinch-transform-not-rewritten", CGRectEqualToRect(filled, DYPlusFullscreenViewportFrame(viewport, filled)));
    [viewport removeFromSuperview];
    LayoutCheck(@"viewport-detached-untouched", CGRectEqualToRect(filled, DYPlusFullscreenViewportFrame(viewport, filled)));

    UIView *offsetParent = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 390, 844)];
    [offsetParent addSubview:viewport];
    viewport.transform = CGAffineTransformIdentity;
    offsetParent.bounds = CGRectMake(0, 844, 390, 844);
    CGRect pageChild = CGRectMake(0, 0, 390, 700);
    LayoutCheck(@"viewport-nonzero-bounds-origin-never-expands-page", CGRectEqualToRect(pageChild, DYPlusFullscreenViewportFrame(viewport, pageChild)));
    UIScrollView *scrollParent = [[UIScrollView alloc] initWithFrame:CGRectMake(0, 0, 390, 844)];
    scrollParent.contentSize = CGSizeMake(390, 3000);
    [scrollParent addSubview:viewport];
    scrollParent.contentOffset = CGPointMake(0, 1400);
    LayoutCheck(@"viewport-scroll-child-preserves-page-height", CGRectEqualToRect(pageChild, DYPlusFullscreenViewportFrame(viewport, pageChild)));
    [viewport removeFromSuperview];

    UIScrollView *homePages = [[UIScrollView alloc] initWithFrame:CGRectMake(0, 0, 390, 761)];
    UIView *homeHost = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 390, 844)];
    [homeHost addSubview:homePages];
    homePages.contentSize = CGSizeMake(390, 761 * 4);
    homePages.contentOffset = CGPointMake(0, 761 * 2);
    CGRect homeNativeFrame = homePages.frame;
    for (NSUInteger i = 0; i < 100; i++) homePages.frame = DYPlusFullscreenViewportFrame(homePages, homePages.frame);
    LayoutCheck(@"home-pager-never-expanded-by-video-helper", CGRectEqualToRect(homeNativeFrame, homePages.frame)
        && homePages.contentOffset.y == 761 * 2);

    AWEAwemeDetailTableViewController *detail = [AWEAwemeDetailTableViewController new];
    detail.view.frame = CGRectMake(0, 0, 390, 844);
    AWEAwemeDetailTableView *pages = [[AWEAwemeDetailTableView alloc] initWithFrame:CGRectMake(0, 44, 390, 700) style:UITableViewStylePlain];
    pages.rowHeight = 700;
    pages.pagingEnabled = YES;
    pages.contentSize = CGSizeMake(390, 2800);
    [detail.view addSubview:pages];
    pages.contentOffset = CGPointMake(0, 700);
    CGRect nativePageFrame = pages.frame;
    CGPoint nativePageOffset = pages.contentOffset;
    for (NSUInteger i = 0; i < 100; i++) pages.frame = DYPlusFullscreenViewportFrame(pages, pages.frame);
    LayoutCheck(@"detail-table-100-layouts-preserves-height", CGRectEqualToRect(pages.frame, nativePageFrame));
    LayoutCheck(@"detail-table-preserves-paging-offset", CGPointEqualToPoint(pages.contentOffset, nativePageOffset)
        && CGRectGetHeight(pages.bounds) == pages.rowHeight);
    UIView *cellContent = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 390, 700)];
    [pages addSubview:cellContent];
    DYPlusScheduleCommerceViewport(cellContent);
    LayoutCheck(@"commerce-adaptation-excludes-native-detail-pages",!DYPlusCommerceViewportManaged(cellContent));
    LayoutCheck(@"detail-cell-via-table-ancestor-stays-native", DYPlusUsesNativeVideoDetailLayout(cellContent)
        && CGRectEqualToRect(cellContent.frame, DYPlusFullscreenViewportFrame(cellContent, cellContent.frame)));
    UIView *inputBar = [[UIView alloc] initWithFrame:CGRectMake(0, 744, 390, 100)];
    [detail.view addSubview:inputBar];
    LayoutCheck(@"detail-paging-area-does-not-overlap-input", CGRectGetMaxY(pages.frame) <= CGRectGetMinY(inputBar.frame));
    UIViewController *childController = [UIViewController new];
    [detail addChildViewController:childController];
    childController.view.frame = CGRectMake(0, 44, 390, 700);
    [detail.view addSubview:childController.view];
    [childController didMoveToParentViewController:detail];
    LayoutCheck(@"detail-interaction-child-preserves-author-area", DYPlusUsesNativeVideoDetailLayout(childController.view)
        && CGRectEqualToRect(childController.view.frame, DYPlusFullscreenViewportFrame(childController.view, childController.view.frame)));
    UILabel *author = [[UILabel alloc] initWithFrame:CGRectMake(12, 636, 300, 48)];
    [childController.view addSubview:author];
    CGRect authorInDetail = [author convertRect:author.bounds toView:detail.view];
    LayoutCheck(@"detail-author-above-input", CGRectGetMaxY(authorInDetail) <= CGRectGetMinY(inputBar.frame));

    AWEUserHomeViewController *profile = [AWEUserHomeViewController new];
    profile.view.frame = CGRectMake(0, 0, 390, 844);
    UIView *profileContent = [[UIView alloc] initWithFrame:CGRectMake(0, 44, 390, 700)];
    [profile.view addSubview:profileContent];
    CGRect nativeProfileFrame = profileContent.frame;
    for (NSUInteger i = 0; i < 100; i++) profileContent.frame = DYPlusFullscreenViewportFrame(profileContent, profileContent.frame);
    LayoutCheck(@"personal-work-page-no-cumulative-offset", DYPlusUsesNativeVideoDetailLayout(profileContent)
        && CGRectEqualToRect(nativeProfileFrame, profileContent.frame));

    CGFloat height = CGRectGetHeight(window.bounds);
    CGFloat width = CGRectGetWidth(window.bounds);
    AWELivePreStream4LayerContainerView *container = [[AWELivePreStream4LayerContainerView alloc] initWithFrame:window.bounds];
    UIView *video = [[UIView alloc] initWithFrame:container.bounds];
    [container addSubview:video];
    container.controlContainer = [[UIView alloc] initWithFrame:container.bounds];
    [container addSubview:container.controlContainer];
    [window addSubview:container];
    CGRect originalFrame = CGRectMake(12, height - 120, 300, 92);
    AWEElementStackView *stack = TextStack(originalFrame);
    // 标题为 controlContainer 的兄弟节点，旧实现漏掉的结构。
    [container addSubview:stack];
    DYPlusLiveApplyTextBottomAvoidance(stack);
    LayoutCheck(@"no-bar-no-inset", CGAffineTransformIsIdentity(stack.transform));

    DYPlusTestFeedController *feed = [DYPlusTestFeedController new];
    DYPlusTestTabBar *bar = [[DYPlusTestTabBar alloc] initWithFrame:CGRectMake(24, height - 84, width - 48, 62)];
    bar.hostController = feed;
    gBar = bar;
    UIView *platter = [[UIView alloc] initWithFrame:bar.bounds];
    gPlatter = platter;
    [bar addSubview:platter];
    [window addSubview:bar];
    DYPlusSetFeedBottomOverlay(platter);
    NSUserDefaults *storyPrefs = NSUserDefaults.standardUserDefaults;
    id savedGlass = [storyPrefs objectForKey:DYPlusKeyGlassTabBar];
    [storyPrefs setBool:YES forKey:DYPlusKeyGlassTabBar];
    DYPlusConfigCacheInvalidate();
    AWEStoryContainerCollectionView *storyPages = [[AWEStoryContainerCollectionView alloc] initWithFrame:window.bounds];
    [window addSubview:storyPages];
    DYPlusTestStoryViewController *story = [DYPlusTestStoryViewController new];
    story.view.frame = storyPages.bounds;
    [storyPages addSubview:story.view];
    UIView *storyVideo = [[UIView alloc] initWithFrame:story.view.bounds];
    [story.view addSubview:storyVideo];
    AWEElementStackView *storyCaption = TextStack(CGRectMake(12,height-120,300,44));
    AWEElementStackView *storyReply = TextStack(CGRectMake(12,height-58,300,50));
    [story.view addSubview:storyCaption];
    [story.view addSubview:storyReply];
    AWEStoryProgressContainerView *storyProgress = [[AWEStoryProgressContainerView alloc] initWithFrame:CGRectMake(10,height-6,width-20,3)];
    [story.view addSubview:storyProgress];
    DYPlusRefreshFeedInformationTree(storyPages);
    [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
    CGFloat storyBoundary = height-84-2;
    CGRect replyRect = [storyReply convertRect:storyReply.bounds toView:story.view];
    LayoutCheck(@"friends-story-progress-above-floating-bar", fabs(CGRectGetMaxY(storyProgress.frame)-storyBoundary) < 0.5);
    LayoutCheck(@"friends-story-caption-reply-progress-do-not-overlap", CGRectGetMaxY(storyCaption.frame) <= CGRectGetMinY(replyRect)
        && CGRectGetMaxY(replyRect) <= CGRectGetMinY(storyProgress.frame));
    LayoutCheck(@"friends-story-media-and-pager-not-scaled", CGRectEqualToRect(storyVideo.frame, story.view.bounds)
        && CGRectEqualToRect(storyPages.frame, window.bounds) && CGAffineTransformIsIdentity(storyVideo.transform));
    [storyPages removeFromSuperview];
    if (savedGlass) [storyPrefs setObject:savedGlass forKey:DYPlusKeyGlassTabBar]; else [storyPrefs removeObjectForKey:DYPlusKeyGlassTabBar];
    DYPlusConfigCacheInvalidate();
    DYPlusLiveApplyTextBottomAvoidance(stack);
    LayoutCheck(@"late-bar-lifts-author-title", ClearsBar(stack));
    DYPlusLivePrepareTextBottomAvoidance(stack);
    stack.frame = CGRectMake(12, height-280, 300, 92);
    DYPlusLiveApplyTextBottomAvoidance(stack);
    LayoutCheck(@"live-high-title-keeps-native-position", CGAffineTransformIsIdentity(stack.transform)
        && CGRectEqualToRect(stack.frame,CGRectMake(12,height-280,300,92)));
    DYPlusLivePrepareTextBottomAvoidance(stack);
    stack.frame = originalFrame;
    DYPlusLiveApplyTextBottomAvoidance(stack);
    CGAffineTransform applied = stack.transform;
    for (NSUInteger i = 0; i < 100; i++) DYPlusLiveApplyTextBottomAvoidance(stack);
    LayoutCheck(@"100-layouts-no-accumulation", CGAffineTransformEqualToTransform(applied, stack.transform) && ClearsBar(stack));
    for (NSUInteger i = 0; i < 100; i++) {
        stack.frame = originalFrame;
        DYPlusLiveApplyTextBottomAvoidance(stack);
        LayoutCheck([NSString stringWithFormat:@"host-frame-rewrite-%lu", (unsigned long)i], ClearsBar(stack));
    }
    LayoutCheck(@"video-not-moved", CGAffineTransformIsIdentity(video.transform) && CGRectEqualToRect(video.frame, container.bounds));
    LayoutCheck(@"control-layer-not-moved", CGAffineTransformIsIdentity(container.controlContainer.transform));
    LayoutCheck(@"container-is-not-blanket-owned", !DYPlusLiveBottomAvoidanceHandlesView(video));
    bar.hidden = YES;
    DYPlusLiveApplyTextBottomAvoidance(stack);
    LayoutCheck(@"hidden-bar-restores-title", CGAffineTransformIsIdentity(stack.transform) && CGRectEqualToRect(stack.frame, originalFrame));
    bar.hidden = NO;
    DYPlusLiveApplyTextBottomAvoidance(stack);
    LayoutCheck(@"shown-bar-lifts-again", ClearsBar(stack));
    [bar removeFromSuperview];
    DYPlusSetFeedBottomOverlay(nil);
    DYPlusLiveApplyTextBottomAvoidance(stack);
    LayoutCheck(@"detached-bar-restores-title", CGAffineTransformIsIdentity(stack.transform));
    [window addSubview:bar];
    DYPlusSetFeedBottomOverlay(platter);
    stack.transform = CGAffineTransformMakeScale(0.8, 0.8);
    DYPlusLiveApplyTextBottomAvoidance(stack);
    LayoutCheck(@"nickname-scale-preserved", fabs(stack.transform.a - 0.8) < 0.001 && ClearsBar(stack));
    bar.hidden = YES;
    DYPlusLiveApplyTextBottomAvoidance(stack);
    LayoutCheck(@"restores-host-scale", CGAffineTransformEqualToTransform(stack.transform, CGAffineTransformMakeScale(0.8, 0.8)));
    stack.transform = CGAffineTransformIdentity;
    stack.frame = originalFrame;
    bar.hidden = NO;
    DYPlusLiveApplyTextBottomAvoidance(stack);
    CGRect raisedBar = bar.frame;
    raisedBar.origin.y -= 30;
    bar.frame = raisedBar;
    DYPlusLiveApplyTextBottomAvoidance(stack);
    LayoutCheck(@"bar-geometry-change-converges", ClearsBar(stack));
    bar.hidden = YES;
    DYPlusLiveApplyTextBottomAvoidance(stack);
    stack.frame = CGRectMake(12, 180, 300, 92);
    bar.hidden = NO;
    DYPlusLiveApplyTextBottomAvoidance(stack);
    LayoutCheck(@"already-above-bar-untouched", CGAffineTransformIsIdentity(stack.transform));
    stack.frame = originalFrame;
    stack.accessibilityLabel = @"right";
    DYPlusLiveApplyTextBottomAvoidance(stack);
    LayoutCheck(@"live-right-actions-keep-eight-point-inset", fabs(CGRectGetMaxY(stack.frame)-(CGRectGetMinY([bar convertRect:bar.bounds toView:container])-8)) < 0.5);
    stack.accessibilityLabel = nil;
    stack.frame = CGRectMake(12, height + 100, 300, 92);
    DYPlusLiveApplyTextBottomAvoidance(stack);
    LayoutCheck(@"preloaded-offscreen-title-not-lifted", CGAffineTransformIsIdentity(stack.transform));
    stack.frame = originalFrame;
    DYPlusLiveApplyTextBottomAvoidance(stack);
    CGRect visibleBarFrame = bar.frame;
    CGRect offscreenBarFrame = bar.frame;
    offscreenBarFrame.origin.y = height + 10;
    bar.frame = offscreenBarFrame;
    DYPlusLiveApplyTextBottomAvoidance(stack);
    LayoutCheck(@"offscreen-bar-restores-title", CGAffineTransformIsIdentity(stack.transform));
    bar.frame = visibleBarFrame;

    AWEElementStackView *outer = TextStack(CGRectMake(12, height - 140, 300, 112));
    AWEElementStackView *inner = TextStack(CGRectMake(0, 20, 300, 92));
    [container addSubview:outer];
    [outer addSubview:inner];
    DYPlusLiveApplyTextBottomAvoidance(inner);
    LayoutCheck(@"nested-stack-single-writer", ClearsBar(outer) && CGAffineTransformIsIdentity(inner.transform));
    [outer removeFromSuperview];

    AWELiveNewPreStreamViewController *preview = [AWELiveNewPreStreamViewController new];
    [window.rootViewController addChildViewController:preview];
    preview.view.frame = window.bounds;
    [window.rootViewController.view addSubview:preview.view];
    [preview didMoveToParentViewController:window.rootViewController];
    AWEElementStackView *sibling = TextStack(originalFrame);
    [preview.view addSubview:sibling];
    DYPlusLiveApplyTextBottomAvoidance(sibling);
    LayoutCheck(@"preview-controller-sibling-covered", ClearsBar(sibling));
    DYPlusTestNamedLiveContainer *previewLayer = [[DYPlusTestNamedLiveContainer alloc] initWithFrame:preview.view.bounds];
    [preview.view addSubview:previewLayer];
    previewLayer.leftContainer = TextStack(CGRectMake(12,height-240,300,90));
    [previewLayer addSubview:previewLayer.leftContainer];
    DYPlusLiveApplyTextBottomAvoidance(previewLayer.leftContainer);
    LayoutCheck(@"live-layer-and-controller-sibling-use-one-information-root", ClearsBar(sibling)
        && fabs(previewLayer.leftContainer.transform.ty-sibling.transform.ty) < 0.5);
    [preview willMoveToParentViewController:nil];
    [preview.view removeFromSuperview];
    [preview removeFromParentViewController];

    DYPlusTestNamedLiveContainer *namedLive = [[DYPlusTestNamedLiveContainer alloc] initWithFrame:window.bounds];
    [window addSubview:namedLive];
    namedLive.leftContainer = [[UIView alloc] initWithFrame:CGRectMake(12,height-210,300,100)];
    namedLive.bottomContainer = [[UIView alloc] initWithFrame:CGRectMake(12,height-75,300,60)];
    UILabel *liveAuthor = [[UILabel alloc] initWithFrame:CGRectMake(0,0,300,80)];
    liveAuthor.text = @"直播作者与标题";
    UILabel *liveInfo = [[UILabel alloc] initWithFrame:CGRectMake(0,0,300,40)];
    liveInfo.text = @"直播附加信息";
    [namedLive.leftContainer addSubview:liveAuthor];
    [namedLive.bottomContainer addSubview:liveInfo];
    [namedLive addSubview:namedLive.leftContainer];
    [namedLive addSubview:namedLive.bottomContainer];
    CGFloat liveNativeSpacing = CGRectGetMinY(namedLive.bottomContainer.frame)-CGRectGetMinY(namedLive.leftContainer.frame)-80;
    DYPlusLiveApplyTextBottomAvoidance(namedLive.leftContainer);
    CGRect authorRect = [liveAuthor convertRect:liveAuthor.bounds toView:namedLive];
    CGRect infoRect = [liveInfo convertRect:liveInfo.bounds toView:namedLive];
    CGFloat liveBoundary = DYPlusFeedBottomBoundaryY(namedLive, bar);
    id priorLiveFullscreen=[NSUserDefaults.standardUserDefaults objectForKey:@"DYYYisEnableFullScreen"];
    [NSUserDefaults.standardUserDefaults setBool:YES forKey:@"DYYYisEnableFullScreen"];DYPlusConfigCacheInvalidate();
    DYPlusTestLivePlugin *nativePlugin=[DYPlusTestLivePlugin new];nativePlugin.roomContainerView=namedLive;
    CGFloat nativeInset=DYPlusLiveNativeBottomOffset(nativePlugin,47);
    printf("live-native-inset: result=%g expected=%g window-window=%d enabled=%d\n",nativeInset,height-liveBoundary+2,window.window!=nil,DYPlusCachedBool(@"DYYYisEnableFullScreen"));
    LayoutCheck(@"live-native-layout-reserves-actual-floating-bar-inset",fabs(nativeInset-(height-liveBoundary+2))<0.5);
    LayoutCheck(@"live-native-layout-never-reduces-host-reservation",DYPlusLiveNativeBottomOffset(nativePlugin,nativeInset+20)==nativeInset+20);
    if (priorLiveFullscreen) [NSUserDefaults.standardUserDefaults setObject:priorLiveFullscreen forKey:@"DYYYisEnableFullScreen"];
    else [NSUserDefaults.standardUserDefaults removeObjectForKey:@"DYYYisEnableFullScreen"];
    DYPlusConfigCacheInvalidate();

    LayoutCheck(@"live-documented-container-content-bottom-aligns-exactly", fabs(CGRectGetMaxY(infoRect)-(liveBoundary-2)) < 0.5);
    UIView *zeroWrapper=[UIView new];[namedLive addSubview:zeroWrapper];
    UILabel *overflowInfo=[[UILabel alloc] initWithFrame:CGRectMake(12,height-40,280,30)];overflowInfo.text=@"零尺寸包装层中的信息";
    [zeroWrapper addSubview:overflowInfo];DYPlusLiveRefreshForInteractionView(zeroWrapper);
    LayoutCheck(@"zero-size-live-wrapper-does-not-hide-visible-descendants",fabs(CGRectGetMaxY([overflowInfo convertRect:overflowInfo.bounds toView:namedLive])-(liveBoundary-2))<0.5);
    [zeroWrapper removeFromSuperview];DYPlusLiveRefreshBottomAvoidance();
    LayoutCheck(@"live-author-bottom-info-share-translation-and-spacing", fabs(CGRectGetMinY(infoRect)-CGRectGetMaxY(authorRect)-liveNativeSpacing) < 0.5

        && namedLive.leftContainer.transform.ty == namedLive.bottomContainer.transform.ty);
    namedLive.leftContainer.frame=namedLive.bounds;liveAuthor.frame=CGRectMake(12,height-200,280,70);
    namedLive.bottomContainer.frame=namedLive.bounds;liveInfo.frame=CGRectMake(12,height-65,280,45);
    DYPlusLiveRefreshBottomAvoidance();
    infoRect=[liveInfo convertRect:liveInfo.bounds toView:namedLive];
    LayoutCheck(@"full-page-live-containers-use-visible-content-extent", CGRectGetMaxY(infoRect)<=liveBoundary-2+0.5);
    namedLive.leftContainer.frame=CGRectMake(12,height-210,300,100);liveAuthor.frame=CGRectMake(0,0,300,80);
    namedLive.bottomContainer.frame=CGRectMake(12,height-75,300,60);liveInfo.frame=CGRectMake(0,0,300,40);

    UIImageView *liveCover=[[UIImageView alloc] initWithFrame:namedLive.bounds];
    namedLive.leftContainer.frame=namedLive.bounds;
    liveAuthor.frame=CGRectMake(12,height-115,280,40);
    [namedLive.leftContainer insertSubview:liveCover atIndex:0];
    UIButton *hotChat=[UIButton buttonWithType:UIButtonTypeCustom];
    hotChat.frame=CGRectMake(12,height-40,width-24,32);[hotChat setTitle:@"60+人在聊 · 云南游玩体验" forState:UIControlStateNormal];
    [namedLive addSubview:hotChat];
    UILabel *liveBadge=[[UILabel alloc] initWithFrame:CGRectMake(12,height-155,80,24)];liveBadge.text=@"直播中";
    [namedLive addSubview:liveBadge];
    for (NSUInteger i=0;i<280;i++) {
        UIView *decoration=[[UIView alloc] initWithFrame:CGRectMake(0,0,20,20)];
        [namedLive insertSubview:decoration atIndex:0];
    }
    DYPlusLiveRefreshBottomAvoidance();
    CGRect hotChatRect=[hotChat convertRect:hotChat.bounds toView:namedLive];
    LayoutCheck(@"live-direct-text-controls-survive-large-decoration-tree",CGRectGetMaxY(hotChatRect)<=liveBoundary-2+0.5
        && fabs(hotChat.transform.ty-liveBadge.transform.ty)<0.5);
    LayoutCheck(@"live-fullscreen-cover-and-container-never-shift-with-text",CGAffineTransformIsIdentity(namedLive.leftContainer.transform)
        && CGRectEqualToRect(liveCover.frame,namedLive.bounds));
    DYPlusLiveRefreshBottomAvoidance();
    LayoutCheck(@"live-leaf-avoidance-stays-stable-after-second-layout",CGRectEqualToRect(hotChatRect,[hotChat convertRect:hotChat.bounds toView:namedLive]));
    [hotChat removeFromSuperview];[liveBadge removeFromSuperview];[liveCover removeFromSuperview];
    DYPlusLiveRestoreTarget(liveAuthor);
    namedLive.leftContainer.frame=CGRectMake(12,height-210,300,100);liveAuthor.frame=CGRectMake(0,0,300,80);
    for (UIView *view in namedLive.subviews.copy) if (view!=namedLive.leftContainer && view!=namedLive.bottomContainer) [view removeFromSuperview];

    for (NSUInteger i=0; i<100; i++) DYPlusLiveApplyTextBottomAvoidance(namedLive.bottomContainer);
    infoRect = [liveInfo convertRect:liveInfo.bounds toView:namedLive];
    LayoutCheck(@"live-documented-containers-100-refreshes-no-drift", fabs(CGRectGetMaxY(infoRect)-(liveBoundary-2)) < 0.5
        && namedLive.leftContainer.bounds.size.height == 100 && namedLive.bottomContainer.bounds.size.height == 60);
    AWELiveCancelMuteAwemeView *iconOnlyMute=[[AWELiveCancelMuteAwemeView alloc] initWithFrame:CGRectMake(width-56,height-50,44,44)];
    UIImageView *muteGlyph=[[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"speaker.slash.fill"]];
    muteGlyph.frame=iconOnlyMute.bounds;[iconOnlyMute addSubview:muteGlyph];[namedLive addSubview:iconOnlyMute];
    DYPlusLiveRefreshForInteractionView(iconOnlyMute);
    LayoutCheck(@"live-icon-only-mute-above-platter-eight-points",fabs(CGRectGetMaxY([iconOnlyMute convertRect:iconOnlyMute.bounds toView:namedLive])-(liveBoundary-8))<0.5);
    [iconOnlyMute removeFromSuperview];
    [liveInfo removeFromSuperview];
    DYPlusLiveRefreshBottomAvoidance();
    LayoutCheck(@"live-documented-custom-drawn-footer-is-anchored",fabs(CGRectGetMaxY([namedLive.bottomContainer convertRect:namedLive.bottomContainer.bounds toView:namedLive])-(liveBoundary-2))<0.5);
    [namedLive.bottomContainer addSubview:liveInfo];DYPlusLiveRefreshBottomAvoidance();
    DYPlusSetFeedBottomOverlay(nil);
    DYPlusSetFeedNativeBottomBar(bar);
    DYPlusLiveRefreshBottomAvoidance();
    LayoutCheck(@"native-bottom-bar-registered-without-glass", DYPlusFeedBottomBoundaryView(namedLive) == bar);
    DYPlusSetFeedNativeBottomBar(nil);
    DYPlusSetFeedBottomOverlay(platter);
    UIScrollView *livePager = [[UIScrollView alloc] initWithFrame:window.bounds];
    livePager.contentSize = CGSizeMake(width,height*2);
    [window addSubview:livePager];
    UITableViewCell *liveCell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    liveCell.frame = CGRectMake(0,height,width,height);
    liveCell.contentView.frame = liveCell.bounds;
    [livePager addSubview:liveCell];
    namedLive.frame = liveCell.contentView.bounds;
    [liveCell.contentView addSubview:namedLive];
    livePager.contentOffset = CGPointMake(0,height);
    DYPlusLiveApplyTextBottomAvoidance(namedLive.bottomContainer);
    CGAffineTransform livePagePosition = namedLive.bottomContainer.transform;
    [NSUserDefaults.standardUserDefaults setBool:YES forKey:@"DYYYisEnableFullScreen"];DYPlusConfigCacheInvalidate();
    CGFloat settledNativeInset=DYPlusLiveNativeBottomOffset(nativePlugin,47);
    livePager.contentOffset=CGPointZero;
    LayoutCheck(@"preloaded-live-page-reserves-same-native-bottom-inset",settledNativeInset>47 && fabs(DYPlusLiveNativeBottomOffset(nativePlugin,47)-settledNativeInset)<0.5);
    if (priorLiveFullscreen) [NSUserDefaults.standardUserDefaults setObject:priorLiveFullscreen forKey:@"DYYYisEnableFullScreen"];
    else [NSUserDefaults.standardUserDefaults removeObjectForKey:@"DYYYisEnableFullScreen"];
    DYPlusConfigCacheInvalidate();

    livePager.contentOffset = CGPointMake(0,height*0.95);
    DYPlusLiveApplyTextBottomAvoidance(namedLive.bottomContainer);
    LayoutCheck(@"live-paging-never-pins-information-to-window", CGAffineTransformEqualToTransform(livePagePosition,namedLive.bottomContainer.transform));
    [namedLive removeFromSuperview];
    [livePager removeFromSuperview];

    AWELivePreStreamView *legacyLive = [[AWELivePreStreamView alloc] initWithFrame:window.bounds];
    [window addSubview:legacyLive];
    DYPlusTestStableView *richFooter = [[DYPlusTestStableView alloc] initWithFrame:CGRectMake(12,height-112,width-24,104)];
    YYLabel *richAuthor = [[YYLabel alloc] initWithFrame:CGRectMake(0,0,width-24,30)];
    richAuthor.text = @"直播中 @作者";
    YYLabel *richTitle = [[YYLabel alloc] initWithFrame:CGRectMake(0,35,width-24,42)];
    richTitle.text = @"进来瞧瞧直播间在干啥～";
    [richFooter addSubview:richAuthor]; [richFooter addSubview:richTitle]; [legacyLive addSubview:richFooter];
    CGRect rawRichFooter = richFooter.frame;
    DYPlusLiveApplyTextBottomAvoidance(richFooter);
    CGRect richTitleRect = [richTitle convertRect:richTitle.bounds toView:legacyLive];
    CGFloat legacyTop = DYPlusFeedBottomBoundaryY(legacyLive,bar);
    LayoutCheck(@"legacy-live-rich-text-footer-does-not-disappear-under-glass", fabs(CGRectGetMaxY(richTitleRect)-(legacyTop-2)) < 0.5);
    DYPlusLivePrepareTextBottomAvoidance(richFooter);
    richFooter.frame = rawRichFooter;
    richTitleRect = [richTitle convertRect:richTitle.bounds toView:legacyLive];
    LayoutCheck(@"live-native-frame-write-keeps-rich-footer-anchor-immediately", fabs(CGRectGetMaxY(richTitleRect)-(legacyTop-2)) < 0.5);
    for (NSUInteger i=0; i<100; i++) {
        richFooter.frame = rawRichFooter;
        DYPlusLiveApplyTextBottomAvoidance(richFooter);
    }
    richTitleRect = [richTitle convertRect:richTitle.bounds toView:legacyLive];
    LayoutCheck(@"legacy-live-rich-footer-100-native-updates-no-drift", fabs(CGRectGetMaxY(richTitleRect)-(legacyTop-2)) < 0.5);
    [legacyLive removeFromSuperview];

    DYPlusTestLinkedLiveController *linkedPreview = [DYPlusTestLinkedLiveController new];
    [window.rootViewController addChildViewController:linkedPreview];
    linkedPreview.view.frame = window.bounds;
    [window.rootViewController.view addSubview:linkedPreview.view];
    [linkedPreview didMoveToParentViewController:window.rootViewController];
    DYPlusTestNamedPlayInteractionViewController *liveInteraction = [DYPlusTestNamedPlayInteractionViewController new];
    [linkedPreview addChildViewController:liveInteraction];
    liveInteraction.view.frame = linkedPreview.view.bounds;
    [linkedPreview.view addSubview:liveInteraction.view];
    [liveInteraction didMoveToParentViewController:linkedPreview];
    linkedPreview.interactionController = liveInteraction;
    liveInteraction.leftContainerView = [[UIView alloc] initWithFrame:CGRectMake(12,height-125,width-24,100)];
    YYLabel *linkedTitle = [[YYLabel alloc] initWithFrame:liveInteraction.leftContainerView.bounds];
    linkedTitle.text = @"另一种直播交互层底部信息";
    [liveInteraction.leftContainerView addSubview:linkedTitle];
    [liveInteraction.view addSubview:liveInteraction.leftContainerView];
    DYPlusLiveSyncInformation(linkedPreview.view);
    CGRect linkedRect = [linkedTitle convertRect:linkedTitle.bounds toView:linkedPreview.view];
    LayoutCheck(@"live-interaction-controller-named-footer-is-discovered", fabs(CGRectGetMaxY(linkedRect)-(DYPlusFeedBottomBoundaryY(linkedPreview.view,bar)-2)) < 0.5);
    [liveInteraction.leftContainerView removeFromSuperview];liveInteraction.leftContainerView=nil;
    IESLiveStackView *lateStack=[[IESLiveStackView alloc] initWithFrame:CGRectMake(12,height*0.72,width-24,height*0.26)];
    lateStack.axis=UILayoutConstraintAxisVertical;
    UILabel *lateInfo=[[UILabel alloc] initWithFrame:lateStack.bounds];lateInfo.text=@"异步直播信息";
    [lateStack addSubview:lateInfo];lateStack.hidden=YES;[liveInteraction.view addSubview:lateStack];
    DYPlusLiveSyncInformation(linkedPreview.view);
    lateStack.hidden=NO;
    [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.2]];
    DYPlusLiveDeferredContent *retry=objc_getAssociatedObject(linkedPreview.view,&kLiveDeferredContent);
    LayoutCheck(@"late-live-content-retry-runs-without-new-host-layout",retry.attempts>0 && retry.attempts<=3);
    LayoutCheck(@"late-native-live-stack-starting-above-78-percent-is-lifted",fabs(CGRectGetMaxY([lateInfo convertRect:lateInfo.bounds toView:linkedPreview.view])-(DYPlusFeedBottomBoundaryY(linkedPreview.view,bar)-2))<0.5);
    LayoutCheck(@"late-live-stack-keeps-native-size",fabs(lateStack.bounds.size.height-height*0.26)<0.5);
    [lateStack removeFromSuperview];
    DYPlusLiveSyncInformation(linkedPreview.view);
    [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:1.2]];
    retry=objc_getAssociatedObject(linkedPreview.view,&kLiveDeferredContent);
    NSUInteger attempts=retry.attempts;
    DYPlusLiveSyncInformation(linkedPreview.view);
    LayoutCheck(@"empty-live-content-retry-stops-after-three-attempts",attempts==3 && retry.attempts==3 && !retry.pending);
    [linkedPreview willMoveToParentViewController:nil];
    [linkedPreview.view removeFromSuperview]; [linkedPreview removeFromParentViewController];

    UITableView *genericLiveFeed=[[NSClassFromString(@"AWEFeedTableView") alloc] initWithFrame:window.bounds];
    [window addSubview:genericLiveFeed];
    [genericLiveFeed layoutIfNeeded];
    [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
    DYPlusTestModelPlayInteraction *genericLive=[DYPlusTestModelPlayInteraction new];
    genericLive.model=[DYPlusTestLiveModel new];genericLive.model.isLive=YES;genericLive.model.room=[NSObject new];
    [window.rootViewController addChildViewController:genericLive];genericLive.view.frame=window.bounds;
    [genericLiveFeed addSubview:genericLive.view];[genericLive didMoveToParentViewController:window.rootViewController];
    UILabel *genericFooter=[[UILabel alloc] initWithFrame:CGRectMake(12,height-60,width-24,44)];
    genericFooter.text=@"直播预览 · 60+人在聊";[genericLive.view addSubview:genericFooter];
    DYPlusLiveRefreshForInteractionView(genericLive.view);
    LayoutCheck(@"live-model-in-generic-feed-controller-is-owned",DYPlusLivePreviewOwnsView(genericLive.view)
        && CGRectGetMaxY(genericFooter.frame)<=DYPlusFeedBottomBoundaryY(genericLive.view,bar)-2+0.5);
    genericLive.model.isLive=NO;DYPlusLiveRefreshForInteractionView(genericLive.view);
    LayoutCheck(@"reused-normal-video-releases-live-ownership",!DYPlusLivePreviewOwnsView(genericLive.view)
        && CGAffineTransformIsIdentity(genericFooter.transform));
    genericLive.model.isLive=YES;
    genericLive.model.room=nil;
    LayoutCheck(@"isLive-without-room-does-not-own-ordinary-video",!DYPlusLivePreviewOwnsView(genericLive.view));
    genericLive.model.room=[NSObject new];
    DYPlusTestCountingText *counted=[[DYPlusTestCountingText alloc] initWithFrame:genericFooter.frame];
    [genericLive.view addSubview:counted];
    liveTextReads=0;counted.reenter=YES;
    DYPlusLiveRefreshForInteractionView(genericLive.view);
    LayoutCheck(@"live-getter-reentry-does-not-recurse",liveTextReads>0 && liveTextReads<100 && !gLivePassActive);
    counted.reenter=NO;genericLive.view.hidden=YES;liveTextReads=0;
    DYPlusLiveRefreshBottomAvoidance();
    LayoutCheck(@"cached-hidden-live-root-is-not-traversed",liveTextReads==0);
    genericLive.view.hidden=NO;
    DYPlusLiveRefreshBottomAvoidance();
    LayoutCheck(@"live-root-resumes-when-visible",liveTextReads>0);
    liveTextReads=0;
    for (NSUInteger i=0;i<100;i++) DYPlusGlassScheduleAvoidance();
    LayoutCheck(@"bottom-layout-refreshes-are-deferred",liveTextReads==0);
    NSDate *batchDeadline=[NSDate dateWithTimeIntervalSinceNow:1];
    while (!liveTextReads && batchDeadline.timeIntervalSinceNow>0)
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
    NSUInteger mergedReads=liveTextReads;
    liveTextReads=0;DYPlusLiveRefreshBottomAvoidance();
    printf("live-refresh-read-counts: batched=%lu single=%lu\n",(unsigned long)mergedReads,(unsigned long)liveTextReads);
    LayoutCheck(@"100-bottom-writes-coalesce-to-one-live-pass",mergedReads>0 && mergedReads==liveTextReads);
    UIView *wideTree=[[UIView alloc] initWithFrame:genericLive.view.bounds];
    for (NSUInteger i=0;i<1024;i++) [wideTree addSubview:[[UIView alloc] initWithFrame:CGRectMake(0,0,1,1)]];
    gLivePassActive=YES;gLiveWorkRemaining=kLiveWorkLimit;
    DYPlusLiveContentRect(wideTree,genericLive.view,8);
    LayoutCheck(@"wide-content-tree-has-node-budget",kLiveWorkLimit-gLiveWorkRemaining==512);
    gLivePassActive=NO;
    [genericLive.view removeFromSuperview];[genericLive removeFromParentViewController];[genericLiveFeed removeFromSuperview];

    UITabBarItem *home = [[UITabBarItem alloc] initWithTitle:@"首页" image:nil tag:0];
    UITabBarItem *capture = [[UITabBarItem alloc] initWithTitle:nil image:nil tag:kDYPlusPlusItemKind];
    capture.enabled = NO;
    UITabBarItem *message = [[UITabBarItem alloc] initWithTitle:@"消息" image:nil tag:2];
    bar.items = @[home, capture, message];
    bar.selectedItem = home;
    bar.selectedItem = capture;
    LayoutCheck(@"capture-cannot-be-selected", bar.selectedItem == home);
    bar.selectedItem = message;
    bar.selectedItem = capture;
    LayoutCheck(@"capture-rebounds-to-current-page", bar.selectedItem == message);
    gProxy = [DYPlusGlassTabBarProxy new];
    gPlusButton = stack;
    gItemKinds = @[@0, @(kDYPlusPlusItemKind), @2];
    gItemButtons = @[stack, stack, stack];
    [(DYPlusGlassTabBarProxy *)gProxy tabBar:bar didSelectItem:capture];
    LayoutCheck(@"slide-over-capture-does-not-open-camera", feed.captureCount == 0 && feed.pageCount == 0);
    gPlusKey = DYPlusGlassMakePlusKey(gProxy);
    [bar addSubview:gPlusKey];
    LayoutCheck(@"capture-has-no-extra-glass", ![gPlusKey isKindOfClass:UIVisualEffectView.class]);
    LayoutCheck(@"capture-icon-65-percent-opacity", fabs(gPlusIcon.alpha - 0.65) < 0.001);
    UIImageView *captureSource = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"plus.app"]];
    [stack addSubview:captureSource];
    DYPlusGlassSyncPlusIcon(stack);
    LayoutCheck(@"capture-glyph-in-native-glass-content", capture.image != nil
        && capture.image.renderingMode == (DYPlusGlassLumaAvailable() ? UIImageRenderingModeAlwaysOriginal : UIImageRenderingModeAlwaysTemplate)
        && gPlusIcon.hidden && !capture.enabled);
    if (@available(iOS 26.0, *)) {
        DYPlusTestHostTheme(NO);
        DYPlusGlassApplyStyle(UIUserInterfaceStyleLight);
        UIUserInterfaceStyle expected=DYPlusGlassAdaptiveForegroundAvailable() ? UIUserInterfaceStyleUnspecified : UIUserInterfaceStyleDark;
        LayoutCheck(@"clear-bottom-native-adaptation-independent-of-host-dark", gBar.overrideUserInterfaceStyle == expected);
        DYPlusTestHostTheme(YES);
        DYPlusGlassApplyStyle(UIUserInterfaceStyleDark);
        LayoutCheck(@"clear-bottom-native-adaptation-independent-of-host-light", gBar.overrideUserInterfaceStyle == expected);
        DYPlusGlassConfigureForeground(gBar);
        UIColor *expectedColor=DYPlusGlassAdaptiveForegroundAvailable() ? UIColor.labelColor : UIColor.whiteColor;
        LayoutCheck(@"bottom-semantic-foreground-not-resolved-to-host-theme", [gBar.tintColor isEqual:expectedColor]
            && [gBar.unselectedItemTintColor isEqual:expectedColor]);
        UIGlassEffect *adaptive=DYPlusGlassTabClearEffect(YES);
        LayoutCheck(@"adaptive-foreground-retains-clear-material", [DYPlusGlassValue(adaptive,@"style") integerValue]==UIGlassEffectStyleClear);
        LayoutCheck(@"adaptive-clear-copy-preserves-native-bridge", !DYPlusGlassAdaptiveForegroundAvailable()
            || [[adaptive copy] isKindOfClass:DYPlusAdaptiveClearEffect.class]);
        LayoutCheck(@"adaptive-clear-keeps-system-tone-and-interactivity", adaptive.interactive
            && (!DYPlusGlassAdaptiveForegroundAvailable() || gGlassSystemTintAmount>0 || adaptive.tintColor==nil));
        UIView *nativePlatter=DYPlusGlassFindPlatter(gBar);
        if (nativePlatter) {
            DYPlusGlassApplyClearMaterial(nativePlatter);
            LayoutCheck(@"owned-platter-native-write-hook-installed",gPlatterSetterHookInstalled);
            UIGlassEffect *ordinary=[DYPlusGlassValue(nativePlatter,@"glassEffect") copy];
            LayoutCheck(@"normalized-native-clear-is-rewrapped",[DYPlusGlassEffectForOwnedPlatter(nativePlatter,ordinary) isKindOfClass:DYPlusAdaptiveClearEffect.class]);
            LayoutCheck(@"unrelated-glass-keeps-original-effect",DYPlusGlassEffectForOwnedPlatter([UIView new],ordinary)==ordinary
                && DYPlusGlassEffectForOwnedPlatter(nativePlatter,nil)==nil);
            [nativePlatter setValue:ordinary forKey:@"glassEffect"];
            BOOL reapplied=NO;
            for (NSUInteger i=0;i<100;i++) reapplied|=DYPlusGlassApplyClearMaterial(nativePlatter);
            LayoutCheck(@"native-glass-copy-getter-does-not-restart-material-100-layouts", !reapplied);
            if (DYPlusGlassLumaAvailable()) {
                DYPlusGlassSyncForegroundSamples(nativePlatter);
                DYPlusTabForegroundSampler *sample=gForegroundSamples[1];
                for (DYPlusTabForegroundSampler *probe in gForegroundSamples) {
                    [probe.probe setValue:@NO forKey:@"tracksLuma"];[probe.secondProbe setValue:@NO forKey:@"tracksLuma"];probe.secondLuma=NAN;
                }
                UIImage *beforeCallback=capture.image;
                [sample backdropLayer:sample.probe didChangeLuma:0.296875];
                LayoutCheck(@"luma-callback-never-writes-uikit-inline",capture.image==beforeCallback && sample.pendingApply);
                DYPlusDrainContrast(sample);
                LayoutCheck(@"dark-gray-clear-receives-light-glyph",sample.hasTone && sample.tone>=0.95
                    && capture.image.renderingMode==UIImageRenderingModeAlwaysOriginal);
                UIImage *stableImage=capture.image;
                for (NSUInteger i=0;i<100;i++) [sample backdropLayer:sample.probe didChangeLuma:0.30];
                LayoutCheck(@"steady-dark-video-does-not-repaint-100-callbacks",capture.image==stableImage);
                [sample backdropLayer:sample.probe didChangeLuma:1];
                DYPlusDrainContrast(sample);
                LayoutCheck(@"same-item-switches-dark-on-light-background",sample.tone<=0.08 && capture.image!=stableImage);
                UIImage *brightImage=capture.image;
                [sample backdropLayer:sample.probe didSampleProtectedLuma:YES];
                [sample backdropLayer:sample.probe didChangeLuma:0];
                LayoutCheck(@"protected-luma-keeps-last-readable-color",capture.image==brightImage);
                [sample backdropLayer:sample.probe didSampleProtectedLuma:NO];
                DYPlusDrainContrast(sample);
                LayoutCheck(@"unprotected-luma-resumes-adaptation",sample.tone>=0.95);
                [sample backdropLayer:sample.probe didChangeLuma:NAN];
                LayoutCheck(@"invalid-luma-keeps-last-readable-color",sample.tone>=0.95);
                gBar.hidden=YES;stableImage=capture.image;
                [sample backdropLayer:sample.probe didChangeLuma:1];
                DYPlusDrainContrast(sample);
                LayoutCheck(@"hidden-bar-does-not-repaint",capture.image==stableImage);
                gBar.hidden=NO;
                [sample backdropLayer:sample.probe didChangeLuma:0.2];[sample backdropLayer:sample.secondProbe didChangeLuma:0.2];DYPlusDrainContrast(sample);
                NSUInteger paints=sample.paintCount;
                for (NSArray *pair in @[@[@0.59375,@0.265625],@[@0.40625,@0.265625],@[@0.71875,@0.78125]]) {
                    [sample backdropLayer:sample.probe didChangeLuma:[pair[0] doubleValue]];
                    [sample backdropLayer:sample.secondProbe didChangeLuma:[pair[1] doubleValue]];
                }
                LayoutCheck(@"device-15ms-color-reversals-never-paint-inline",sample.paintCount==paints);
                DYPlusDrainContrast(sample);
                LayoutCheck(@"device-burst-paints-only-final-paired-state",sample.paintCount==paints+1 && sample.tone<0.1);
                paints=sample.paintCount;
                [sample backdropLayer:sample.probe didChangeLuma:0.1];[sample backdropLayer:sample.secondProbe didChangeLuma:0.1];
                [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.12]];
                LayoutCheck(@"foreground-does-not-restart-180ms-fade",sample.paintCount==paints);
                DYPlusDrainContrast(sample);
                LayoutCheck(@"foreground-eventually-restores-readable-color",sample.tone>0.9 && sample.paintCount==paints+1);
                DYPlusGlassRemoveForegroundSamples();
                LayoutCheck(@"foreground-probe-teardown-detaches-layer",sample.probe.superlayer==nil && sample.probe.delegate==nil);
            }
        }
        UIGlassEffect *regular = DYPlusGlassMakeEffect(NO,UIUserInterfaceStyleLight,YES);
        UIGlassEffect *legacyClear = DYPlusGlassMakeEffect(YES,UIUserInterfaceStyleDark,YES);
        LayoutCheck(@"global-glass-no-custom-light-or-dark-tint", regular.tintColor == nil && legacyClear.tintColor == nil);
        LayoutCheck(@"global-glass-native-interactivity-kept", regular.interactive && legacyClear.interactive);
        LayoutCheck(@"bottom-material-is-unique-clear", [DYPlusGlassPlatterGlassStatus() containsString:@"Clear"] || !gPlatter);

    }
    [gPlusHit sendActionsForControlEvents:UIControlEventTouchUpInside];
    LayoutCheck(@"capture-only-by-independent-button", feed.captureCount == 1 && feed.pageCount == 0);
    [(DYPlusGlassTabBarProxy *)gProxy tabBar:bar didSelectItem:message];
    LayoutCheck(@"ordinary-page-forwarding-preserved", feed.pageCount == 1 && feed.captureCount == 1);
    [bar removeFromSuperview];
    [container removeFromSuperview];
    DYPlusSetFeedBottomOverlay(nil);
    gBar = nil; gPlatter = nil; gPlusKey = nil; gPlusIcon = nil; gPlusHit = nil;
    gPlusButton = nil; gProxy = nil; gItemKinds = nil; gItemButtons = nil;
    gLiveContainers = nil; gLiveTextStacks = nil;
    printf("LAYOUT SUMMARY: %lu PASS, 0 FAIL\n", (unsigned long)layoutChecks);
    fflush(stdout);
}

void DYPlusShowGlassContrastPreview(UIWindow *window, BOOL dark, BOOL animateBackground) {
    if (@available(iOS 26.0,*)) {
        // 相同浅色 app traits；仅背景变化。使用生产 bar 子类及前景/材质 helpers。
        DYPlusTestHostTheme(YES);
        UIViewController *controller = [UIViewController new];
        NSArray *args=NSProcessInfo.processInfo.arguments;
        CGFloat gray=[args containsObject:@"contrast-gray"] ? 0.5 : (dark ? 0 : 1);
        NSString *levelArgument=args.lastObject;
        if ([levelArgument hasPrefix:@"level="]) gray=MIN(1,MAX(0,[[levelArgument substringFromIndex:6] doubleValue]));
        controller.view.backgroundColor = [UIColor colorWithWhite:gray alpha:1];
        if ([args containsObject:@"contrast-warm"]) controller.view.backgroundColor=[UIColor colorWithRed:0.82 green:0.68 blue:0.44 alpha:1];
        if ([args containsObject:@"contrast-split"]) {
            controller.view.backgroundColor=UIColor.whiteColor;
            UIView *darkHalf=[[UIView alloc] initWithFrame:CGRectMake(0,0,window.bounds.size.width*0.42,window.bounds.size.height)];
            darkHalf.backgroundColor=[UIColor colorWithWhite:0.1 alpha:1];[controller.view addSubview:darkHalf];
        }
        NSMutableArray *items = [NSMutableArray array];
        for (NSString *title in @[@"首页",@"朋友",@"",@"消息",@"我"]) {
            BOOL capture = title.length == 0;
            UITabBarItem *item = [[UITabBarItem alloc] initWithTitle:nil image:capture
                ? [[UIImage systemImageNamed:@"plus.app"] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate]
                : DYPlusGlassTitleImage(title) tag:capture ? kDYPlusPlusItemKind : 0];
            item.enabled = !capture;
            [items addObject:item];
        }
        window.rootViewController = controller;
        gBar = [[DYPlusNavigationTabBar alloc] initWithFrame:CGRectMake(0,window.bounds.size.height-83,window.bounds.size.width,83)];
        gBar.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleTopMargin;
        gBar.items = items;
        gBar.selectedItem = gBar.items.firstObject;
        gBar.items[3].badgeValue = @"23";
        [controller.view addSubview:gBar];
        DYPlusGlassConfigureForeground(gBar);
        DYPlusGlassApplyStyle(UIUserInterfaceStyleLight);
        [controller.view layoutIfNeeded];
        UIView *platter = DYPlusGlassFindPlatter(gBar);
        gPlatter = platter;
        DYPlusGlassApplyClearMaterial(platter);
        DYPlusGlassSyncForegroundSamples(platter);
        [gBar layoutIfNeeded];
        if ([args containsObject:@"fade-test"]) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC),dispatch_get_main_queue(),^{
                UITabBarItem *item=gBar.items[1];UIImageView *glyph=DYPlusGlassItemGlyph(item);
                DYPlusGlassPaintItem(item,0.4);
                CATransition *transition=(id)[glyph.layer animationForKey:@"transition"];
                printf("FADE DIAGNOSTIC glyph=%s window=%d reduce=%d class=%s duration=%g keys=%s\n",NSStringFromClass(glyph.class).UTF8String,glyph.window!=nil,UIAccessibilityIsReduceMotionEnabled(),NSStringFromClass(transition.class).UTF8String,(double)transition.duration,glyph.layer.animationKeys.description.UTF8String);
                BOOL valid=glyph && [transition isKindOfClass:CATransition.class]
                    && [transition.type isEqual:kCATransitionFade] && fabs(transition.duration-0.18)<0.001;
                printf("NATIVE FOREGROUND FADE: %s\n",valid?"PASS":"FAIL");fflush(stdout);exit(valid?0:1);
            });
        }
        if ([args containsObject:@"contrast-video"]) {
            NSURL *url=[NSBundle.mainBundle URLForResource:@"contrast-video" withExtension:@"mp4"];
            if (!url) { printf("CONTRAST video fixture missing\n");fflush(stdout);exit(1); }
            if (url) {
                AVQueuePlayer *player=[AVQueuePlayer new];
                AVPlayerLooper *looper=[AVPlayerLooper playerLooperWithPlayer:player templateItem:[AVPlayerItem playerItemWithURL:url]];
                AVPlayerLayer *layer=[AVPlayerLayer playerLayerWithPlayer:player];
                layer.frame=window.bounds;layer.videoGravity=AVLayerVideoGravityResize;
                [controller.view.layer insertSublayer:layer atIndex:0];
                static char nativeVideoPreviewKey;
                objc_setAssociatedObject(controller,&nativeVideoPreviewKey,@[player,looper],OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                [player play];
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC),dispatch_get_main_queue(),^{
                    printf("CONTRAST AVPlayerLayer ready=%d same-bar=%p\n",layer.readyForDisplay,gBar);fflush(stdout);
                });
            }
        }
        printf("CONTRAST bridge=%d override=%ld installed=%s factory=%s\n",DYPlusGlassAdaptiveForegroundAvailable(),
            (long)gBar.overrideUserInterfaceStyle,NSStringFromClass([gInstalledClearEffect class]).UTF8String,
            NSStringFromClass([DYPlusGlassTabClearEffect(YES) class]).UTF8String);
        printf("CONTRAST installed-pointer=%p next-pointer=%p\n",gInstalledClearEffect,DYPlusGlassValue(platter,@"glassEffect"));
        printf("CONTRAST style=%ld gray=%.3f %s\n",(long)window.traitCollection.userInterfaceStyle,gray,DYPlusGlassPlatterGlassStatus().UTF8String);
        [NSTimer scheduledTimerWithTimeInterval:1 repeats:YES block:^(__unused NSTimer *timer) {
            NSMutableArray *levels=[NSMutableArray array];
            for (DYPlusTabForegroundSampler *sample in gForegroundSamples) [levels addObject:@{ @"luma":@(isfinite(sample.luma)?sample.luma:-1),@"tone":@(sample.hasTone?sample.tone:-1) }];
            printf("NATIVE LUMA %s\n",levels.description.UTF8String);fflush(stdout);
        }];
        fflush(stdout);
        if ([args containsObject:@"contrast-unprotected"]) {
            UIGlassEffect *current=DYPlusGlassValue(platter,@"glassEffect");
            UIGlassEffect *normalized=[UIGlassEffect effectWithStyle:UIGlassEffectStyleClear];
            normalized.interactive=current.interactive;normalized.tintColor=current.tintColor;
            UITabBar *owned=gBar;gBar=nil;
            [platter setValue:normalized forKey:@"glassEffect"];
            gBar=owned;
            printf("CONTRAST control late-ordinary-clear-without-protection\n");fflush(stdout);
        }
        if ([args containsObject:@"contrast-rewrite"]) {
            [NSTimer scheduledTimerWithTimeInterval:0.25 repeats:YES block:^(__unused NSTimer *timer) {
                // 模拟 UIKit 翻页/主题刷新回写普通 Clear；保持同一 bar 与 items。
                UIGlassEffect *current=DYPlusGlassValue(platter,@"glassEffect");
                UIGlassEffect *effect=[UIGlassEffect effectWithStyle:UIGlassEffectStyleClear];
                effect.interactive=current.interactive;effect.tintColor=current.tintColor;
                [platter setValue:effect forKey:@"glassEffect"];
            }];
        }
        if (animateBackground) {
            // 同一 bar/同一 items/同一 traits，不重布局或重新赋色；观察合成器动态适配。
            __block NSUInteger step=0;
            [NSTimer scheduledTimerWithTimeInterval:3 repeats:YES block:^(__unused NSTimer *timer) {
                CGFloat level=[@[@0,@0.25,@0.5,@0.75,@1][step++%5] doubleValue];
                [UIView animateWithDuration:1.0 delay:0 options:UIViewAnimationOptionCurveLinear animations:^{
                    controller.view.backgroundColor=[UIColor colorWithWhite:level alpha:1];
                } completion:nil];
                printf("CONTRAST dynamic-gray=%.3f same-bar=%p same-items=%p\n",level,gBar,gBar.items);fflush(stdout);
            }];
        }
    }
}

void DYPlusRunMediaPortalProbe(void) {
    for (NSString *name in @[@"CABackdropLayer", @"_UIPortalView", @"CAPortalLayer", @"UIGlassEffect", @"_UIViewGlass"]) {
        Class cls = NSClassFromString(name);
        printf("CLASS %s %s\n",name.UTF8String,cls ? "YES" : "NO");
        for (Class current=cls; current && current != UIView.class && current != CALayer.class; current=class_getSuperclass(current)) {
            unsigned int count=0;
            objc_property_t *props=class_copyPropertyList(current,&count);
            for (unsigned int i=0;i<count;i++) printf("P %s %s\n",property_getName(props[i]),property_getAttributes(props[i]));
            free(props);
            Method *methods=class_copyMethodList(current,&count);
            for (unsigned int i=0;i<count;i++) {
                NSString *method=NSStringFromSelector(method_getName(methods[i]));
                if ([method.localizedLowercaseString containsString:@"source"] || [method.localizedLowercaseString containsString:@"glass"]
                    || [method.localizedLowercaseString containsString:@"tint"] || [method.localizedLowercaseString containsString:@"style"]
                    || [method.localizedLowercaseString containsString:@"luma"] || [method.localizedLowercaseString containsString:@"render"] || [method hasPrefix:@"init"])
                    printf("M %s %s\n",method.UTF8String,method_getTypeEncoding(methods[i]));
            }
            free(methods);
        }
    }
    fflush(stdout);
}

void DYPlusShowMediaPortalPreview(UIWindow *window) {
    UIViewController *controller=[UIViewController new];
    controller.view.backgroundColor=UIColor.blackColor;
    window.rootViewController=controller;
    DYPlusTestMetalSource *source=[[DYPlusTestMetalSource alloc] initWithFrame:CGRectMake(0,80,window.bounds.size.width,window.bounds.size.height-180)];
    source.backgroundColor=UIColor.clearColor;
    UILabel *text=[[UILabel alloc] initWithFrame:source.bounds];
    text.text=@"原生视频图层";text.textAlignment=NSTextAlignmentCenter;text.textColor=UIColor.whiteColor;
    [source addSubview:text]; [controller.view addSubview:source];
    UIView *canvas=[[UIView alloc] initWithFrame:window.bounds];
    canvas.backgroundColor=UIColor.blackColor;canvas.clipsToBounds=YES;canvas.userInteractionEnabled=NO;
    [controller.view addSubview:canvas];
    [canvas addSubview:source];
    source.frame=canvas.bounds;text.frame=source.bounds;
    [source renderBlue:YES];
    __block BOOL blue=YES;
    [NSTimer scheduledTimerWithTimeInterval:2 repeats:YES block:^(__unused NSTimer *timer) {
        blue=!blue;[source renderBlue:blue];
    }];
}
