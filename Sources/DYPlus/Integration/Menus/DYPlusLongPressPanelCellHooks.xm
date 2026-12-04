//
//  DYPlusLongPressPanelCellHooks.xm
//  DYYY
//
//  长按面板横向设置 cell、交互 cell、评论分享 cell 与评论长按过滤组。
//

#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "Integration/Headers/DYPlusAwemeHeaders.h"
#import "Integration/Menus/DYPlusLongPressPanelSupport.h"

%hook AWEModernLongPressHorizontalSettingCell

- (CGSize)collectionView:(UICollectionView *)collectionView layout:(UICollectionViewLayout *)layout sizeForItemAtIndexPath:(NSIndexPath *)indexPath {
    if (self.longPressViewGroupModel && [self.longPressViewGroupModel isDYPlusCustomGroup]) {
        if (self.dataArray && indexPath.item < self.dataArray.count) {
            CGFloat totalWidth = collectionView.bounds.size.width;
            NSInteger itemCount = self.dataArray.count;
            CGFloat itemWidth = totalWidth / itemCount;
            return CGSizeMake(itemWidth, 73);
        }
        return CGSizeMake(73, 73);
    }

    return %orig;
}

%end

%hook AWEModernLongPressInteractiveCell

- (CGSize)collectionView:(UICollectionView *)collectionView layout:(UICollectionViewLayout *)layout sizeForItemAtIndexPath:(NSIndexPath *)indexPath {
    if (self.longPressViewGroupModel && [self.longPressViewGroupModel isDYPlusCustomGroup]) {
        if (self.dataArray && indexPath.item < self.dataArray.count) {
            NSInteger itemCount = self.dataArray.count;
            CGFloat totalWidth = collectionView.bounds.size.width - 12 * (itemCount - 1);
            CGFloat itemWidth = totalWidth / itemCount;
            return CGSizeMake(itemWidth, 73);
        }
        return CGSizeMake(73, 73);
    }

    return %orig;
}

%end

%hook AWEIMCommentShareUserHorizontalCollectionViewCell

- (void)layoutSubviews {
    %orig;
}

%end

%hook AWEIMCommentShareUserHorizontalSectionController

- (CGSize)sizeForItemAtIndex:(NSInteger)index model:(id)model collectionViewSize:(CGSize)size {
    // 如果设置了隐藏评论分享功能，返回零大小
    if ([[NSUserDefaults standardUserDefaults] boolForKey:@"DYYYHideCommentShareToFriends"]) {
        return CGSizeZero;
    }
    return %orig;
}

- (void)configCell:(id)cell index:(NSInteger)index model:(id)model {
    // 如果设置了隐藏评论分享功能，不进行配置
    if ([[NSUserDefaults standardUserDefaults] boolForKey:@"DYYYHideCommentShareToFriends"]) {
        return;
    }
    %orig;
}
%end

static BOOL DYPlusShouldFilterCommentLongPressElement(id item) {
    NSString *className = NSStringFromClass([item class]);
    if (!className.length) {
        return NO;
    }
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    return ([className isEqualToString:@"AWECommentIMSwiftImpl.CommentLongPressPanelForwardElement"] &&
            [defaults boolForKey:@"DYYYHideCommentLongPressDaily"]) ||
           ([className isEqualToString:@"AWECommentLongPressPanelSwiftImpl.CommentLongPressPanelCopyElement"] &&
            [defaults boolForKey:@"DYYYHideCommentLongPressCopy"]) ||
           ([className isEqualToString:@"AWECommentLongPressPanelSwiftImpl.CommentLongPressPanelSaveImageElement"] &&
            [defaults boolForKey:@"DYYYHideCommentLongPressSaveImage"]) ||
           ([className isEqualToString:@"AWECommentLongPressPanelSwiftImpl.CommentLongPressPanelReportElement"] &&
            [defaults boolForKey:@"DYYYHideCommentLongPressReport"]) ||
           ([className isEqualToString:@"AWECommentStudioSwiftImpl.CommentLongPressPanelVideoReplyElement"] &&
            [defaults boolForKey:@"DYYYHideCommentLongPressVideoReply"]) ||
           ([className isEqualToString:@"AWECommentSearchSwiftImpl.CommentLongPressPanelPictureSearchElement"] &&
            [defaults boolForKey:@"DYYYHideCommentLongPressPictureSearch"]) ||
           ([className isEqualToString:@"AWECommentSearchSwiftImpl.CommentLongPressPanelSearchElement"] &&
            [defaults boolForKey:@"DYYYHideCommentLongPressSearch"]);
}

static NSArray *DYPlusFilterCommentLongPressArray(NSArray *inputArray) {
    NSMutableArray *filteredArray = nil;
    for (id item in inputArray) {
        if (DYPlusShouldFilterCommentLongPressElement(item)) {
            if (!filteredArray) {
                filteredArray = [NSMutableArray arrayWithCapacity:inputArray.count];
                for (id keepItem in inputArray) {
                    if (keepItem == item) {
                        break;
                    }
                    [filteredArray addObject:keepItem];
                }
            }
            continue;
        }
        if (filteredArray) {
            [filteredArray addObject:item];
        }
    }
    return filteredArray ? [filteredArray copy] : inputArray;
}

// 41.3.0+ 评论长按条目列表容器
@interface AWECommentLongPressPanelItemModel : NSObject
@end

%hook AWECommentLongPressPanelItemModel

- (void)setElementList:(NSArray *)elementList {
    if (![elementList isKindOfClass:[NSArray class]]) {
        %orig(elementList);
        return;
    }
    %orig(DYPlusFilterCommentLongPressArray(elementList));
}

%end

@interface DYPlusCLPForwardElement : NSObject
- (BOOL)elementShouldShow;
@end
%group DYPlusCLPForwardGroup
%hook DYPlusCLPForwardElement
- (BOOL)elementShouldShow {
    if ([[NSUserDefaults standardUserDefaults] boolForKey:@"DYYYHideCommentLongPressDaily"]) {
        return NO;
    }
    return %orig;
}
%end
%end

@interface DYPlusCLPCopyElement : NSObject
- (BOOL)elementShouldShow;
@end
%group DYPlusCLPCopyGroup
%hook DYPlusCLPCopyElement
- (BOOL)elementShouldShow {
    if ([[NSUserDefaults standardUserDefaults] boolForKey:@"DYYYHideCommentLongPressCopy"]) {
        return NO;
    }
    return %orig;
}
%end
%end

@interface DYPlusCLPReportElement : NSObject
- (BOOL)elementShouldShow;
@end
%group DYPlusCLPReportGroup
%hook DYPlusCLPReportElement
- (BOOL)elementShouldShow {
    if ([[NSUserDefaults standardUserDefaults] boolForKey:@"DYYYHideCommentLongPressReport"]) {
        return NO;
    }
    return %orig;
}
%end
%end

@interface DYPlusCLPVideoReplyElement : NSObject
- (BOOL)elementShouldShow;
@end
%group DYPlusCLPVideoReplyGroup
%hook DYPlusCLPVideoReplyElement
- (BOOL)elementShouldShow {
    if ([[NSUserDefaults standardUserDefaults] boolForKey:@"DYYYHideCommentLongPressVideoReply"]) {
        return NO;
    }
    return %orig;
}
%end
%end

@interface DYPlusCLPPictureSearchElement : NSObject
- (BOOL)elementShouldShow;
@end
%group DYPlusCLPPictureSearchGroup
%hook DYPlusCLPPictureSearchElement
- (BOOL)elementShouldShow {
    if ([[NSUserDefaults standardUserDefaults] boolForKey:@"DYYYHideCommentLongPressPictureSearch"]) {
        return NO;
    }
    return %orig;
}
%end
%end

@interface DYPlusCLPSearchElement : NSObject
- (BOOL)elementShouldShow;
@end
%group DYPlusCLPSearchGroup
%hook DYPlusCLPSearchElement
- (BOOL)elementShouldShow {
    if ([[NSUserDefaults standardUserDefaults] boolForKey:@"DYYYHideCommentLongPressSearch"]) {
        return NO;
    }
    return %orig;
}
%end
%end

// 定义过滤设置的钩子组（兼容旧版 NormalSectionViewModel）
%group DYPlusFilterSetterGroup

%hook HOOK_TARGET_OWNER_CLASS

- (void)setModelsArray:(id)arg1 {
    if (![arg1 isKindOfClass:[NSArray class]]) {
        %orig(arg1);
        return;
    }
    %orig(DYPlusFilterCommentLongPressArray((NSArray *)arg1));
}

%end
%end

%ctor {
    %init(_ungrouped);

    Class forwardClass = objc_getClass("AWECommentIMSwiftImpl.CommentLongPressPanelForwardElement");
    if (forwardClass && [forwardClass instancesRespondToSelector:@selector(elementShouldShow)]) {
        %init(DYPlusCLPForwardGroup, DYPlusCLPForwardElement = forwardClass);
    }
    Class copyClass = objc_getClass("AWECommentLongPressPanelSwiftImpl.CommentLongPressPanelCopyElement");
    if (copyClass && [copyClass instancesRespondToSelector:@selector(elementShouldShow)]) {
        %init(DYPlusCLPCopyGroup, DYPlusCLPCopyElement = copyClass);
    }
    Class reportClass = objc_getClass("AWECommentLongPressPanelSwiftImpl.CommentLongPressPanelReportElement");
    if (reportClass && [reportClass instancesRespondToSelector:@selector(elementShouldShow)]) {
        %init(DYPlusCLPReportGroup, DYPlusCLPReportElement = reportClass);
    }
    Class videoReplyClass = objc_getClass("AWECommentStudioSwiftImpl.CommentLongPressPanelVideoReplyElement");
    if (videoReplyClass && [videoReplyClass instancesRespondToSelector:@selector(elementShouldShow)]) {
        %init(DYPlusCLPVideoReplyGroup, DYPlusCLPVideoReplyElement = videoReplyClass);
    }
    Class pictureSearchClass = objc_getClass("AWECommentSearchSwiftImpl.CommentLongPressPanelPictureSearchElement");
    if (pictureSearchClass && [pictureSearchClass instancesRespondToSelector:@selector(elementShouldShow)]) {
        %init(DYPlusCLPPictureSearchGroup, DYPlusCLPPictureSearchElement = pictureSearchClass);
    }
    Class searchClass = objc_getClass("AWECommentSearchSwiftImpl.CommentLongPressPanelSearchElement");
    if (searchClass && [searchClass instancesRespondToSelector:@selector(elementShouldShow)]) {
        %init(DYPlusCLPSearchGroup, DYPlusCLPSearchElement = searchClass);
    }

    // 检查旧版评论面板类 - 先尝试第一个类名，不存在时再尝试备用类名
    Class ownerClass = objc_getClass("AWECommentLongPressPanelSwiftImpl.CommentLongPressPanelNormalSectionViewModel");
    if (!ownerClass) {
        ownerClass = objc_getClass("AWECommentLongPressPanel.NormalSectionViewModel");
    }

    if (ownerClass) {
        NSLog(@"DYYY: 成功找到评论面板类: %@", NSStringFromClass(ownerClass));
        %init(DYPlusFilterSetterGroup, HOOK_TARGET_OWNER_CLASS = ownerClass);
    }
}

