#import "Core/Storage/DYPlusPaths.h"
#import <sys/stat.h>

@implementation DYPlusPaths

+ (NSString *)documentsDir {
    return NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
}

+ (NSString *)dyplusRootDir {
    return [[self documentsDir] stringByAppendingPathComponent:@"DYPlus"];
}

+ (NSString *)iconsDir {
    return [[self dyplusRootDir] stringByAppendingPathComponent:@"Icons"];
}

+ (NSString *)abTestDir {
    return [[self dyplusRootDir] stringByAppendingPathComponent:@"ABTest"];
}

+ (NSString *)backupDir {
    return [[self dyplusRootDir] stringByAppendingPathComponent:@"Backup"];
}

+ (NSString *)tempDir {
    return [[self dyplusRootDir] stringByAppendingPathComponent:@"Temp"];
}

+ (NSString *)logsDir {
    return [[self dyplusRootDir] stringByAppendingPathComponent:@"Logs"];
}

#pragma mark - 旧文件一次性迁移（幂等 move，失败或冲突保留原文件）

static void DYPlusMigrateFile(NSString *oldPath, NSString *newPath) {
    NSFileManager *fm = [NSFileManager defaultManager];
    if ([fm fileExistsAtPath:oldPath] && ![fm fileExistsAtPath:newPath]) {
        [fm moveItemAtPath:oldPath toPath:newPath error:nil];
    }
}

// 目录内全部文件迁移（成功后删除空旧目录）
static void DYPlusMigrateDirectoryContents(NSString *oldDir, NSString *newDir) {
    NSFileManager *fm = [NSFileManager defaultManager];
    // 不沿符号链接递归，不覆盖新目录的同名文件；冲突保留在旧目录。
    NSDictionary *oldAttributes=[fm attributesOfItemAtPath:oldDir error:nil];
    NSDictionary *newAttributes=[fm attributesOfItemAtPath:newDir error:nil];
    if (![oldAttributes[NSFileType] isEqual:NSFileTypeDirectory]
        || ![newAttributes[NSFileType] isEqual:NSFileTypeDirectory]) return;
    NSArray<NSString *> *files = [fm contentsOfDirectoryAtPath:oldDir error:nil];
    for (NSString *name in files) {
        NSString *oldPath=[oldDir stringByAppendingPathComponent:name];
        NSString *newPath=[newDir stringByAppendingPathComponent:name];
        if ([fm fileExistsAtPath:newPath]) DYPlusMigrateDirectoryContents(oldPath,newPath);
        else DYPlusMigrateFile(oldPath,newPath);
    }
    // 空目录清理
    NSArray<NSString *> *remaining = [fm contentsOfDirectoryAtPath:oldDir error:nil];
    if (remaining && remaining.count == 0) {
        [fm removeItemAtPath:oldDir error:nil];
    }
}

static void DYPlusMigrateLegacyFiles(void) {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *legacy=[[DYPlusPaths documentsDir] stringByAppendingPathComponent:@"DYYY"];
    NSString *root=[DYPlusPaths dyplusRootDir];
    // 首次升级直接重命名同一 Documents 内的目录，不复制大文件。
    if ([[fm attributesOfItemAtPath:legacy error:nil][NSFileType] isEqual:NSFileTypeDirectory])
        DYPlusMigrateFile(legacy,root);
    for (NSString *dir in @[[DYPlusPaths dyplusRootDir], [DYPlusPaths iconsDir], [DYPlusPaths abTestDir],
                            [DYPlusPaths backupDir], [DYPlusPaths tempDir], [DYPlusPaths logsDir]]) {
        [fm createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    }
    DYPlusMigrateDirectoryContents(legacy,root);

    NSString *doc = [DYPlusPaths documentsDir];
    NSString *logs = [DYPlusPaths logsDir];

    // 逆向助手数据库：Documents 根 → Logs/（平铺）
    DYPlusMigrateFile([doc stringByAppendingPathComponent:@"iosnixiangzhushoutest.sqlite"],
                    [logs stringByAppendingPathComponent:@"iosnixiangzhushoutest.sqlite"]);

    // 崩溃日志：旧 CrashLogs/ 目录 → Logs/（平铺）
    DYPlusMigrateDirectoryContents([root stringByAppendingPathComponent:@"CrashLogs"], logs);

    // 图标/头像：DYYY 根 → Icons/
    for (NSString *name in @[@"like_before.png", @"like_after.png", @"comment.png",
                             @"unfavorite.png", @"favorite.png", @"share.png",
                             @"qingping.png", @"custom_album_image.png"]) {
        DYPlusMigrateFile([root stringByAppendingPathComponent:name],
                        [[DYPlusPaths iconsDir] stringByAppendingPathComponent:name]);
    }

    // ABTest 配置：DYYY 根 → ABTest/
    for (NSString *name in @[@"abtest_data_fixed.json", @"abtest_config.json"]) {
        DYPlusMigrateFile([root stringByAppendingPathComponent:name],
                        [[DYPlusPaths abTestDir] stringByAppendingPathComponent:name]);
    }

    // 设置备份：DYYY 根 DYYY_Backup_*.json → Backup/
    NSArray<NSString *> *rootFiles = [fm contentsOfDirectoryAtPath:root error:nil];
    for (NSString *name in rootFiles) {
        if ([name hasPrefix:@"DYYY_Backup_"] && [name.pathExtension isEqualToString:@"json"]) {
            DYPlusMigrateFile([root stringByAppendingPathComponent:name],
                            [[DYPlusPaths backupDir] stringByAppendingPathComponent:name]);
        }
    }
}

__attribute__((constructor)) static void DYPlusPathsMigrateOnLaunch(void) {
    @autoreleasepool {
        [DYPlusPaths runLegacyMigrationIfNeeded];
    }
}

+ (void)runLegacyMigrationIfNeeded {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        DYPlusMigrateLegacyFiles();
    });
}

@end
