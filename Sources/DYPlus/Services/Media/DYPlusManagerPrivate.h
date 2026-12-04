#import "Services/Media/DYPlusManager.h"
#import <AVFoundation/AVFoundation.h>

NS_ASSUME_NONNULL_BEGIN

@class DYPlusToast;

@interface DYPlusManager () {
  AVAssetExportSession *session;
  AVURLAsset *asset;
  AVAssetReader *reader;
  AVAssetWriter *writer;
  dispatch_queue_t queue;
  dispatch_group_t group;
}

@property(nonatomic, strong)
    NSMutableDictionary<NSString *, NSURLSessionTask *> *downloadTasks;
@property(nonatomic, strong)
    NSMutableDictionary<NSString *, DYPlusToast *> *progressViews;
@property(nonatomic, strong) NSOperationQueue *downloadQueue;
@property(nonatomic, strong) NSURLSession *downloadSession;
@property(nonatomic, strong) NSURLSession *fileDownloadSession;
@property(nonatomic, strong)
    NSMutableDictionary<NSString *, dispatch_block_t> *cancelHandlers;
@property(nonatomic, strong) NSMutableDictionary<NSString *, NSNumber *>
    *taskProgressMap;
@property(nonatomic, strong)
    NSMutableDictionary<NSString *, void (^)(BOOL success, NSURL *fileURL)>
        *completionBlocks;
@property(nonatomic, strong) NSMutableDictionary<NSString *, NSNumber *>
    *mediaTypeMap;

@property(nonatomic, strong) NSMutableDictionary<NSString *, NSString *>
    *downloadToBatchMap;
@property(nonatomic, strong) NSMutableDictionary<NSString *, NSNumber *>
    *batchCompletedCountMap;
@property(nonatomic, strong) NSMutableDictionary<NSString *, NSNumber *>
    *batchSuccessCountMap;
@property(nonatomic, strong) NSMutableDictionary<NSString *, NSNumber *>
    *batchTotalCountMap;
@property(nonatomic, strong)
    NSMutableDictionary<NSString *, void (^)(NSInteger current, NSInteger total)
                        > *batchProgressBlocks;
@property(nonatomic, strong)
    NSMutableDictionary<NSString *,
                        void (^)(NSInteger successCount, NSInteger totalCount)>
        *batchCompletionBlocks;

- (void)registerActiveTask:(NSURLSessionTask *)task forKey:(NSString *)taskID;
- (void)unregisterActiveTaskForKey:(NSString *)taskID;
- (void)registerCancelHandler:(dispatch_block_t)handler forKey:(NSString *)handlerID;
- (void)unregisterCancelHandlerForKey:(NSString *)handlerID;
@end

NS_ASSUME_NONNULL_END
