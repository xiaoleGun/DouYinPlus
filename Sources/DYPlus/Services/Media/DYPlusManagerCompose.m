#import "Services/Media/DYPlusManagerPrivate.h"
#import "UI/Components/DYPlusToast.h"
#import "Core/Utilities/DYPlusUtils.h"
#import "Core/Storage/DYPlusPaths.h"

@implementation DYPlusManager (Compose)

#define DYPlusLogVideo(format, ...) NSLog((@"[DYYY视频合成] " format), ##__VA_ARGS__)
// 创建视频合成器从多种媒体源
+ (void)createVideoFromMedia:(NSArray<NSString *> *)imageURLs
                  livePhotos:(NSArray<NSDictionary *> *)livePhotos
                      bgmURL:(NSString *)bgmURL
                    progress:(void (^)(NSInteger current, NSInteger total, NSString *status))progressBlock
                  completion:(void (^)(BOOL success, NSString *message))completion {
    DYPlusLogVideo(@"开始创建视频 - 图片数量: %lu, 实况照片数量: %lu, 背景音乐: %@", 
                (unsigned long)imageURLs.count, 
                (unsigned long)livePhotos.count, 
                bgmURL.length > 0 ? @"有" : @"无");
                
    if ((imageURLs.count == 0 && livePhotos.count == 0) || 
        (imageURLs == nil && livePhotos == nil)) {
        DYPlusLogVideo(@"错误: 没有提供媒体资源");
        if (completion) {
            completion(NO, @"没有提供媒体资源");
        }
        return;
    }

    NSArray<NSString *> *imageURLsCopy = [imageURLs copy] ?: @[];
    NSArray<NSDictionary *> *livePhotosCopy = [livePhotos copy] ?: @[];
    NSString *bgmURLCopy = [bgmURL copy];
    
    dispatch_async(dispatch_get_main_queue(), ^{
        CGRect screenBounds = [UIScreen mainScreen].bounds;
        DYPlusToast *progressView = [[DYPlusToast alloc] initWithFrame:screenBounds];
        [progressView show];

        DYPlusManager *manager = [DYPlusManager shared];
        NSString *batchID = [NSUUID UUID].UUIDString;
        NSString *mediaPath = [[[DYPlusPaths tempDir] stringByAppendingPathComponent:@"VideoComposition"]
                               stringByAppendingPathComponent:batchID];
        NSFileManager *fileManager = [NSFileManager defaultManager];

        NSObject *batchLock = [NSObject new];
        __block BOOL cancelled = NO;
        __block BOOL finished = NO;
        NSMutableSet<NSString *> *batchTaskIDs = [NSMutableSet set];

        void (^finishOnce)(BOOL, NSString *, BOOL) = ^(BOOL success, NSString *message, BOOL allowSuccessAnim) {
            @synchronized(batchLock) {
                if (finished) {
                    return;
                }
                finished = YES;
            }
            [manager unregisterCancelHandlerForKey:batchID];
            @synchronized(manager) {
                [manager.progressViews removeObjectForKey:batchID];
            }
            dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
                [[NSFileManager defaultManager] removeItemAtPath:mediaPath error:nil];
            });
            dispatch_async(dispatch_get_main_queue(), ^{
                progressView.allowSuccessAnimation = allowSuccessAnim;
                progressView.cancelBlock = nil;
                [progressView dismiss];
                if (completion) {
                    completion(success, message);
                }
            });
        };

        dispatch_block_t cancelBatch = ^{
            NSArray<NSString *> *taskIDsSnapshot = nil;
            @synchronized(batchLock) {
                if (cancelled || finished) {
                    return;
                }
                cancelled = YES;
                taskIDsSnapshot = [batchTaskIDs allObjects];
                [batchTaskIDs removeAllObjects];
            }
            NSMutableArray<NSURLSessionTask *> *tasksToCancel = [NSMutableArray array];
            @synchronized(manager) {
                for (NSString *taskID in taskIDsSnapshot) {
                    NSURLSessionTask *task = manager.downloadTasks[taskID];
                    if (task) {
                        [tasksToCancel addObject:task];
                    }
                    [manager.downloadTasks removeObjectForKey:taskID];
                }
            }
            for (NSURLSessionTask *task in tasksToCancel) {
                [task cancel];
            }
            DYPlusLogVideo(@"用户取消了视频合成");
            progressView.isCancelled = YES;
            finishOnce(NO, @"用户取消了操作", NO);
        };

        [manager registerCancelHandler:cancelBatch forKey:batchID];
        @synchronized(manager) {
            [manager.progressViews setObject:progressView forKey:batchID];
        }
        progressView.cancelBlock = cancelBatch;

        BOOL (^isCancelled)(void) = ^BOOL {
            @synchronized(batchLock) {
                return cancelled || finished;
            }
        };

        NSError *dirError = nil;
        [fileManager createDirectoryAtPath:mediaPath withIntermediateDirectories:YES attributes:nil error:&dirError];
        if (dirError) {
            DYPlusLogVideo(@"创建临时目录失败: %@", dirError);
            finishOnce(NO, @"创建临时文件夹失败", NO);
            return;
        }
        DYPlusLogVideo(@"成功创建临时目录: %@", mediaPath);
        
        // 计算总共需要下载的文件数和合成步骤
        NSInteger totalImages = imageURLsCopy.count;
        NSInteger totalLivePhotos = livePhotosCopy.count * 2; // 每个实况照片有2个文件
        NSInteger hasBGM = (bgmURLCopy.length > 0) ? 1 : 0;
        
        // 总步骤：下载所有媒体 + 合成视频 + 保存视频
        NSInteger totalSteps = totalImages + totalLivePhotos + hasBGM + 2;
        __block NSInteger completedSteps = 0;
        
        // 储存下载的媒体文件路径（受 batchLock 保护）
        NSMutableArray *imageFilePaths = [NSMutableArray array];
        NSMutableArray<NSDictionary *> *livePhotoFilePaths = [NSMutableArray array];
        __block NSString *bgmFilePath = nil;
        
        void (^updateProgress)(NSString *) = ^(NSString *status) {
            NSInteger steps = 0;
            @synchronized(batchLock) {
                if (cancelled || finished) {
                    return;
                }
                steps = completedSteps;
            }
            float progress = totalSteps > 0 ? (float)steps / totalSteps : 0.0f;
            dispatch_async(dispatch_get_main_queue(), ^{
                if (isCancelled()) {
                    return;
                }
                [progressView setProgress:progress];
                DYPlusLogVideo(@"进度更新: %.2f%% - %@", progress * 100, status);
                if (progressBlock) {
                    progressBlock(steps, totalSteps, status);
                }
            });
        };

        NSURLSession *fileSession = manager.fileDownloadSession;
        
        // 第一阶段：下载所有普通图片
        dispatch_group_t imageDownloadGroup = dispatch_group_create();
        updateProgress(@"正在下载图片...");

        for (NSInteger i = 0; i < imageURLsCopy.count; i++) {
            if (isCancelled()) {
                break;
            }
            NSString *imageURLString = imageURLsCopy[i];
            NSURL *imageURL = [imageURLString isKindOfClass:[NSString class]] && imageURLString.length > 0
                ? [NSURL URLWithString:imageURLString] : nil;
            
            if (!imageURL) {
                DYPlusLogVideo(@"图片URL无效: %@", imageURLString);
                @synchronized(batchLock) {
                    completedSteps++;
                }
                updateProgress(@"图片URL无效");
                continue;
            }
            
            dispatch_group_enter(imageDownloadGroup);
            
            NSString *uniqueID = [NSUUID UUID].UUIDString;
            NSString *imagePath = [mediaPath stringByAppendingPathComponent:[NSString stringWithFormat:@"image_%@.jpg", uniqueID]];
            NSString *taskID = [NSString stringWithFormat:@"compose_img_%@_%@", batchID, uniqueID];
            DYPlusLogVideo(@"开始下载图片 %ld/%ld: %@", (long)(i+1), (long)imageURLsCopy.count, imageURLString);
            
            NSURLRequest *request = [NSURLRequest requestWithURL:imageURL
                                                     cachePolicy:NSURLRequestUseProtocolCachePolicy
                                                 timeoutInterval:60.0];
            NSURLSessionDownloadTask *imageTask = [fileSession downloadTaskWithRequest:request completionHandler:^(NSURL *location, NSURLResponse *response, NSError *error) {
                [manager unregisterActiveTaskForKey:taskID];
                BOOL active = NO;
                @synchronized(batchLock) {
                    [batchTaskIDs removeObject:taskID];
                    active = !cancelled && !finished;
                }
                NSInteger statusCode = [response isKindOfClass:[NSHTTPURLResponse class]]
                    ? ((NSHTTPURLResponse *)response).statusCode : 200;
                if (active) {
                    if (error || !location || statusCode >= 400) {
                        DYPlusLogVideo(@"下载图片失败 %ld/%ld: %@", (long)(i+1), (long)imageURLsCopy.count, error);
                    } else {
                        [[NSFileManager defaultManager] removeItemAtPath:imagePath error:nil];
                        if ([[NSFileManager defaultManager] moveItemAtPath:location.path toPath:imagePath error:nil]) {
                            @synchronized(batchLock) {
                                if (!cancelled && !finished) {
                                    [imageFilePaths addObject:imagePath];
                                }
                            }
                        } else {
                            DYPlusLogVideo(@"保存图片文件失败 %ld/%ld: %@", (long)(i+1), (long)imageURLsCopy.count, imagePath);
                        }
                    }
                    @synchronized(batchLock) {
                        completedSteps++;
                    }
                    updateProgress([NSString stringWithFormat:@"已下载图片 %ld/%ld", (long)(i+1), (long)imageURLsCopy.count]);
                }
                dispatch_group_leave(imageDownloadGroup);
            }];
            
            BOOL canResume = NO;
            @synchronized(batchLock) {
                if (!cancelled && !finished) {
                    [batchTaskIDs addObject:taskID];
                    canResume = YES;
                }
            }
            if (canResume) {
                [manager registerActiveTask:imageTask forKey:taskID];
                [imageTask resume];
            } else {
                [imageTask cancel];
                dispatch_group_leave(imageDownloadGroup);
            }
        }
        
        // 第二阶段：下载所有实况照片
        dispatch_group_t livePhotoDownloadGroup = dispatch_group_create();
        
        dispatch_group_notify(imageDownloadGroup, dispatch_get_main_queue(), ^{
            if (isCancelled()) {
                return;
            }
            @synchronized(batchLock) {
                DYPlusLogVideo(@"第一阶段完成，已下载 %ld 张图片", (long)imageFilePaths.count);
            }
            updateProgress(@"正在下载实况照片...");
            DYPlusLogVideo(@"开始第二阶段: 下载实况照片 (%ld 项)", (long)livePhotosCopy.count);
            
            for (NSInteger i = 0; i < livePhotosCopy.count; i++) {
                if (isCancelled()) {
                    break;
                }
                NSDictionary *livePhoto = livePhotosCopy[i];
                NSString *imageURLString = livePhoto[@"imageURL"];
                NSString *videoURLString = livePhoto[@"videoURL"];
                NSURL *imageURL = [imageURLString isKindOfClass:[NSString class]] ? [NSURL URLWithString:imageURLString] : nil;
                NSURL *videoURL = [videoURLString isKindOfClass:[NSString class]] ? [NSURL URLWithString:videoURLString] : nil;
                
                if (!imageURL || !videoURL) {
                    DYPlusLogVideo(@"实况照片URL无效: 图片=%@, 视频=%@", imageURLString, videoURLString);
                    @synchronized(batchLock) {
                        completedSteps += 2;
                    }
                    updateProgress(@"实况照片URL无效");
                    continue;
                }
                
                NSString *uniqueID = [NSUUID UUID].UUIDString;
                NSString *imagePath = [mediaPath stringByAppendingPathComponent:[NSString stringWithFormat:@"livephoto_img_%@.jpg", uniqueID]];
                NSString *videoPath = [mediaPath stringByAppendingPathComponent:[NSString stringWithFormat:@"livephoto_vid_%@.mp4", uniqueID]];
                NSString *imgTaskID = [NSString stringWithFormat:@"compose_lp_img_%@_%@", batchID, uniqueID];
                NSString *vidTaskID = [NSString stringWithFormat:@"compose_lp_vid_%@_%@", batchID, uniqueID];
                
                // 下载图片部分
                dispatch_group_enter(livePhotoDownloadGroup);
                NSURLRequest *imgRequest = [NSURLRequest requestWithURL:imageURL
                                                            cachePolicy:NSURLRequestUseProtocolCachePolicy
                                                        timeoutInterval:60.0];
                NSURLSessionDownloadTask *imageTask = [fileSession downloadTaskWithRequest:imgRequest completionHandler:^(NSURL *location, NSURLResponse *response, NSError *error) {
                    [manager unregisterActiveTaskForKey:imgTaskID];
                    BOOL active = NO;
                    @synchronized(batchLock) {
                        [batchTaskIDs removeObject:imgTaskID];
                        active = !cancelled && !finished;
                    }
                    NSInteger statusCode = [response isKindOfClass:[NSHTTPURLResponse class]]
                        ? ((NSHTTPURLResponse *)response).statusCode : 200;
                    if (active) {
                        if (!error && location && statusCode < 400) {
                            [[NSFileManager defaultManager] removeItemAtPath:imagePath error:nil];
                            [[NSFileManager defaultManager] moveItemAtPath:location.path toPath:imagePath error:nil];
                        } else {
                            DYPlusLogVideo(@"下载实况照片图片部分失败 %ld/%ld: %@", (long)(i+1), (long)livePhotosCopy.count, error);
                        }
                        @synchronized(batchLock) {
                            completedSteps++;
                        }
                        updateProgress([NSString stringWithFormat:@"已下载实况照片(图片) %ld/%ld", (long)(i+1), (long)livePhotosCopy.count]);
                    }
                    dispatch_group_leave(livePhotoDownloadGroup);
                }];
                
                // 下载视频部分
                dispatch_group_enter(livePhotoDownloadGroup);
                NSURLRequest *vidRequest = [NSURLRequest requestWithURL:videoURL
                                                            cachePolicy:NSURLRequestUseProtocolCachePolicy
                                                        timeoutInterval:60.0];
                NSURLSessionDownloadTask *videoTask = [fileSession downloadTaskWithRequest:vidRequest completionHandler:^(NSURL *location, NSURLResponse *response, NSError *error) {
                    [manager unregisterActiveTaskForKey:vidTaskID];
                    BOOL active = NO;
                    @synchronized(batchLock) {
                        [batchTaskIDs removeObject:vidTaskID];
                        active = !cancelled && !finished;
                    }
                    NSInteger statusCode = [response isKindOfClass:[NSHTTPURLResponse class]]
                        ? ((NSHTTPURLResponse *)response).statusCode : 200;
                    if (active) {
                        if (!error && location && statusCode < 400) {
                            [[NSFileManager defaultManager] removeItemAtPath:videoPath error:nil];
                            if ([[NSFileManager defaultManager] moveItemAtPath:location.path toPath:videoPath error:nil]) {
                                @synchronized(batchLock) {
                                    if (!cancelled && !finished) {
                                        [livePhotoFilePaths addObject:@{
                                            @"image": imagePath,
                                            @"video": videoPath
                                        }];
                                    }
                                }
                            }
                        } else {
                            DYPlusLogVideo(@"下载实况照片视频部分失败 %ld/%ld: %@", (long)(i+1), (long)livePhotosCopy.count, error);
                        }
                        @synchronized(batchLock) {
                            completedSteps++;
                        }
                        updateProgress([NSString stringWithFormat:@"已下载实况照片(视频) %ld/%ld", (long)(i+1), (long)livePhotosCopy.count]);
                    }
                    dispatch_group_leave(livePhotoDownloadGroup);
                }];

                BOOL canResumeImg = NO;
                BOOL canResumeVid = NO;
                @synchronized(batchLock) {
                    if (!cancelled && !finished) {
                        [batchTaskIDs addObject:imgTaskID];
                        [batchTaskIDs addObject:vidTaskID];
                        canResumeImg = YES;
                        canResumeVid = YES;
                    }
                }
                if (canResumeImg) {
                    [manager registerActiveTask:imageTask forKey:imgTaskID];
                    [imageTask resume];
                } else {
                    [imageTask cancel];
                    dispatch_group_leave(livePhotoDownloadGroup);
                }
                if (canResumeVid) {
                    [manager registerActiveTask:videoTask forKey:vidTaskID];
                    [videoTask resume];
                } else {
                    [videoTask cancel];
                    dispatch_group_leave(livePhotoDownloadGroup);
                }
            }
            
            // 第三阶段：下载背景音乐
            dispatch_group_t bgmDownloadGroup = dispatch_group_create();
            
            dispatch_group_notify(livePhotoDownloadGroup, dispatch_get_main_queue(), ^{
                if (isCancelled()) {
                    return;
                }
                @synchronized(batchLock) {
                    DYPlusLogVideo(@"第二阶段完成，已下载 %ld 组实况照片", (long)livePhotoFilePaths.count);
                }
                
                if (bgmURLCopy.length > 0) {
                    DYPlusLogVideo(@"开始第三阶段: 下载背景音乐 %@", bgmURLCopy);
                    updateProgress(@"正在下载背景音乐...");
                    NSURL *bgmURL_obj = [NSURL URLWithString:bgmURLCopy];
                    
                    if (!bgmURL_obj) {
                        DYPlusLogVideo(@"背景音乐URL无效: %@", bgmURLCopy);
                        @synchronized(batchLock) {
                            completedSteps++;
                        }
                        updateProgress(@"背景音乐URL无效");
                    } else {
                        dispatch_group_enter(bgmDownloadGroup);
                        
                        NSString *uniqueID = [NSUUID UUID].UUIDString;
                        NSString *audioPath = [mediaPath stringByAppendingPathComponent:[NSString stringWithFormat:@"bgm_%@.mp3", uniqueID]];
                        NSString *bgmTaskID = [NSString stringWithFormat:@"compose_bgm_%@_%@", batchID, uniqueID];
                        
                        NSURLRequest *audioRequest = [NSURLRequest requestWithURL:bgmURL_obj
                                                                      cachePolicy:NSURLRequestUseProtocolCachePolicy
                                                                  timeoutInterval:60.0];
                        NSURLSessionDownloadTask *audioTask = [fileSession downloadTaskWithRequest:audioRequest completionHandler:^(NSURL *location, NSURLResponse *response, NSError *error) {
                            [manager unregisterActiveTaskForKey:bgmTaskID];
                            BOOL active = NO;
                            @synchronized(batchLock) {
                                [batchTaskIDs removeObject:bgmTaskID];
                                active = !cancelled && !finished;
                            }
                            NSInteger statusCode = [response isKindOfClass:[NSHTTPURLResponse class]]
                                ? ((NSHTTPURLResponse *)response).statusCode : 200;
                            if (active) {
                                if (!error && location && statusCode < 400) {
                                    [[NSFileManager defaultManager] removeItemAtPath:audioPath error:nil];
                                    if ([[NSFileManager defaultManager] moveItemAtPath:location.path toPath:audioPath error:nil]) {
                                        @synchronized(batchLock) {
                                            bgmFilePath = audioPath;
                                        }
                                    }
                                } else {
                                    DYPlusLogVideo(@"下载背景音乐失败: %@", error);
                                }
                                @synchronized(batchLock) {
                                    completedSteps++;
                                }
                                updateProgress(@"背景音乐下载完成");
                            }
                            dispatch_group_leave(bgmDownloadGroup);
                        }];
                        
                        BOOL canResume = NO;
                        @synchronized(batchLock) {
                            if (!cancelled && !finished) {
                                [batchTaskIDs addObject:bgmTaskID];
                                canResume = YES;
                            }
                        }
                        if (canResume) {
                            [manager registerActiveTask:audioTask forKey:bgmTaskID];
                            [audioTask resume];
                        } else {
                            [audioTask cancel];
                            dispatch_group_leave(bgmDownloadGroup);
                        }
                    }
                }
                
                // 第四阶段：合成视频
                dispatch_group_notify(bgmDownloadGroup, dispatch_get_main_queue(), ^{
                    if (isCancelled()) {
                        return;
                    }
                    NSArray *snapshotImages = nil;
                    NSArray *snapshotLivePhotos = nil;
                    NSString *snapshotBGM = nil;
                    @synchronized(batchLock) {
                        snapshotImages = [imageFilePaths copy];
                        snapshotLivePhotos = [livePhotoFilePaths copy];
                        snapshotBGM = [bgmFilePath copy];
                    }

                    DYPlusLogVideo(@"第三阶段完成，背景音乐状态: %@", snapshotBGM ? @"已下载" : @"无或下载失败");
                    DYPlusLogVideo(@"开始第四阶段: 合成视频");
                    updateProgress(@"正在合成视频...");
                    
                    // 如果没有成功下载任何媒体，则退出
                    if (snapshotImages.count == 0 && snapshotLivePhotos.count == 0) {
                        DYPlusLogVideo(@"错误: 没有成功下载任何媒体文件，取消合成");
                        finishOnce(NO, @"没有成功下载任何媒体文件", NO);
                        return;
                    }
                    
                    NSString *outputPath = [mediaPath stringByAppendingPathComponent:[NSString stringWithFormat:@"final_%@.mp4", [NSUUID UUID].UUIDString]];
                    DYPlusLogVideo(@"视频输出路径: %@", outputPath);
                    
                    // 使用AVFoundation合成视频
                    [self composeVideo:snapshotImages
                           livePhotos:snapshotLivePhotos
                           bgmPath:snapshotBGM
                           outputPath:outputPath 
                           completion:^(BOOL success) {
                        if (isCancelled()) {
                            return;
                        }
                        @synchronized(batchLock) {
                            completedSteps++;
                        }
                        updateProgress(@"视频合成完成");
                        
                        if (success) {
                            DYPlusLogVideo(@"开始保存视频到相册");
                            [[PHPhotoLibrary sharedPhotoLibrary] performChanges:^{
                                [PHAssetChangeRequest creationRequestForAssetFromVideoAtFileURL:[NSURL fileURLWithPath:outputPath]];
                            } completionHandler:^(BOOL saved, NSError * _Nullable error) {
                                if (isCancelled()) {
                                    return;
                                }
                                @synchronized(batchLock) {
                                    completedSteps++;
                                }
                                if (saved) {
                                    DYPlusLogVideo(@"视频已成功保存到相册");
                                    finishOnce(YES, @"视频已成功保存到相册", YES);
                                } else {
                                    DYPlusLogVideo(@"保存视频到相册失败: %@", error);
                                    finishOnce(NO, [NSString stringWithFormat:@"保存视频到相册失败: %@", error.localizedDescription], NO);
                                }
                            }];
                        } else {
                            finishOnce(NO, @"视频合成失败", NO);
                        }
                    }];
                });
            });
        });
    });
}

// 视频合成核心方法
+ (void)composeVideo:(NSArray<NSString *> *)imageFiles
          livePhotos:(NSArray<NSDictionary *> *)livePhotoFiles
             bgmPath:(NSString *)bgmPath
          outputPath:(NSString *)outputPath
          completion:(void (^)(BOOL success))completion {
    // 视频尺寸（标准1080p）
    CGSize videoSize = CGSizeMake(1080, 1920);
    DYPlusLogVideo(@"开始合成视频 - 目标尺寸: %.0fx%.0f", videoSize.width, videoSize.height);
    DYPlusLogVideo(@"媒体源: %ld张图片, %ld组实况照片, 背景音乐: %@", 
               (long)imageFiles.count, (long)livePhotoFiles.count, bgmPath ? @"有" : @"无");
    
    dispatch_group_t processingGroup = dispatch_group_create();
    
    // 存储所有媒体片段信息
    NSMutableArray *mediaSegments = [NSMutableArray array];
    
    // 处理静态图片 - 先将所有图片转换为临时视频片段
    for (NSInteger i = 0; i < imageFiles.count; i++) {
        NSString *imagePath = imageFiles[i];
        if (![[NSFileManager defaultManager] fileExistsAtPath:imagePath]) {
            DYPlusLogVideo(@"错误: 图片文件不存在: %@", imagePath);
            continue;
        }
        
        UIImage *image = [UIImage imageWithContentsOfFile:imagePath];
        if (!image) {
            DYPlusLogVideo(@"错误: 无法加载图片: %@", imagePath);
            continue;
        }
        DYPlusLogVideo(@"处理图片 %ld/%ld: 尺寸 %.0fx%.0f", 
                   (long)(i+1), (long)imageFiles.count, image.size.width, image.size.height);
        
        // 创建临时视频文件路径
        NSString *tempVideoPath = [[DYPlusPaths tempDir] stringByAppendingPathComponent:
                                  [NSString stringWithFormat:@"temp_img_%@.mp4", [NSUUID UUID].UUIDString]];
        
        dispatch_group_enter(processingGroup);
        
        // 使用Core Animation创建静态图片视频
        [self createVideoFromImage:image duration:5.0 outputPath:tempVideoPath completion:^(BOOL success) {
            if (success) {
                @synchronized(mediaSegments) {
                    [mediaSegments addObject:@{
                        @"type": @"image",
                        @"path": tempVideoPath,
                        @"duration": @5.0
                    }];
                    DYPlusLogVideo(@"成功创建图片视频片段 %ld/%ld: %@", 
                               (long)(i+1), (long)imageFiles.count, tempVideoPath);
                }
            } else {
                DYPlusLogVideo(@"错误: 创建图片视频片段失败 %ld/%ld", (long)(i+1), (long)imageFiles.count);
            }
            dispatch_group_leave(processingGroup);
        }];
    }
    
    // 处理实况照片 - 收集所有视频路径信息
    for (NSInteger i = 0; i < livePhotoFiles.count; i++) {
        NSDictionary *livePhoto = livePhotoFiles[i];
        NSString *imagePath = livePhoto[@"image"];
        NSString *videoPath = livePhoto[@"video"];
        
        DYPlusLogVideo(@"处理实况照片 %ld/%ld: 图片=%@, 视频=%@", 
                   (long)(i+1), (long)livePhotoFiles.count, imagePath, videoPath);
        
        if (![[NSFileManager defaultManager] fileExistsAtPath:videoPath]) {
            DYPlusLogVideo(@"错误: 实况照片视频不存在: %@", videoPath);
            continue;
        }
        
        @synchronized(mediaSegments) {
            [mediaSegments addObject:@{
                @"type": @"video",
                @"path": videoPath
            }];
        }
        DYPlusLogVideo(@"成功添加实况照片视频片段 %ld/%ld", (long)(i+1), (long)livePhotoFiles.count);
    }
    
    // 等待所有临时视频处理完成
    dispatch_group_notify(processingGroup, dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        DYPlusLogVideo(@"所有媒体处理完成，共有 %ld 个可用片段", (long)mediaSegments.count);
        
        if (mediaSegments.count == 0) {
            DYPlusLogVideo(@"错误: 没有有效的媒体片段可以合成");
            if (completion) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    completion(NO);
                });
            }
            return;
        }
        
        // 创建AVMutableComposition作为容器
        DYPlusLogVideo(@"开始创建视频合成容器");
        AVMutableComposition *composition = [AVMutableComposition composition];
        AVMutableVideoComposition *videoComposition = [AVMutableVideoComposition videoComposition];
        videoComposition.frameDuration = CMTimeMake(1, 30); // 30fps
        videoComposition.renderSize = videoSize;
        
        // 创建视频轨道
        AVMutableCompositionTrack *videoTrack = [composition addMutableTrackWithMediaType:AVMediaTypeVideo 
                                                                         preferredTrackID:kCMPersistentTrackID_Invalid];
        if (!videoTrack) {
            DYPlusLogVideo(@"错误: 无法创建视频轨道");
            if (completion) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    completion(NO);
                });
            }
            return;
        }
        
        // 创建音频轨道
        AVMutableCompositionTrack *audioTrack = [composition addMutableTrackWithMediaType:AVMediaTypeAudio
                                                                         preferredTrackID:kCMPersistentTrackID_Invalid];
        if (!audioTrack) {
            DYPlusLogVideo(@"错误: 无法创建音频轨道");
            if (completion) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    completion(NO);
                });
            }
            return;
        }
        
        // 添加背景音乐
        __block CMTime currentTime = kCMTimeZero;
        if (bgmPath && [[NSFileManager defaultManager] fileExistsAtPath:bgmPath]) {
            DYPlusLogVideo(@"添加背景音乐: %@", bgmPath);
            AVAsset *audioAsset = [AVAsset assetWithURL:[NSURL fileURLWithPath:bgmPath]];
            AVAssetTrack *audioAssetTrack = [[audioAsset tracksWithMediaType:AVMediaTypeAudio] firstObject];
            
            if (audioAssetTrack) {
                // 先处理所有视频片段以确定总时长
                CMTime totalDuration = kCMTimeZero;
                for (NSDictionary *segment in mediaSegments) {
                    NSString *segmentPath = segment[@"path"];
                    AVAsset *asset = [AVAsset assetWithURL:[NSURL fileURLWithPath:segmentPath]];
                    totalDuration = CMTimeAdd(totalDuration, asset.duration);
                }
                
                // 循环播放背景音乐直到覆盖整个视频时长
                CMTime audioDuration = audioAsset.duration;
                CMTime currentAudioTime = kCMTimeZero;
                
                if (CMTimeGetSeconds(audioDuration) <= 0.01) {
                    DYPlusLogVideo(@"背景音乐时长无效，跳过添加");
                } else if (CMTimeCompare(audioDuration, totalDuration) < 0) {
                    DYPlusLogVideo(@"背景音乐时长(%.2f秒)小于视频时长(%.2f秒)，将循环播放", 
                               CMTimeGetSeconds(audioDuration), 
                               CMTimeGetSeconds(totalDuration));
                    
                    while (CMTimeCompare(currentAudioTime, totalDuration) < 0) {
                        // 确定当前片段的时长（如果到达视频末尾则截断）
                        CMTime remainingTime = CMTimeSubtract(totalDuration, currentAudioTime);
                        CMTime segmentDuration = audioDuration;
                        
                        if (CMTimeCompare(remainingTime, audioDuration) < 0) {
                            segmentDuration = remainingTime;
                        }
                        
                        // 插入音频片段
                        NSError *audioError = nil;
                        [audioTrack insertTimeRange:CMTimeRangeMake(kCMTimeZero, segmentDuration)
                                           ofTrack:audioAssetTrack
                                            atTime:currentAudioTime
                                             error:&audioError];
                        
                        if (audioError) {
                            DYPlusLogVideo(@"添加背景音乐循环片段失败: %@", audioError);
                            break;
                        }
                        
                        DYPlusLogVideo(@"添加背景音乐循环片段 - 位置: %.2f秒, 时长: %.2f秒", 
                                  CMTimeGetSeconds(currentAudioTime),
                                  CMTimeGetSeconds(segmentDuration));
                        
                        // 更新当前音频时间点
                        currentAudioTime = CMTimeAdd(currentAudioTime, segmentDuration);
                    }
                    
                    DYPlusLogVideo(@"成功添加循环背景音乐，总时长: %.2f秒", CMTimeGetSeconds(currentAudioTime));
                } else {
                    // 音乐长度足够，直接添加
                    NSError *audioError = nil;
                    [audioTrack insertTimeRange:CMTimeRangeMake(kCMTimeZero, totalDuration)
                                       ofTrack:audioAssetTrack
                                        atTime:kCMTimeZero
                                         error:&audioError];
                    
                    if (audioError) {
                        DYPlusLogVideo(@"添加背景音乐失败: %@", audioError);
                    } else {
                        DYPlusLogVideo(@"成功添加背景音乐，时长: %.2f秒", CMTimeGetSeconds(totalDuration));
                    }
                }
            } else {
                DYPlusLogVideo(@"错误: 背景音乐没有有效的音轨");
            }
        }
        
        NSMutableArray *instructions = [NSMutableArray array];
        
        // 处理所有媒体片段（按顺序）
        DYPlusLogVideo(@"开始按顺序处理 %ld 个媒体片段", (long)mediaSegments.count);
        for (NSInteger i = 0; i < mediaSegments.count; i++) {
            NSDictionary *segment = mediaSegments[i];
            NSString *segmentType = segment[@"type"];
            NSString *segmentPath = segment[@"path"];
            
            DYPlusLogVideo(@"处理片段 %ld/%ld: 类型=%@, 路径=%@", 
                       (long)(i+1), (long)mediaSegments.count, segmentType, segmentPath);
            
            AVAsset *asset = [AVAsset assetWithURL:[NSURL fileURLWithPath:segmentPath]];
            NSArray<AVAssetTrack *> *videoTracks = [asset tracksWithMediaType:AVMediaTypeVideo];
            
            if (videoTracks.count == 0) {
                DYPlusLogVideo(@"错误: 媒体片段没有视频轨道: %@", segmentPath);
                continue;
            }
            
            AVAssetTrack *assetVideoTrack = videoTracks.firstObject;
            CMTime assetDuration = asset.duration;
            DYPlusLogVideo(@"片段 %ld/%ld: 时长=%.2f秒, 尺寸=%.0fx%.0f", 
                       (long)(i+1), (long)mediaSegments.count, 
                       CMTimeGetSeconds(assetDuration),
                       assetVideoTrack.naturalSize.width,
                       assetVideoTrack.naturalSize.height);
            
            // 插入视频片段
            NSError *insertError = nil;
            [videoTrack insertTimeRange:CMTimeRangeMake(kCMTimeZero, assetDuration)
                                ofTrack:assetVideoTrack
                                 atTime:currentTime
                                  error:&insertError];
            
            if (insertError) {
                DYPlusLogVideo(@"插入视频片段失败: %@", insertError);
                continue;
            } else {
                DYPlusLogVideo(@"成功插入视频片段 %ld/%ld 到位置 %.2f秒", 
                           (long)(i+1), (long)mediaSegments.count, 
                           CMTimeGetSeconds(currentTime));
            }
            
            // 创建视频合成指令
            AVMutableVideoCompositionInstruction *instruction = [AVMutableVideoCompositionInstruction videoCompositionInstruction];
            instruction.timeRange = CMTimeRangeMake(currentTime, assetDuration);
            
            AVMutableVideoCompositionLayerInstruction *layerInstruction = [AVMutableVideoCompositionLayerInstruction videoCompositionLayerInstructionWithAssetTrack:videoTrack];
            
            // 计算适当的视频变换
            CGAffineTransform transform = [self transformForAssetTrack:assetVideoTrack targetSize:videoSize];
            [layerInstruction setTransform:transform atTime:currentTime];
            
            instruction.layerInstructions = @[layerInstruction];
            [instructions addObject:instruction];
            DYPlusLogVideo(@"添加合成指令: 时间范围=%.2f到%.2f秒", 
                       CMTimeGetSeconds(currentTime), 
                       CMTimeGetSeconds(CMTimeAdd(currentTime, assetDuration)));
            
            
            // 更新时间点
            currentTime = CMTimeAdd(currentTime, assetDuration);
        }
        
        // 设置合成指令
        videoComposition.instructions = instructions;
        DYPlusLogVideo(@"设置了 %ld 个视频合成指令，总时长: %.2f秒", 
                   (long)instructions.count, CMTimeGetSeconds(currentTime));
        
        // 检查是否有内容需要导出
        if (instructions.count == 0 || CMTimeGetSeconds(currentTime) < 0.1) {
            DYPlusLogVideo(@"错误: 没有足够的内容可以导出");
            if (completion) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    completion(NO);
                });
            }
            
            for (NSDictionary *segment in mediaSegments) {
                if ([segment[@"type"] isEqualToString:@"image"]) {
                    [[NSFileManager defaultManager] removeItemAtPath:segment[@"path"] error:nil];
                    DYPlusLogVideo(@"清理临时图片视频文件: %@", segment[@"path"]);
                }
            }
            return;
        }
        
        // 设置导出会话
        DYPlusLogVideo(@"创建视频导出会话，使用最高质量编码");
        AVAssetExportSession *exportSession = [[AVAssetExportSession alloc] initWithAsset:composition presetName:AVAssetExportPresetHighestQuality];
        if (!exportSession) {
            DYPlusLogVideo(@"错误: 创建导出会话失败");
            if (completion) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    completion(NO);
                });
            }
            return;
        }
        
        exportSession.videoComposition = videoComposition;
        exportSession.outputURL = [NSURL fileURLWithPath:outputPath];
        exportSession.outputFileType = AVFileTypeMPEG4;
        exportSession.shouldOptimizeForNetworkUse = YES;
        
        // 导出视频
        DYPlusLogVideo(@"开始导出视频到: %@", outputPath);
        [exportSession exportAsynchronouslyWithCompletionHandler:^{
            for (NSDictionary *segment in mediaSegments) {
                if ([segment[@"type"] isEqualToString:@"image"]) {
                    NSError *removeError = nil;
                    [[NSFileManager defaultManager] removeItemAtPath:segment[@"path"] error:&removeError];
                    if (removeError) {
                        DYPlusLogVideo(@"清理临时文件失败: %@, 错误: %@", segment[@"path"], removeError);
                    } else {
                        DYPlusLogVideo(@"清理临时图片视频文件: %@", segment[@"path"]);
                    }
                }
            }
                        switch (exportSession.status) {
                case AVAssetExportSessionStatusCompleted: {
                    DYPlusLogVideo(@"视频导出成功: %@", outputPath);
                    
                    NSDictionary *fileAttrs = [[NSFileManager defaultManager] attributesOfItemAtPath:outputPath error:nil];
                    if (fileAttrs) {
                        unsigned long long fileSize = [fileAttrs fileSize];
                        DYPlusLogVideo(@"导出视频大小: %.2f MB", fileSize / (1024.0 * 1024.0));
                    }
                    
                    if (completion) {
                        dispatch_async(dispatch_get_main_queue(), ^{
                            completion(YES);
                        });
                    }
                    break;
                }
                
                case AVAssetExportSessionStatusFailed: {
                    DYPlusLogVideo(@"导出视频失败: %@", exportSession.error);
                    if (completion) {
                        dispatch_async(dispatch_get_main_queue(), ^{
                            completion(NO);
                        });
                    }
                    break;
                }
                
                case AVAssetExportSessionStatusCancelled: {
                    DYPlusLogVideo(@"导出视频被取消");
                    if (completion) {
                        dispatch_async(dispatch_get_main_queue(), ^{
                            completion(NO);
                        });
                    }
                    break;
                }
                    
                default: {
                    DYPlusLogVideo(@"导出视频结束，状态码: %ld", (long)exportSession.status);
                    if (completion) {
                        dispatch_async(dispatch_get_main_queue(), ^{
                            completion(NO);
                        });
                    }
                    break;
                }
            }
        }];
    });
}

// 创建从静态图片生成的视频片段
+ (void)createVideoFromImage:(UIImage *)image 
                    duration:(float)duration 
                  outputPath:(NSString *)outputPath 
                  completion:(void (^)(BOOL success))completion {
    CGImageRef cgImage = image.CGImage;
    if (!cgImage || image.size.width <= 0 || image.size.height <= 0 || outputPath.length == 0) {
        if (completion) completion(NO);
        return;
    }

    // 视频尺寸和参数
    CGSize videoSize = CGSizeMake(1080, 1920);
    NSInteger frameRate = 30;
    
    NSError *error = nil;
    // 设置视频写入器
    AVAssetWriter *videoWriter = [[AVAssetWriter alloc] initWithURL:[NSURL fileURLWithPath:outputPath]
                                                           fileType:AVFileTypeMPEG4
                                                              error:&error];
    if (error || !videoWriter) {
        NSLog(@"创建视频写入器失败: %@", error);
        if (completion) completion(NO);
        return;
    }
    
    // 配置视频设置
    NSDictionary *videoSettings = @{
        AVVideoCodecKey: AVVideoCodecTypeH264,
        AVVideoWidthKey: @(videoSize.width),
        AVVideoHeightKey: @(videoSize.height),
        AVVideoCompressionPropertiesKey: @{
            AVVideoAverageBitRateKey: @(6000000),
            AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel
        }
    };
    
    AVAssetWriterInput *writerInput = [AVAssetWriterInput assetWriterInputWithMediaType:AVMediaTypeVideo
                                                                         outputSettings:videoSettings];
    writerInput.expectsMediaDataInRealTime = YES;
    
    // 创建像素缓冲区适配器
    NSDictionary *sourcePixelBufferAttributes = @{
        (NSString*)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_32ARGB),
        (NSString*)kCVPixelBufferWidthKey: @(videoSize.width),
        (NSString*)kCVPixelBufferHeightKey: @(videoSize.height)
    };
    
    AVAssetWriterInputPixelBufferAdaptor *adaptor = [AVAssetWriterInputPixelBufferAdaptor
                                                    assetWriterInputPixelBufferAdaptorWithAssetWriterInput:writerInput
                                                    sourcePixelBufferAttributes:sourcePixelBufferAttributes];
    
    if (![videoWriter canAddInput:writerInput]) {
        if (completion) completion(NO);
        return;
    }
    [videoWriter addInput:writerInput];
    if (![videoWriter startWriting]) {
        NSLog(@"启动视频写入失败: %@", videoWriter.error);
        if (completion) completion(NO);
        return;
    }
    [videoWriter startSessionAtSourceTime:kCMTimeZero];
    
    // 创建上下文并绘制图像
    CVPixelBufferRef pixelBuffer = NULL;
    CVPixelBufferPoolCreatePixelBuffer(NULL, adaptor.pixelBufferPool, &pixelBuffer);
    
    if (pixelBuffer == NULL) {
        // 如果池创建失败，手动创建像素缓冲区
        NSDictionary *pixelBufferAttributes = @{
            (NSString*)kCVPixelBufferCGImageCompatibilityKey: @YES,
            (NSString*)kCVPixelBufferCGBitmapContextCompatibilityKey: @YES,
            (NSString*)kCVPixelBufferWidthKey: @(videoSize.width),
            (NSString*)kCVPixelBufferHeightKey: @(videoSize.height)
        };
        CVPixelBufferCreate(kCFAllocatorDefault, videoSize.width, videoSize.height,
                          kCVPixelFormatType_32ARGB, (__bridge CFDictionaryRef)pixelBufferAttributes, &pixelBuffer);
    }

    if (pixelBuffer == NULL) {
        [videoWriter cancelWriting];
        if (completion) completion(NO);
        return;
    }
    
    CVPixelBufferLockBaseAddress(pixelBuffer, 0);
    void *pxdata = CVPixelBufferGetBaseAddress(pixelBuffer);
    
    CGColorSpaceRef rgbColorSpace = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = pxdata ? CGBitmapContextCreate(pxdata, videoSize.width, videoSize.height, 8, CVPixelBufferGetBytesPerRow(pixelBuffer), rgbColorSpace, (CGBitmapInfo)kCGImageAlphaPremultipliedFirst) : NULL;
    if (!context) {
        if (rgbColorSpace) CGColorSpaceRelease(rgbColorSpace);
        CVPixelBufferUnlockBaseAddress(pixelBuffer, 0);
        CVPixelBufferRelease(pixelBuffer);
        [videoWriter cancelWriting];
        if (completion) completion(NO);
        return;
    }
    
    // 填充背景
    CGContextSetFillColorWithColor(context, [UIColor blackColor].CGColor);
    CGContextFillRect(context, CGRectMake(0, 0, videoSize.width, videoSize.height));
    
    // 居中绘制图像，保持原始比例
    CGRect drawRect = [self rectForImageAspectFit:image.size inSize:videoSize];
    CGContextDrawImage(context, drawRect, cgImage);
    
    CGColorSpaceRelease(rgbColorSpace);
    CGContextRelease(context);
    CVPixelBufferUnlockBaseAddress(pixelBuffer, 0);
    
    // 计算帧数
    NSInteger totalFrames = MAX(1, (NSInteger)(duration * frameRate));
    
    // 写入每一帧
    dispatch_queue_t queue = dispatch_queue_create("com.dyyy.videoframe", DISPATCH_QUEUE_SERIAL);
    dispatch_async(queue, ^{
        BOOL success = YES;
        NSInteger waitAttempts = 0;
        for (int i = 0; i < totalFrames; i++) {
            if (videoWriter.status != AVAssetWriterStatusWriting) {
                success = NO;
                break;
            }
            if (writerInput.readyForMoreMediaData) {
                waitAttempts = 0;
                CMTime frameTime = CMTimeMake(i, (int32_t)frameRate);
                success = [adaptor appendPixelBuffer:pixelBuffer withPresentationTime:frameTime];
                if (!success) {
                    NSLog(@"无法写入像素缓冲区");
                    break;
                }
            } else {
                if (++waitAttempts > 500) {
                    NSLog(@"等待视频写入超时");
                    success = NO;
                    break;
                }
                usleep(10000);
                i--;
            }
        }
        
        // 完成视频写入
        [writerInput markAsFinished];
        [videoWriter finishWritingWithCompletionHandler:^{
            CVPixelBufferRelease(pixelBuffer);
            
            if (success && videoWriter.status == AVAssetWriterStatusCompleted) {
                if (completion) completion(YES);
            } else {
                NSLog(@"写入视频失败: %@", videoWriter.error);
                if (completion) completion(NO);
            }
        }];
    });
}

// 缩放图片到指定尺寸
+ (UIImage *)resizeImage:(UIImage *)image toSize:(CGSize)size {
    UIGraphicsBeginImageContextWithOptions(size, NO, 0.0);
    [image drawInRect:CGRectMake(0, 0, size.width, size.height)];
    UIImage *resizedImage = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return resizedImage ?: image;
}

+ (CGRect)rectForImageAspectFit:(CGSize)imageSize inSize:(CGSize)containerSize {
    if (imageSize.width <= 0 || imageSize.height <= 0 || containerSize.width <= 0 || containerSize.height <= 0) {
        return CGRectZero;
    }
    CGFloat hScale = containerSize.width / imageSize.width;
    CGFloat vScale = containerSize.height / imageSize.height;
    CGFloat scale = MIN(hScale, vScale); // 使用MIN而不是MAX来保持原始比例
    
    CGFloat newWidth = imageSize.width * scale;
    CGFloat newHeight = imageSize.height * scale;
    
    CGFloat x = (containerSize.width - newWidth) / 2.0;
    CGFloat y = (containerSize.height - newHeight) / 2.0;
    
    return CGRectMake(x, y, newWidth, newHeight);
}

// 计算视频轨道的变换（保持原始比例）
+ (CGAffineTransform)transformForAssetTrack:(AVAssetTrack *)track targetSize:(CGSize)targetSize {
    CGSize trackSize = CGSizeApplyAffineTransform(track.naturalSize, track.preferredTransform);
    trackSize = CGSizeMake(fabs(trackSize.width), fabs(trackSize.height));
    if (trackSize.width <= 0 || trackSize.height <= 0 || targetSize.width <= 0 || targetSize.height <= 0) {
        return track.preferredTransform;
    }
    
    CGFloat xScale = targetSize.width / trackSize.width;
    CGFloat yScale = targetSize.height / trackSize.height;
    CGFloat scale = MIN(xScale, yScale); // 使用MIN而不是MAX来保持原始比例
    
    CGAffineTransform transform = track.preferredTransform;
    transform = CGAffineTransformConcat(transform, CGAffineTransformMakeScale(scale, scale));
    
    // 居中显示
    CGFloat xOffset = (targetSize.width - trackSize.width * scale) / 2.0;
    CGFloat yOffset = (targetSize.height - trackSize.height * scale) / 2.0;
    transform = CGAffineTransformConcat(transform, CGAffineTransformMakeTranslation(xOffset, yOffset));
    
    return transform;
}

@end
