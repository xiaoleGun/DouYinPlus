#import "Services/Preferences/DYPlusSwitchManager.h"
#import "Services/Media/DYPlusManager.h"
#import "Settings/DYPlusSettingViewController.h"
#import "Core/Utilities/DYPlusUtils.h"
#if __has_include(<UIKit/UIKit.h>)
#import <UIKit/UIKit.h>

// 子分组折叠兼容：优先取表格当前可见条目（子分组标题 + 已展开子分组），否则回退完整分区。
static NSArray<DYPlusSettingItem *> *DYPlusVisibleSettingItems(UITableView *tableView,
                                                           NSInteger section,
                                                           NSArray<NSArray<DYPlusSettingItem *> *> *settingSections) {
    id dataSource = tableView.dataSource;
    if ([dataSource isKindOfClass:[DYPlusSettingViewController class]]) {
        NSArray<DYPlusSettingItem *> *visible = [(DYPlusSettingViewController *)dataSource visibleItemsForSection:section];
        if (visible) {
            return visible;
        }
    }
    if (section >= 0 && section < (NSInteger)settingSections.count) {
        return settingSections[section];
    }
    return @[];
}

#else
@class UISwitch, UITableView, UITableViewCell, UIView;
#endif

// 全局锁来保护设置修改
static NSLock *settingsLock = nil;

@implementation DYPlusSwitchManager

+ (void)initialize {
    if (self == [DYPlusSwitchManager class]) {
        settingsLock = [[NSLock alloc] init];
    }
}

+ (instancetype)sharedManager {
    static DYPlusSwitchManager *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[DYPlusSwitchManager alloc] init];
    });
    return instance;
}

- (void)handleSwitchToggled:(UISwitch *)sender 
                  withItem:(DYPlusSettingItem *)item 
                   section:(NSInteger)section 
                       row:(NSInteger)row
                 tableView:(UITableView *)tableView
          settingSections:(NSArray<NSArray<DYPlusSettingItem *> *> *)settingSections {
    
    if (!sender || !item) {
        return;
    }
    
    @try {
        // 保存设置值
        [[NSUserDefaults standardUserDefaults] setBool:[sender isOn] forKey:item.key];
        [[NSUserDefaults standardUserDefaults] synchronize];

        // 处理特殊开关类型与依赖关系后再次刷新配置缓存，再广播变更通知
        DYPlusConfigCacheInvalidate();
        [self handleSpecialSwitchTypes:item sender:sender section:section tableView:tableView settingSections:settingSections];

        // 互斥逻辑：按钮大/中/小只能选一个
        if (([item.key isEqualToString:@"DYYYCustomAlbumSizeLarge"] ||
             [item.key isEqualToString:@"DYYYCustomAlbumSizeMedium"] ||
             [item.key isEqualToString:@"DYYYCustomAlbumSizeSmall"]) && [sender isOn]) {
            [self updateMutuallyExclusiveSwitches:section 
                                  excludingItemKey:item.key 
                                         tableView:tableView 
                                  settingSections:settingSections];
        }

        // 处理功能提示
        [self showToastForItem:item enabled:[sender isOn]];

        // 处理开关依赖关系
        [self updateSwitchDependencies:item.key 
                             isEnabled:[sender isOn] 
                               section:section
                             tableView:tableView 
                      settingSections:settingSections];

        DYPlusConfigCacheInvalidate();
        // 发送设置变更通知
        [self postSettingChangeNotification:item.key enabled:[sender isOn]];

    } @catch (NSException *exception) {
        NSLog(@"开关切换失败: %@", exception);
        // 恢复开关状态
        [sender setOn:![sender isOn] animated:NO];
    }
}

- (void)handleSpecialSwitchTypes:(DYPlusSettingItem *)item 
                          sender:(UISwitch *)sender
                         section:(NSInteger)section
                       tableView:(UITableView *)tableView
                settingSections:(NSArray<NSArray<DYPlusSettingItem *> *> *)settingSections {
    
    // 处理属地显示子开关的特殊逻辑
    if ([item.key hasPrefix:@"DYYYisEnableArea"] && ![item.key isEqualToString:@"DYYYisEnableArea"]) {
        BOOL parentEnabled = [[NSUserDefaults standardUserDefaults] boolForKey:@"DYYYisEnableArea"];
        [sender setEnabled:parentEnabled];
        BOOL isOn = parentEnabled ? [[NSUserDefaults standardUserDefaults] boolForKey:item.key] : NO;
        [sender setOn:isOn animated:NO];
    }
    
    // 处理日期时间格式的互斥逻辑
    if ([item.key hasPrefix:@"DYYYDateTimeFormat_"] && [sender isOn]) {
        [self updateDateTimeFormatExclusiveSwitch:section currentKey:item.key tableView:tableView settingSections:settingSections];
        
        // 确保主开关也开启
        [[NSUserDefaults standardUserDefaults] setBool:YES forKey:@"DYYYShowDateTime"];
        [self updateDateTimeFormatMainSwitchUI:section tableView:tableView settingSections:settingSections];
    }
    
    // 只有评论区的两套材质互斥；底栏、分享与通知的玻璃应能独立使用。
    // 运行时若两者同时为开，液态玻璃优先生效（DYYYLegacyCommentBlurActive 会放行）。
    if ([sender isOn]) {
        NSArray<NSString *> *liquidGlassKeys = @[
            @"DYYYCommentGlass",
            @"DYYYCommentGlassClear"
        ];
        if ([item.key isEqualToString:@"DYYYisEnableCommentBlur"]) {
            for (NSString *liquidKey in liquidGlassKeys) {
                [self syncLinkedSwitch:liquidKey enabled:NO tableView:tableView settingSections:settingSections];
            }
        } else if ([liquidGlassKeys containsObject:item.key]) {
            [self syncLinkedSwitch:@"DYYYisEnableCommentBlur" enabled:NO tableView:tableView settingSections:settingSections];
        } else if ([item.key isEqualToString:@"DYYYEnabshijianjindu"]) {
            [self syncLinkedSwitch:@"DYYYHideTimeProgress" enabled:NO tableView:tableView settingSections:settingSections];
        } else if ([item.key isEqualToString:@"DYYYHideTimeProgress"]) {
            [self syncLinkedSwitch:@"DYYYEnabshijianjindu" enabled:NO tableView:tableView settingSections:settingSections];
        }
    }
    
    // 处理ABTest功能
    if ([item.key isEqualToString:@"DYYYABTestBlockEnabled"]) {
        [self handleABTestBlockEnabled:[sender isOn]];
    } else if ([item.key isEqualToString:@"DYYYABTestPatchEnabled"]) {
        [self handleABTestPatchEnabled:[sender isOn]];
    }
}

- (void)updateMutuallyExclusiveSwitches:(NSInteger)section 
                        excludingItemKey:(NSString *)excludedKey
                               tableView:(UITableView *)tableView
                        settingSections:(NSArray<NSArray<DYPlusSettingItem *> *> *)settingSections {
    
    if (section >= settingSections.count) {
        return;
    }
    
    NSArray<DYPlusSettingItem *> *sectionItems = DYPlusVisibleSettingItems(tableView, section, settingSections);
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    
    for (NSUInteger row = 0; row < sectionItems.count; row++) {
        DYPlusSettingItem *item = sectionItems[row];
        if (([item.key isEqualToString:@"DYYYCustomAlbumSizeSmall"] ||
             [item.key isEqualToString:@"DYYYCustomAlbumSizeMedium"] ||
             [item.key isEqualToString:@"DYYYCustomAlbumSizeLarge"]) &&
            ![item.key isEqualToString:excludedKey]) {
            
            // 先更新数据
            [defaults setBool:NO forKey:item.key];
            
            // 再更新UI（如果cell可见）
            NSIndexPath *cellPath = [NSIndexPath indexPathForRow:row inSection:section];
            UITableViewCell *cell = [tableView cellForRowAtIndexPath:cellPath];
                id accessoryView = cell ? [cell valueForKey:@"accessoryView"] : nil;
                if (accessoryView && [accessoryView isKindOfClass:[UISwitch class]]) {
                    UISwitch *cellSwitch = (UISwitch *)accessoryView;
                    [cellSwitch setOn:NO animated:NO];
                }
        }
    }
    [defaults synchronize];
}

- (void)updateSubSwitchesInSection:(NSInteger)section 
                          withKeys:(NSArray<NSString *> *)keys 
                           enabled:(BOOL)enabled
                         tableView:(UITableView *)tableView
                  settingSections:(NSArray<NSArray<DYPlusSettingItem *> *> *)settingSections {
    
    if (section >= settingSections.count) {
        return;
    }
    
    [settingsLock lock]; // 加锁保护
    
    @try {
        // 获取当前section的items
        NSArray<DYPlusSettingItem *> *sectionItems = DYPlusVisibleSettingItems(tableView, section, settingSections);
        
        // 先更新数据并失效缓存
        NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
        for (NSString *key in keys) {
            [defaults setBool:enabled forKey:key];
        }
        [defaults synchronize];
        DYPlusConfigCacheInvalidate();
        
        // 再更新UI
        for (NSUInteger row = 0; row < sectionItems.count; row++) {
            DYPlusSettingItem *item = sectionItems[row];
            
            // 子分组标题行 key 为 nil，跳过（NSArray containsObject:nil 会抛异常）
            if (item.key && [keys containsObject:item.key]) {
                NSIndexPath *cellPath = [NSIndexPath indexPathForRow:row inSection:section];
                UITableViewCell *cell = [tableView cellForRowAtIndexPath:cellPath];
                
                id accessoryView = cell ? [cell valueForKey:@"accessoryView"] : nil;
                if (accessoryView && [accessoryView isKindOfClass:[UISwitch class]]) {
                    UISwitch *switchControl = (UISwitch *)accessoryView;
                    [switchControl setOn:enabled animated:NO];
                }
            }
        }
    }
    @finally {
        [settingsLock unlock];
    }
}

- (void)updateSwitchDependencies:(NSString *)key 
                       isEnabled:(BOOL)enabled 
                         section:(NSInteger)section
                       tableView:(UITableView *)tableView
                settingSections:(NSArray<NSArray<DYPlusSettingItem *> *> *)settingSections {
    
    if (section >= settingSections.count) {
        return;
    }
    
    // 处理清屏功能子选项：默认开启隐藏进度（仍可拖动），互斥移除进度
    if ([key isEqualToString:@"DYYYEnableFloatClearButton"]) {
        NSArray<NSString *> *subKeys = @[
            @"DYYYHideDanmaku",
            @"DYYYHideTimeProgress",
            @"DYYYHideChapter",
            @"DYYYHideSlider",
            @"DYYYHideTabBar",
            @"DYYYHideSpeed"
        ];
        if (enabled) {
            [self syncLinkedSwitch:@"DYYYEnabshijianjindu" enabled:NO tableView:tableView settingSections:settingSections];
            [self updateSubSwitchesInSection:section 
                                    withKeys:subKeys 
                                     enabled:enabled
                                   tableView:tableView 
                            settingSections:settingSections];
        }
    }
    // 处理长按功能子选项
    else if ([key isEqualToString:@"DYYYLongPressDownload"]) {
        NSArray<NSString *> *subKeys = @[
            @"DYYYLongPressSaveVideo",
            @"DYYYLongPressSaveAudio", 
            @"DYYYEnableFLEX",
            @"DYYYLongPressPip",
            @"DYYYLongPressSaveCurrentImage",
            @"DYYYLongPressSaveAllImages",
            @"DYYYLongPressCopyLink",
            @"DYYYLongPressApiDownload",
            @"DYYYLongPressFilterUser",
            @"DYYYLongPressFilterTitle",
            @"DYYYLongPressTimerClose",
            @"DYYYLongPressCreateVideo"
        ];
        [self updateSubSwitchesInSection:section 
                                withKeys:subKeys 
                                 enabled:enabled
                               tableView:tableView 
                        settingSections:settingSections];
    }

    // 处理时间属地显示的子选项
    else if ([key isEqualToString:@"DYYYisEnableArea"]) {
        [self updateAreaSubSwitchesUI:section enabled:enabled tableView:tableView settingSections:settingSections];
    }
    // 处理视频显示日期时间的子选项
    else if ([key isEqualToString:@"DYYYShowDateTime"]) {
        [self updateDateTimeFormatSubSwitchesUI:section enabled:enabled tableView:tableView settingSections:settingSections];
    }
    // 处理双击功能子选项
    else if ([key isEqualToString:@"DYYYEnableDoubleOpenAlertController"]) {
        NSArray<NSString *> *subKeys = @[
            @"DYYYDoubleTapDownload", 
            @"DYYYDoubleTapDownloadAudio", 
            @"DYYYDoubleTapCopyDesc", 
            @"DYYYDoubleTapComment", 
            @"DYYYDoubleTapLike", 
            @"DYYYEnablePipPlayer",
            @"DYYYDoubleTapshowSharePanel", 
            @"DYYYDoubleTapshowDislikeOnVideo", 
            @"DYYYDoubleInterfaceDownload"
        ];
        [self updateSubSwitchesInSection:section withKeys:subKeys enabled:enabled tableView:tableView settingSections:settingSections];
    }
    // 处理主页自定义总开关
    else if ([key isEqualToString:@"DYYYEnableSocialStatsCustom"]) {
        // 这里不需要更新子开关，因为它们是文本框，不是开关
    }
    // 处理视频自定义总开关
    else if ([key isEqualToString:@"DYYYEnableVideoStatsCustom"]) {
        // 这里不需要更新子开关，因为它们是文本框，不是开关
    }
}

// 将目标开关与当前开关联动：更新默认值并刷新对应 UI（若 cell 可见）
- (void)syncLinkedSwitch:(NSString *)targetKey
                 enabled:(BOOL)enabled
                tableView:(UITableView *)tableView
         settingSections:(NSArray<NSArray<DYPlusSettingItem *> *> *)settingSections {
    @try {
        [[NSUserDefaults standardUserDefaults] setBool:enabled forKey:targetKey];
        [[NSUserDefaults standardUserDefaults] synchronize];
        DYPlusConfigCacheInvalidate();
        [[NSNotificationCenter defaultCenter] postNotificationName:@"DYYYSettingChanged"
                                                            object:nil
                                                          userInfo:@{@"key": targetKey, @"value": @(enabled)}];

        // 遍历所有 section，找到对应的开关并刷新 UI
        for (NSInteger sec = 0; sec < (NSInteger)settingSections.count; sec++) {
            NSArray<DYPlusSettingItem *> *items = DYPlusVisibleSettingItems(tableView, sec, settingSections);
            for (NSUInteger row = 0; row < items.count; row++) {
                DYPlusSettingItem *item = items[row];
                if ([item.key isEqualToString:targetKey]) {
                    NSIndexPath *cellPath = [NSIndexPath indexPathForRow:(NSInteger)row inSection:sec];
                    UITableViewCell *cell = [tableView cellForRowAtIndexPath:cellPath];
                    id accessoryView = cell ? [cell valueForKey:@"accessoryView"] : nil;
                    if (accessoryView && [accessoryView isKindOfClass:[UISwitch class]]) {
                        UISwitch *switchControl = (UISwitch *)accessoryView;
                        [switchControl setOn:enabled animated:NO];
                    }
                    return; // 找到并更新一次即可
                }
            }
        }
    } @catch (NSException *exception) {
        NSLog(@"DYYY: syncLinkedSwitch 异常: %@", exception);
    }
}

// 从 DYYYSettingViewController 转移过来的方法
- (void)updateAreaSubSwitchesUI:(NSInteger)section 
                        enabled:(BOOL)enabled
                      tableView:(UITableView *)tableView
               settingSections:(NSArray<NSArray<DYPlusSettingItem *> *> *)settingSections {
    
    NSArray<NSString *> *areaSubKeys = @[
        @"DYYYisEnableAreaProvince",
        @"DYYYisEnableAreaCity", 
        @"DYYYisEnableAreaDistrict", 
        @"DYYYisEnableAreaStreet"
    ];
    
    if (section >= settingSections.count) {
        return;
    }
    
    NSArray<DYPlusSettingItem *> *sectionItems = DYPlusVisibleSettingItems(tableView, section, settingSections);
    
    for (NSUInteger row = 0; row < sectionItems.count; row++) {
        DYPlusSettingItem *item = sectionItems[row];
        
        // 子分组标题行 key 为 nil，跳过（NSArray containsObject:nil 会抛异常）
        if (item.key && [areaSubKeys containsObject:item.key]) {
            NSIndexPath *cellPath = [NSIndexPath indexPathForRow:row inSection:section];
            UITableViewCell *cell = [tableView cellForRowAtIndexPath:cellPath];
            
            if (cell) {
                id accessoryView = [cell valueForKey:@"accessoryView"];
                if (accessoryView && [accessoryView isKindOfClass:[UISwitch class]]) {
                    UISwitch *switchControl = (UISwitch *)accessoryView;
                    switchControl.enabled = enabled;
                    BOOL isOn = [[NSUserDefaults standardUserDefaults] boolForKey:item.key];
                    [switchControl setOn:isOn animated:NO];
                }
            }
        }
    }
}

- (void)updateAreaMainSwitchUI:(NSInteger)section
                     tableView:(UITableView *)tableView
              settingSections:(NSArray<NSArray<DYPlusSettingItem *> *> *)settingSections {
    
    NSArray<DYPlusSettingItem *> *sectionItems = DYPlusVisibleSettingItems(tableView, section, settingSections);
    
    for (NSUInteger row = 0; row < sectionItems.count; row++) {
        DYPlusSettingItem *item = sectionItems[row];
        
        if ([item.key isEqualToString:@"DYYYisEnableArea"]) {
            NSIndexPath *cellPath = [NSIndexPath indexPathForRow:row inSection:section];
            UITableViewCell *cell = [tableView cellForRowAtIndexPath:cellPath];
            
            // 增加nil检查
            if (cell) {
                id accessoryView = [cell valueForKey:@"accessoryView"];
                if (accessoryView && [accessoryView isKindOfClass:[UISwitch class]]) {
                    UISwitch *mainSwitch = (UISwitch *)accessoryView;
                    BOOL shouldBeOn = [[NSUserDefaults standardUserDefaults] boolForKey:@"DYYYisEnableArea"];
                    [mainSwitch setOn:shouldBeOn animated:NO];
                }
            }
            break;
        }
    }
}

- (void)updateDateTimeFormatSubSwitchesUI:(NSInteger)section 
                                  enabled:(BOOL)enabled
                                tableView:(UITableView *)tableView
                         settingSections:(NSArray<NSArray<DYPlusSettingItem *> *> *)settingSections {
    
    NSArray<DYPlusSettingItem *> *sectionItems = DYPlusVisibleSettingItems(tableView, section, settingSections);
    
    for (NSUInteger row = 0; row < sectionItems.count; row++) {
        DYPlusSettingItem *item = sectionItems[row];
        
        if ([item.key hasPrefix:@"DYYYDateTimeFormat_"]) {
            // 直接更新数据，确保状态一致
            [[NSUserDefaults standardUserDefaults] setBool:enabled forKey:item.key];
            
            // 更新UI（如果单元格可见）
            NSIndexPath *cellPath = [NSIndexPath indexPathForRow:row inSection:section];
            UITableViewCell *cell = [tableView cellForRowAtIndexPath:cellPath];
            
            // 添加保护
            if (cell) {
                id accessoryView = [cell valueForKey:@"accessoryView"];
                if (accessoryView && [accessoryView isKindOfClass:[UISwitch class]]) {
                    UISwitch *subSwitch = (UISwitch *)accessoryView;
                    [subSwitch setOn:enabled animated:NO];
                }
            }
        }
    }
    
    // 确保同步数据
    [[NSUserDefaults standardUserDefaults] synchronize];
}

- (void)updateDateTimeFormatMainSwitchUI:(NSInteger)section
                               tableView:(UITableView *)tableView
                        settingSections:(NSArray<NSArray<DYPlusSettingItem *> *> *)settingSections {
    
    NSArray<DYPlusSettingItem *> *sectionItems = DYPlusVisibleSettingItems(tableView, section, settingSections);
    
    for (NSUInteger row = 0; row < sectionItems.count; row++) {
        DYPlusSettingItem *item = sectionItems[row];
        
        if ([item.key isEqualToString:@"DYYYShowDateTime"]) {
            NSIndexPath *cellPath = [NSIndexPath indexPathForRow:row inSection:section];
            UITableViewCell *cell = [tableView cellForRowAtIndexPath:cellPath];
            
            // 增加nil检查
            if (cell) {
                id accessoryView = [cell valueForKey:@"accessoryView"];
                if (accessoryView && [accessoryView isKindOfClass:[UISwitch class]]) {
                    UISwitch *mainSwitch = (UISwitch *)accessoryView;
                    BOOL shouldBeOn = [[NSUserDefaults standardUserDefaults] boolForKey:@"DYYYShowDateTime"];
                    [mainSwitch setOn:shouldBeOn animated:NO];
                }
            }
            break;
        }
    }
}

- (void)updateDateTimeFormatExclusiveSwitch:(NSInteger)section 
                                 currentKey:(NSString *)currentKey
                                  tableView:(UITableView *)tableView
                           settingSections:(NSArray<NSArray<DYPlusSettingItem *> *> *)settingSections {
    
    NSArray<NSString *> *allFormatKeys = @[@"DYYYDateTimeFormat_YMDHM", 
                                          @"DYYYDateTimeFormat_MDHM", 
                                          @"DYYYDateTimeFormat_HMS", 
                                          @"DYYYDateTimeFormat_HM", 
                                          @"DYYYDateTimeFormat_YMD"];
    
    // 先更新数据
    for (NSString *key in allFormatKeys) {
        [[NSUserDefaults standardUserDefaults] setBool:[key isEqualToString:currentKey] forKey:key];
    }
    
    // 再更新UI
    NSArray<DYPlusSettingItem *> *sectionItems = DYPlusVisibleSettingItems(tableView, section, settingSections);
    
    for (NSUInteger row = 0; row < sectionItems.count; row++) {
        DYPlusSettingItem *item = sectionItems[row];
        
        if ([item.key hasPrefix:@"DYYYDateTimeFormat_"]) {
            NSIndexPath *cellPath = [NSIndexPath indexPathForRow:row inSection:section];
            UITableViewCell *cell = [tableView cellForRowAtIndexPath:cellPath];
            
            // 增加nil检查
            if (cell) {
                id accessoryView = [cell valueForKey:@"accessoryView"];
                if (accessoryView && [accessoryView isKindOfClass:[UISwitch class]]) {
                    UISwitch *subSwitch = (UISwitch *)accessoryView;
                    [subSwitch setOn:[item.key isEqualToString:currentKey] animated:NO];
                }
            }
        }
    }
}

- (void)handleABTestBlockEnabled:(BOOL)enabled {
    [[NSUserDefaults standardUserDefaults] setBool:enabled forKey:@"DYYYABTestBlockEnabled"];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

- (void)handleABTestPatchEnabled:(BOOL)enabled {
    [[NSUserDefaults standardUserDefaults] setBool:enabled forKey:@"DYYYABTestPatchEnabled"];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

- (void)showToastForItem:(DYPlusSettingItem *)item enabled:(BOOL)enabled {
    NSString *message = nil;
    
    if ([item.key isEqualToString:@"DYYYStreamlinethesidebar"]) {
        message = enabled ? @"侧栏简化已启用，重新打开侧栏生效" : @"侧栏简化已关闭";
    }
    else if ([item.key isEqualToString:@"DYYYisDarkKeyBoard"]) {
        message = enabled ? @"深色键盘已启用" : @"深色键盘已关闭";
    }
    else if ([item.key isEqualToString:@"DYYYisEnableAutoPlay"]) {
        message = enabled ? @"自动播放已启用，重启应用生效" : @"自动播放已关闭";
    }
    else if ([item.key isEqualToString:@"DYYYisEnableModern"]) {
        message = enabled ? @"现代面板已启用" : @"现代面板已关闭";
    }
    else if ([item.key isEqualToString:@"DYYYEnableSaveAvatar"]) {
        message = enabled ? @"保存头像功能已启用" : @"保存头像功能已关闭";
    }
    else if ([item.key isEqualToString:@"DYYYfollowTips"]) {
        message = enabled ? @"关注二次确认已启用" : @"关注二次确认已关闭";
    }
    else if ([item.key isEqualToString:@"DYYYcollectTips"]) {
        message = enabled ? @"收藏二次确认已启用" : @"收藏二次确认已关闭";
    }
    else if ([item.key isEqualToString:@"DYYYABTestBlockEnabled"]) {
        message = enabled ? @"已启用ABTest拦截" : @"已关闭ABTest拦截";
    }
    else if ([item.key isEqualToString:@"DYYYABTestPatchEnabled"]) {
        message = enabled ? @"已启用ABTest补丁模式" : @"已关闭ABTest补丁模式";
    }
    
    if (message) {
        [DYPlusManager showToast:message];
    }
}

- (void)postSettingChangeNotification:(NSString *)key enabled:(BOOL)enabled {
    if (key.length == 0) {
        return;
    }
    // 统一广播配置变更通知，确保全屏、玻璃、进度与隐藏规则均能即时刷新
    [[NSNotificationCenter defaultCenter] postNotificationName:@"DYYYSettingChanged"
                                                        object:nil
                                                      userInfo:@{@"key": key, @"value": @(enabled)}];
}

@end
