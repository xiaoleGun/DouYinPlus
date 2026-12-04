#import <Foundation/Foundation.h>
#import "Core/Storage/DYPlusPaths.h"
#import "Diagnostics/DYPlusCrashCatcher.h"
#import "Diagnostics/DYPlusUILog.h"

void DYPlusRunUIStallRegression(void) {
    double start=NSDate.date.timeIntervalSince1970;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC),dispatch_get_main_queue(),^{
        NSUInteger token=DYPlusUILogBeginActivity("test.deliberate_sleep");
        [NSThread sleepForTimeInterval:4.5]; // 只在隔离测试进程中制造主线程停顿。
        DYPlusUILogEndActivity(token);
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC),dispatch_get_main_queue(),^{
            DYPlusUILogFlush(^{
                NSString *text=[NSString stringWithContentsOfFile:DYPlusUILogPath() encoding:NSUTF8StringEncoding error:nil];
                BOOL lag=NO,stack=NO,recovery=NO;
                for (NSString *line in [text componentsSeparatedByString:@"\n"]) {
                    NSDictionary *row=[NSJSONSerialization JSONObjectWithData:[line dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
                    if ([row[@"time"] doubleValue]<start) continue;
                    if ([row[@"event"] isEqual:@"main_thread_lag"]) lag=YES;
                    if ([row[@"event"] isEqual:@"main_thread_stack"]) stack=[row[@"data"][@"operation"] isEqual:@"test.deliberate_sleep"]
                        && [row[@"data"][@"status"] intValue]==0 && [row[@"data"][@"frames"] count]>=2;
                    if ([row[@"event"] isEqual:@"main_thread_recovered"]) recovery=[row[@"data"][@"seconds"] doubleValue]>=2;
                }
                printf("UI STALL CAPTURE: %s lag=%d stack=%d recovery=%d\n",lag&&stack&&recovery?"PASS":"FAIL",lag,stack,recovery);fflush(stdout);exit(lag&&stack&&recovery?0:1);
            });
        });
    });
}

@interface DYPlusUILogRegression : NSObject
@property(nonatomic) NSUInteger next;
- (void)writeBatch;
@end
@implementation DYPlusUILogRegression
- (void)writeBatch {
    if (self.next<768) {
        for (NSUInteger i=0;i<32;i++) DYPlusUILogEvent(@"ring_test",@{@"test_id":@(self.next++)});
        DYPlusUILogFlush(^{[self writeBatch];});return;
    }
    NSData *bytes=[NSData dataWithContentsOfFile:DYPlusUILogPath()];
    BOOL valid=bytes.length==1048576;NSUInteger records=0,minID=NSUIntegerMax,maxID=0;
    for (NSUInteger i=0;i<512 && valid;i++) {
        id row=[NSJSONSerialization JSONObjectWithData:[bytes subdataWithRange:NSMakeRange(i*2048,2048)] options:0 error:nil];
        if (![row isKindOfClass:NSDictionary.class]) {valid=NO;break;}
        records++;
        if ([row[@"event"] isEqual:@"ring_test"]) {
            NSUInteger value=[row[@"data"][@"test_id"] unsignedIntegerValue];minID=MIN(minID,value);maxID=MAX(maxID,value);
        }
    }
    valid &= records==512 && minID>0 && minID<768 && maxID==767;
    printf("UI LOG RING: %s, bytes=%lu records=%lu retained=%lu..%lu\n",valid?"PASS":"FAIL",(unsigned long)bytes.length,(unsigned long)records,(unsigned long)minID,(unsigned long)maxID);
    fflush(stdout);if (!valid) exit(1);
    DYPlusUILogExport(^(NSURL *url){
        NSString *text=[NSString stringWithContentsOfURL:url encoding:NSUTF8StringEncoding error:nil];
        uint64_t previous=0;NSUInteger count=0;BOOL sorted=text.length>0;
        for (NSString *line in [text componentsSeparatedByString:@"\n"]) {
            if (!line.length) continue;
            NSDictionary *row=[NSJSONSerialization JSONObjectWithData:[line dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
            uint64_t seq=[row[@"seq"] unsignedLongLongValue];sorted &= seq>previous;previous=seq;count++;
        }
        BOOL ok=sorted && count==512 && [text lengthOfBytesUsingEncoding:NSUTF8StringEncoding]<=1048576;
        printf("UI LOG EXPORT: %s\n",ok?"PASS":"FAIL");fflush(stdout);exit(ok?0:1);
    });
}
@end
void DYPlusRunUILogRegression(void) { [[DYPlusUILogRegression new] writeBatch]; }

void DYPlusSeedPathMigration(void) {
    NSString *legacy=[NSSearchPathForDirectoriesInDomains(NSDocumentDirectory,NSUserDomainMask,YES).firstObject stringByAppendingPathComponent:@"DYYY"];
    NSFileManager *files=NSFileManager.defaultManager;
    for (NSString *root in @[legacy,[DYPlusPaths dyplusRootDir]])
        [files createDirectoryAtPath:[root stringByAppendingPathComponent:@"Icons"] withIntermediateDirectories:YES attributes:nil error:nil];
    [@"legacy" writeToFile:[legacy stringByAppendingPathComponent:@"Icons/DYPlusMigrationTest_only.png"] atomically:YES encoding:NSUTF8StringEncoding error:nil];
    [@"old-conflict" writeToFile:[legacy stringByAppendingPathComponent:@"Icons/DYPlusMigrationTest_conflict.png"] atomically:YES encoding:NSUTF8StringEncoding error:nil];
    [@"new-conflict" writeToFile:[[DYPlusPaths iconsDir] stringByAppendingPathComponent:@"DYPlusMigrationTest_conflict.png"] atomically:YES encoding:NSUTF8StringEncoding error:nil];
    printf("PATH MIGRATION SEEDED\n");fflush(stdout);
}
void DYPlusVerifyPathMigration(void) {
    NSString *legacy=[NSSearchPathForDirectoriesInDomains(NSDocumentDirectory,NSUserDomainMask,YES).firstObject stringByAppendingPathComponent:@"DYYY/Icons"];
    NSString *target=[DYPlusPaths iconsDir];
    NSString *(^read)(NSString *,NSString *)=^NSString *(NSString *root,NSString *name) {
        return [NSString stringWithContentsOfFile:[root stringByAppendingPathComponent:name] encoding:NSUTF8StringEncoding error:nil];
    };
    BOOL valid=[read(target,@"DYPlusMigrationTest_only.png") isEqual:@"legacy"]
        && read(legacy,@"DYPlusMigrationTest_only.png")==nil
        && [read(target,@"DYPlusMigrationTest_conflict.png") isEqual:@"new-conflict"]
        && [read(legacy,@"DYPlusMigrationTest_conflict.png") isEqual:@"old-conflict"];
    for (NSString *root in @[legacy,target]) for (NSString *name in @[@"DYPlusMigrationTest_only.png",@"DYPlusMigrationTest_conflict.png"])
        [NSFileManager.defaultManager removeItemAtPath:[root stringByAppendingPathComponent:name] error:nil];
    printf("PATH MIGRATION: %s\n",valid ? "PASS" : "FAIL");fflush(stdout);if (!valid) exit(1);
}

void DYPlusSeedCrashRetention(void) {
    NSString *directory = [DYPlusPaths logsDir];
    [NSFileManager.defaultManager createDirectoryAtPath:directory withIntermediateDirectories:YES attributes:nil error:nil];
    for (NSString *name in @[@"regression.sqlite", @"AudioReport-regression.json", @"Crash_100000.txt", @"Crash_100001.txt", @"Crash_100002.txt", @"Crash_100003.txt"])
        [@"fixture" writeToFile:[directory stringByAppendingPathComponent:name] atomically:YES encoding:NSUTF8StringEncoding error:nil];
    printf("RETENTION SEEDED\n"); fflush(stdout);
}
void DYPlusVerifyCrashRetention(void) {
    NSString *directory = [DYPlusPaths logsDir];
    NSFileManager *files = NSFileManager.defaultManager;
    BOOL valid = [files fileExistsAtPath:[directory stringByAppendingPathComponent:@"regression.sqlite"]]
        && [files fileExistsAtPath:[directory stringByAppendingPathComponent:@"AudioReport-regression.json"]]
        && ![files fileExistsAtPath:[directory stringByAppendingPathComponent:@"Crash_100000.txt"]]
        && [DYPlusCrashCatcher savedLogFilePaths].count == 3;
    for (NSString *name in @[@"regression.sqlite", @"AudioReport-regression.json", @"Crash_100000.txt", @"Crash_100001.txt", @"Crash_100002.txt", @"Crash_100003.txt"])
        [files removeItemAtPath:[directory stringByAppendingPathComponent:name] error:nil];
    printf("CRASH RETENTION: %s\n", valid ? "PASS" : "FAIL"); fflush(stdout);
    if (!valid) exit(1);
}
