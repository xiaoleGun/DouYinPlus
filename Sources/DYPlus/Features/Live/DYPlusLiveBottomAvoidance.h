#import <UIKit/UIKit.h>

#ifdef __cplusplus
extern "C" {
#endif

BOOL DYPlusLiveBottomAvoidanceHandlesView(UIView *view);
BOOL DYPlusLivePreviewOwnsView(UIView *view);
void DYPlusLiveApplyTextBottomAvoidance(UIView *view);
void DYPlusLivePrepareTextBottomAvoidance(UIView *view);
void DYPlusLiveRefreshBottomAvoidance(void);
void DYPlusLiveRefreshForInteractionView(UIView *view);
void DYPlusLiveScheduleForView(UIView *view);
void DYPlusLiveInformationDidWriteGeometry(UIView *view);

#ifdef __cplusplus
}
#endif
