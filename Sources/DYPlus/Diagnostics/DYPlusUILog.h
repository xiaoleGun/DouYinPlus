#import <Foundation/Foundation.h>
#ifdef __cplusplus
extern "C" {
#endif
// 自动诊断环形日志：512 × 2048 字节，固定 1 MiB；只记录 UI 几何/状态，不含正文。
void DYPlusUILogEvent(NSString *event, NSDictionary *fields);
void DYPlusUILogFlush(dispatch_block_t completion);
NSString *DYPlusUILogPath(void);
void DYPlusUILogExport(void (^completion)(NSURL *url));
// 主线程热点标记；只发布静态名称与开始时间，供后台 watchdog 读取。
NSUInteger DYPlusUILogBeginActivity(const char *name);
void DYPlusUILogEndActivity(NSUInteger token);
#ifdef __cplusplus
}
#endif
