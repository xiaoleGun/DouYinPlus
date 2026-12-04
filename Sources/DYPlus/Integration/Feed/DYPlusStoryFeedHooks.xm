//
//  DYPlusStoryFeedHooks.xm
//  首页故事流的全屏内容容器布局，个人作品/详情分页交给宿主。
//
#import "Integration/Common/DYPlusMainHooksShared.h"

%hook AWEStoryContainerCollectionView
- (void)layoutSubviews {
    %orig;
    // 只处理信息控件，不扩大故事分页、图片或整个交互层。
    DYPlusRefreshFeedInformationTree(self);
}
%end

%ctor { %init; }
