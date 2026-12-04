#import <UIKit/UIKit.h>
#ifdef __cplusplus
extern "C" {
#endif
// UI context must be queried on the main thread. Returned values are not cached.
UIWindow *DYPlusActiveWindow(void);
CGRect DYPlusActiveWindowBounds(void);
UIViewController *DYPlusVisibleViewController(UIViewController *root);
// 浮动底栏只提供实际可视边界；内容布局不依赖它的颜色、材质或实现类。
void DYPlusSetFeedBottomOverlay(UIView *overlay);
void DYPlusSetFeedNativeBottomBar(UIView *bar);
UIView *DYPlusFeedBottomBoundaryView(UIView *view);
FOUNDATION_EXPORT CGFloat const DYPlusBottomInformationTopInset;
FOUNDATION_EXPORT CGFloat const DYPlusRightInteractionTopInset;
// 临时清屏/倍速隐藏底栏时沿用最近一次真实可见的底栏位置。
void DYPlusRememberFeedBottomBoundary(UIView *view);
void DYPlusSetPlaybackOverlayActive(BOOL active);
BOOL DYPlusPlaybackOverlayUsesSavedBoundary(void);
CGFloat DYPlusFeedBottomAnchorY(UIView *root, BOOL allowSavedBoundary);
CGFloat DYPlusFeedBottomCenterY(UIView *root, BOOL allowSavedBoundary);
// 分页静止坐标：不随手指滑动把相邻页信息钉在屏幕上。
CGFloat DYPlusFeedBottomBoundaryY(UIView *root, UIView *bar);
// 只调用 runtime 已确认是无参数对象 getter 的具名视图属性。
UIView *DYPlusNamedSubview(id owner, NSString *name, UIView *root);
id DYPlusObjectProperty(id owner, NSString *name);
void DYPlusSetMediaLayoutSuspended(BOOL suspended);
BOOL DYPlusMediaLayoutSuspended(void);
#ifdef __cplusplus
}
#endif
