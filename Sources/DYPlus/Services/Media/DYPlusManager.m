#import "Services/Media/DYPlusManagerPrivate.h"

@implementation DYPlusManager

+ (instancetype)shared {
  static DYPlusManager *sharedInstance = nil;
  static dispatch_once_t onceToken;
  dispatch_once(&onceToken, ^{
    sharedInstance = [[self alloc] init];
  });
  return sharedInstance;
}

- (instancetype)init {
  self = [super init];
  if (self) {
    _fileLinks = [NSMutableDictionary dictionary];
    _downloadTasks = [NSMutableDictionary dictionary];
    _progressViews = [NSMutableDictionary dictionary];
    _downloadQueue = [[NSOperationQueue alloc] init];
    _downloadQueue.maxConcurrentOperationCount =
        3; // A maximum of 3 concurrent downloads
    NSURLSessionConfiguration *delegateConfig =
        [NSURLSessionConfiguration defaultSessionConfiguration];
    delegateConfig.timeoutIntervalForRequest = 60.0;
    delegateConfig.HTTPMaximumConnectionsPerHost = 6;
    _downloadSession =
        [NSURLSession sessionWithConfiguration:delegateConfig
                                      delegate:self
                                 delegateQueue:[NSOperationQueue mainQueue]];
    NSURLSessionConfiguration *fileConfig =
        [NSURLSessionConfiguration defaultSessionConfiguration];
    fileConfig.timeoutIntervalForRequest = 60.0;
    fileConfig.HTTPMaximumConnectionsPerHost = 6;
    _fileDownloadSession =
        [NSURLSession sessionWithConfiguration:fileConfig];
    _cancelHandlers = [NSMutableDictionary dictionary];
    _taskProgressMap =
        [NSMutableDictionary dictionary];
    _completionBlocks =
        [NSMutableDictionary dictionary];
    _mediaTypeMap =
        [NSMutableDictionary dictionary];

    // 初始化批量下载相关字典
    _downloadToBatchMap = [NSMutableDictionary dictionary];
    _batchCompletedCountMap = [NSMutableDictionary dictionary];
    _batchSuccessCountMap = [NSMutableDictionary dictionary];
    _batchTotalCountMap = [NSMutableDictionary dictionary];
    _batchProgressBlocks = [NSMutableDictionary dictionary];
    _batchCompletionBlocks = [NSMutableDictionary dictionary];
  }
  return self;
}

- (void)registerActiveTask:(NSURLSessionTask *)task forKey:(NSString *)taskID {
  if (!task || taskID.length == 0) {
    return;
  }
  @synchronized(self) {
    self.downloadTasks[taskID] = task;
  }
}

- (void)unregisterActiveTaskForKey:(NSString *)taskID {
  if (taskID.length == 0) {
    return;
  }
  @synchronized(self) {
    [self.downloadTasks removeObjectForKey:taskID];
  }
}

- (void)registerCancelHandler:(dispatch_block_t)handler forKey:(NSString *)handlerID {
  if (!handler || handlerID.length == 0) {
    return;
  }
  @synchronized(self) {
    self.cancelHandlers[handlerID] = [handler copy];
  }
}

- (void)unregisterCancelHandlerForKey:(NSString *)handlerID {
  if (handlerID.length == 0) {
    return;
  }
  @synchronized(self) {
    [self.cancelHandlers removeObjectForKey:handlerID];
  }
}


@end
