#import "Diagnostics/DYPlusUILog.h"
#import "Core/Storage/DYPlusPaths.h"
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <stdatomic.h>
#import <sys/mman.h>
#import <sys/stat.h>
#import <fcntl.h>
#import <unistd.h>
#import <mach/mach.h>
#import <mach/vm_map.h>
#import <mach/arm/thread_status.h>
#import <mach-o/dyld.h>
#import <mach-o/loader.h>
#import <pthread.h>
#import <dlfcn.h>
#if __has_feature(ptrauth_calls)
#import <ptrauth.h>
#endif

enum { DYPlusLogSlotBytes=2048, DYPlusLogSlots=512, DYPlusLogCapacity=1048576 };
static atomic_uint gLogPending;
static atomic_uint gLogDropped;
static atomic_bool gLogHeartbeatPending, gLogActive;
static atomic_uintptr_t gMainOperation;
static _Atomic(double) gMainOperationStart;
static const char *gOperationNames[16];
static double gOperationTimes[16];
static NSUInteger gOperationDepth;
static _Atomic(thread_t) gMainThread;
static atomic_uintptr_t gMainStackLow, gMainStackHigh;
static NSArray<NSDictionary *> *gLogImageMaps;

NSUInteger DYPlusUILogBeginActivity(const char *name) {
    if (!NSThread.isMainThread) return NSNotFound;
    NSUInteger token=gOperationDepth;
    if (gOperationDepth<16) {gOperationNames[gOperationDepth]=name;gOperationTimes[gOperationDepth++]=CACurrentMediaTime();}
    atomic_store(&gMainOperationStart,gOperationTimes[gOperationDepth-1]);
    atomic_store(&gMainOperation,(uintptr_t)gOperationNames[gOperationDepth-1]);
    return token;
}
void DYPlusUILogEndActivity(NSUInteger token) {
    if (token==NSNotFound || !NSThread.isMainThread) return;
    gOperationDepth=MIN(token,gOperationDepth);
    atomic_store(&gMainOperation,gOperationDepth?(uintptr_t)gOperationNames[gOperationDepth-1]:0);
    atomic_store(&gMainOperationStart,gOperationDepth?gOperationTimes[gOperationDepth-1]:0);
}
static NSDictionary *DYPlusUILogMainStack(void) {
    NSMutableDictionary *result=[NSMutableDictionary dictionary];
    const char *operation=(const char *)atomic_load(&gMainOperation);
    double started=atomic_load(&gMainOperationStart);
    result[@"operation"]=operation?[NSString stringWithUTF8String:operation]:@"host_or_idle";
    if (started>0) result[@"operation_ms"]=@((CACurrentMediaTime()-started)*1000);
#if defined(__arm64__)
    arm_thread_state64_t state={0};mach_msg_type_number_t count=ARM_THREAD_STATE64_COUNT;
    thread_t mainThread = atomic_load_explicit(&gMainThread, memory_order_acquire);
    uintptr_t stackLow = atomic_load_explicit(&gMainStackLow, memory_order_acquire);
    uintptr_t stackHigh = atomic_load_explicit(&gMainStackHigh, memory_order_acquire);
    kern_return_t status=mainThread?thread_get_state(mainThread,ARM_THREAD_STATE64,(thread_state_t)&state,&count):KERN_INVALID_ARGUMENT;
    result[@"status"]=@(status);
    if (status==KERN_SUCCESS) {
        NSMutableArray *frames=[NSMutableArray array];
        [frames addObject:[NSString stringWithFormat:@"0x%llx",(unsigned long long)arm_thread_state64_get_pc(state)]];
        [frames addObject:[NSString stringWithFormat:@"0x%llx",(unsigned long long)arm_thread_state64_get_lr(state)]];
        uintptr_t fp=(uintptr_t)arm_thread_state64_get_fp(state);
        // 不暂停宿主线程、不在信号中运行 ObjC、不在卡住期间符号化/获取 dyld 锁。
        // 仅在已知主线程栈边界内读取 FP 链；线程并发运行时结果为 best effort。
        if (stackHigh >= 16 && stackLow < stackHigh - 16) {
            for (NSUInteger i=0;i<22 && fp>=stackLow && fp<=stackHigh-16 && !(fp&15);i++) {
                struct {uintptr_t next,ret;} frame={0};vm_size_t size=0;
                if (vm_read_overwrite(mach_task_self(),(vm_address_t)fp,sizeof(frame),(vm_address_t)&frame,&size)!=KERN_SUCCESS || size!=sizeof(frame)) break;
                uintptr_t address=frame.ret;
#if __has_feature(ptrauth_calls)
                address=(uintptr_t)ptrauth_strip((void *)address,ptrauth_key_return_address);
#endif
                [frames addObject:[NSString stringWithFormat:@"0x%llx",(unsigned long long)address]];
                if (frame.next<=fp || frame.next>stackHigh-16) break;
                fp=frame.next;
            }
        }
        result[@"frames"]=frames;result[@"best_effort"]=@YES;
    }
#else
    result[@"status"]=@"unsupported_architecture";
#endif
    return result;
}
static dispatch_queue_t DYPlusUILogQueue(void) {
    static dispatch_queue_t queue;static dispatch_once_t once;
    dispatch_once(&once,^{queue=dispatch_queue_create("com.xiaolegun.dyplus.ui-log",DISPATCH_QUEUE_SERIAL);});
    return queue;
}
NSString *DYPlusUILogPath(void) { return [[DYPlusPaths logsDir] stringByAppendingPathComponent:@"UIAuto.log"]; }
static char *gLogMap;
static uint64_t gLogSequence;
static BOOL DYPlusUILogOpen(void) {
    if (gLogMap) return YES;
    NSString *path=DYPlusUILogPath();
    [NSFileManager.defaultManager createDirectoryAtPath:path.stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:nil];
    int fd=open(path.fileSystemRepresentation,O_RDWR|O_CREAT|O_NOFOLLOW,0600);
    if (fd<0) return NO;
    struct stat info={0};BOOL fresh=fstat(fd,&info)!=0 || info.st_size!=DYPlusLogCapacity;
    if (ftruncate(fd,DYPlusLogCapacity)!=0) {close(fd);return NO;}
    void *mapped=mmap(NULL,DYPlusLogCapacity,PROT_READ|PROT_WRITE,MAP_SHARED,fd,0);close(fd);
    if (mapped==MAP_FAILED) return NO;
    gLogMap=mapped;
    if (fresh) {
        memset(gLogMap,' ',DYPlusLogCapacity);
        for (NSUInteger i=0;i<DYPlusLogSlots;i++) gLogMap[(i+1)*DYPlusLogSlotBytes-1]='\n';
    } else {
        // 重启后继续序号；恢复扫描和磁盘操作只在后台串行队列执行。
        for (NSUInteger i=0;i<DYPlusLogSlots;i++) {
            NSData *data=[NSData dataWithBytes:gLogMap+i*DYPlusLogSlotBytes length:DYPlusLogSlotBytes];
            id row=[NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
            if ([row isKindOfClass:NSDictionary.class] && [row[@"seq"] isKindOfClass:NSNumber.class])
                gLogSequence=MAX(gLogSequence,[row[@"seq"] unsignedLongLongValue]);
        }
    }
    return YES;
}
static void DYPlusUILogAppend(NSString *event,NSDictionary *fields) {
    if (!DYPlusUILogOpen()) return;
    NSDictionary *row=@{@"seq":@(++gLogSequence),@"time":@(NSDate.date.timeIntervalSince1970),@"event":event ?: @"unknown",@"data":fields ?: @{},@"dropped":@(atomic_exchange(&gLogDropped,0))};
    NSData *data=nil;
    if ([NSJSONSerialization isValidJSONObject:row]) {
        @try {
            data=[NSJSONSerialization dataWithJSONObject:row options:0 error:nil];
        } @catch (__unused NSException *exception) {
            data=nil;
        }
    }
    if (!data || data.length>=DYPlusLogSlotBytes) {
        row=@{@"seq":@(gLogSequence),@"time":@(NSDate.date.timeIntervalSince1970),@"event":@"record_omitted",@"reason":@"invalid_or_oversized"};
        data=[NSJSONSerialization dataWithJSONObject:row options:0 error:nil];
    }
    char *slot=gLogMap+((gLogSequence-1)%DYPlusLogSlots)*DYPlusLogSlotBytes;
    memset(slot,' ',DYPlusLogSlotBytes);memcpy(slot,data.bytes,data.length);slot[DYPlusLogSlotBytes-1]='\n';
}
void DYPlusUILogEvent(NSString *event,NSDictionary *fields) {
    if (atomic_fetch_add(&gLogPending,1)>=32) {atomic_fetch_sub(&gLogPending,1);atomic_fetch_add(&gLogDropped,1);return;}
    NSString *name=[event copy];NSDictionary *snapshot=[fields copy];
    dispatch_async(DYPlusUILogQueue(),^{
        @autoreleasepool {DYPlusUILogAppend(name ?: @"unknown",snapshot ?: @{});}
        atomic_fetch_sub(&gLogPending,1);
    });
}
void DYPlusUILogFlush(dispatch_block_t completion) {
    dispatch_async(DYPlusUILogQueue(),^{
        if (gLogMap) msync(gLogMap,DYPlusLogCapacity,MS_ASYNC);
        if (completion) dispatch_async(dispatch_get_main_queue(),completion);
    });
}
void DYPlusUILogExport(void (^completion)(NSURL *url)) {
    dispatch_async(DYPlusUILogQueue(),^{
        NSMutableArray *rows=[NSMutableArray array];
        if (DYPlusUILogOpen()) for (NSUInteger i=0;i<DYPlusLogSlots;i++) {
            NSData *data=[NSData dataWithBytes:gLogMap+i*DYPlusLogSlotBytes length:DYPlusLogSlotBytes];
            id row=[NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
            if ([row isKindOfClass:NSDictionary.class] && [row[@"seq"] isKindOfClass:NSNumber.class]) [rows addObject:row];
        }
        [rows sortUsingComparator:^NSComparisonResult(NSDictionary *a,NSDictionary *b){return [a[@"seq"] compare:b[@"seq"]];}];
        NSMutableData *text=[NSMutableData data];
        for (NSDictionary *row in rows) {
            NSData *line=[NSJSONSerialization dataWithJSONObject:row options:0 error:nil];
            if (line) {[text appendData:line];[text appendBytes:"\n" length:1];}
        }
        NSString *path=[[DYPlusPaths tempDir] stringByAppendingPathComponent:@"UIAuto-export.log"];
        [NSFileManager.defaultManager createDirectoryAtPath:path.stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:nil];
        NSURL *url=[text writeToFile:path atomically:YES] ? [NSURL fileURLWithPath:path] : nil;
        if (completion) dispatch_async(dispatch_get_main_queue(),^{completion(url);});
    });
}
static void DYPlusUILogImages(void) {
    NSMutableArray *maps=[NSMutableArray array];
    Dl_info ownImage={0};dladdr((const void *)&DYPlusUILogEvent,&ownImage);
    for (uint32_t i=0;i<_dyld_image_count();i++) {
        const char *path=_dyld_get_image_name(i);if (!path) continue;
        NSString *name=[NSString stringWithUTF8String:path].lastPathComponent;
        if (_dyld_get_image_header(i)!=(const struct mach_header *)ownImage.dli_fbase && ![@[@"Aweme",@"AwemeCore",@"DYPlus.dylib",@"DYPlusPreview",@"UIKitCore",@"QuartzCore",@"Foundation",@"CoreFoundation",@"libdispatch.dylib",@"libobjc.A.dylib",@"libsystem_kernel.dylib",@"libsystem_pthread.dylib",@"libsystem_c.dylib",@"libsystem_platform.dylib"] containsObject:name]) continue;
        const struct mach_header_64 *header=(const void *)_dyld_get_image_header(i);
        if (!header || header->magic!=MH_MAGIC_64 || header->sizeofcmds>65536) continue;
        const uint8_t *cursor=(const uint8_t *)(header+1),*end=cursor+header->sizeofcmds;NSString *uuid=@"unknown";
        uint64_t textStart=(uintptr_t)header,textSize=0;
        for (uint32_t j=0;j<header->ncmds && cursor+sizeof(struct load_command)<=end;j++) {
            const struct load_command *command=(const void *)cursor;
            if (command->cmdsize<sizeof(*command) || cursor+command->cmdsize>end) break;
            if (command->cmd==LC_UUID && command->cmdsize>=sizeof(struct uuid_command)) uuid=[[NSUUID alloc] initWithUUIDBytes:((const struct uuid_command *)command)->uuid].UUIDString;
            if (command->cmd==LC_SEGMENT_64 && command->cmdsize>=sizeof(struct segment_command_64)) {
                const struct segment_command_64 *segment=(const void *)command;
                if (strncmp(segment->segname,"__TEXT",16)==0) {textStart=segment->vmaddr+_dyld_get_image_vmaddr_slide(i);textSize=segment->vmsize;}
            }
            cursor+=command->cmdsize;
        }
        NSDictionary *record=@{@"name":name,@"base":[NSString stringWithFormat:@"0x%llx",(unsigned long long)(uintptr_t)header],@"uuid":uuid,@"text_start":@(textStart),@"text_size":@(textSize)};
        [maps addObject:record];DYPlusUILogAppend(@"image_map",record);
    }
    gLogImageMaps=[maps copy];
}
__attribute__((constructor)) static void DYPlusUILogInstall(void) {
    dispatch_async(dispatch_get_main_queue(),^{
        uintptr_t stackHigh=(uintptr_t)pthread_get_stackaddr_np(pthread_self());
        uintptr_t stackLow=stackHigh-pthread_get_stacksize_np(pthread_self());
        atomic_store_explicit(&gMainStackLow,stackLow,memory_order_release);
        atomic_store_explicit(&gMainStackHigh,stackHigh,memory_order_release);
        atomic_store_explicit(&gMainThread,mach_thread_self(),memory_order_release);
        atomic_store(&gLogActive,UIApplication.sharedApplication.applicationState==UIApplicationStateActive);
        DYPlusUILogEvent(@"session",@{@"os":UIDevice.currentDevice.systemVersion,@"host_version":[NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"unknown",@"capacity":@(DYPlusLogCapacity),@"build":@"native-layout-v6",@"live_preview_class":@(NSClassFromString(@"AWELiveNewPreStreamViewController")!=nil),@"live_mute_class":@(NSClassFromString(@"AWELiveCancelMuteAwemeView")!=nil),@"glass_enabled":@([NSUserDefaults.standardUserDefaults boolForKey:@"DYYYGlassTabBar"]),@"fullscreen":@([NSUserDefaults.standardUserDefaults boolForKey:@"DYYYisEnableFullScreen"])});
        for (NSNotificationName name in @[UIApplicationDidBecomeActiveNotification,UIApplicationWillResignActiveNotification])
            [NSNotificationCenter.defaultCenter addObserverForName:name object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note){
                atomic_store(&gLogActive,[note.name isEqual:UIApplicationDidBecomeActiveNotification]);
                DYPlusUILogEvent(@"lifecycle",@{@"active":@(atomic_load(&gLogActive))});DYPlusUILogFlush(nil);
            }];
    });
    dispatch_async(DYPlusUILogQueue(),^{
        DYPlusUILogImages();
        static dispatch_source_t timer;
        timer=dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER,0,0,DYPlusUILogQueue());
        dispatch_source_set_timer(timer,dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC),NSEC_PER_SEC,NSEC_PER_SEC/5);
        __block CFTimeInterval sent=0;__block NSUInteger reports=0;
        dispatch_source_set_event_handler(timer,^{
            if (gLogMap) msync(gLogMap,DYPlusLogCapacity,MS_ASYNC);
            if (!atomic_load(&gLogActive)) return;
            if (atomic_load(&gLogHeartbeatPending)) {
                double duration=CACurrentMediaTime()-sent;
                if (reports<3 && duration>2+reports*3) {
                    reports++;
                    DYPlusUILogAppend(@"main_thread_lag",@{@"seconds":@(duration),@"sample":@(reports)});
                    NSDictionary *stack=DYPlusUILogMainStack();DYPlusUILogAppend(@"main_thread_stack",stack);
                    // 环形日志可能已覆盖启动映射；重放命中的缓存，不在卡顿时调用 dyld。
                    for (NSDictionary *map in gLogImageMaps) for (NSString *frame in stack[@"frames"]) {
                        uint64_t address=strtoull(frame.UTF8String,NULL,16),base=[map[@"text_start"] unsignedLongLongValue];
                        if (address>=base && address-base<[map[@"text_size"] unsignedLongLongValue]) {DYPlusUILogAppend(@"image_map",map);break;}
                    }
                }
                return; // 主线程忙时只有一个待执行心跳，不堆积任务。
            }
            sent=CACurrentMediaTime();reports=0;atomic_store(&gLogHeartbeatPending,true);
            CFTimeInterval queuedAt=sent;
            dispatch_async(dispatch_get_main_queue(),^{
                double elapsed=CACurrentMediaTime()-queuedAt;
                atomic_store(&gLogHeartbeatPending,false);
                if (elapsed>2) DYPlusUILogEvent(@"main_thread_recovered",@{@"seconds":@(elapsed)});
            });
        });dispatch_resume(timer);
    });
}
