#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/**
 * DYPlus 文件路径集中管理
 * 所有插件产生的缓存/文件统一归入 Documents/DYPlus/ 分类目录。
 */
@interface DYPlusPaths : NSObject

+ (NSString *)dyplusRootDir;    // Documents/DYPlus
+ (NSString *)iconsDir;       // DYPlus/Icons（用户自定义图标/头像）
+ (NSString *)abTestDir;      // DYPlus/ABTest（ABTest 配置 json）
+ (NSString *)backupDir;      // DYPlus/Backup（设置备份 json）
+ (NSString *)tempDir;        // DYPlus/Temp（临时文件，用完即删）
+ (NSString *)logsDir;        // DYPlus/Logs（调试类平铺：崩溃日志 + 逆向助手数据库）

// 旧文件一次性迁移（幂等；CrashCatcher 等依赖方可在清理前显式调用保证顺序）
+ (void)runLegacyMigrationIfNeeded;

@end

NS_ASSUME_NONNULL_END
