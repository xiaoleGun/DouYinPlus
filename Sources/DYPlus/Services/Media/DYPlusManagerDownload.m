#import "Services/Media/DYPlusManagerPrivate.h"
#import <CoreAudioTypes/CoreAudioTypes.h>
#import <CoreMedia/CMMetadata.h>
#import <ImageIO/ImageIO.h>
#import <MobileCoreServices/MobileCoreServices.h>
#import <MobileCoreServices/UTCoreTypes.h>
#import <Photos/Photos.h>
#import <objc/message.h>
#import <objc/runtime.h>

#import "UI/Components/DYPlusToast.h"
#import "Core/Utilities/DYPlusUtils.h"
#import "Core/Storage/DYPlusPaths.h"
#import "Core/Network/DYPlusRemoteConfiguration.h"
#import "Core/Network/DYPlusDownloadResponse.h"

@interface YYImageFrame : NSObject
@property(nonatomic, strong) UIImage *image;
@property(nonatomic) CGFloat duration;
@end

@interface YYImageDecoder : NSObject
@property(nonatomic, readonly) NSUInteger frameCount;
+ (instancetype)decoderWithData:(NSData *)data scale:(CGFloat)scale;
- (YYImageFrame *)frameAtIndex:(NSUInteger)index decodeForDisplay:(BOOL)decodeForDisplay;
@end

static const NSTimeInterval kDYPlusDefaultFrameDelay = 0.1f;

static inline CGFloat DYPlusNormalizedDelay(CGFloat delay) {
    if (!isfinite(delay) || delay < 0.01f) {
        return kDYPlusDefaultFrameDelay;
    }
    return delay;
}

static YYImageDecoder *DYPlusCreateYYDecoderWithData(NSData *data, CGFloat scale) {
    if (!data || data.length == 0) {
        return nil;
    }

    Class decoderClass = NSClassFromString(@"YYImageDecoder");
    if (!decoderClass || ![decoderClass respondsToSelector:@selector(decoderWithData:scale:)]) {
        return nil;
    }

    CGFloat resolvedScale = scale > 0 ? scale : 1.0f;
    id decoderInstance = [(id)decoderClass decoderWithData:data scale:resolvedScale];
    if (![decoderInstance isKindOfClass:decoderClass]) {
        return nil;
    }

    return (YYImageDecoder *)decoderInstance;
}

static NSURL *DYPlusTemporaryGIFURLForSourceURL(__unused NSURL *sourceURL) {
    NSString *fileName = [NSUUID.UUID.UUIDString stringByAppendingPathExtension:@"gif"];
    NSString *path = [[DYPlusPaths tempDir] stringByAppendingPathComponent:fileName];
    return [NSURL fileURLWithPath:path];
}

static BOOL DYPlusWriteGIFUsingYYDecoder(YYImageDecoder *decoder, NSURL *gifURL) {
    if (!decoder || decoder.frameCount == 0) {
        return NO;
    }

    NSUInteger frameCount = (NSUInteger)decoder.frameCount;
    CGImageDestinationRef dest = CGImageDestinationCreateWithURL((__bridge CFURLRef)gifURL, kUTTypeGIF, frameCount, NULL);
    if (!dest) {
        return NO;
    }

    NSDictionary *gifProperties = @{(__bridge NSString *)kCGImagePropertyGIFDictionary : @{(__bridge NSString *)kCGImagePropertyGIFLoopCount : @0}};
    CGImageDestinationSetProperties(dest, (__bridge CFDictionaryRef)gifProperties);

    BOOL hasFrame = NO;
    for (NSUInteger i = 0; i < frameCount; i++) {
        YYImageFrame *frame = [decoder frameAtIndex:i decodeForDisplay:YES];
        UIImage *image = frame.image;
        CGImageRef imageRef = image.CGImage;
        if (!imageRef) {
            continue;
        }

        CGFloat delay = DYPlusNormalizedDelay(frame.duration);
        NSDictionary *frameProps = @{(__bridge NSString *)kCGImagePropertyGIFDictionary : @{(__bridge NSString *)kCGImagePropertyGIFDelayTime : @(delay)}};
        CGImageDestinationAddImage(dest, imageRef, (__bridge CFDictionaryRef)frameProps);
        hasFrame = YES;
    }

    BOOL success = hasFrame ? CGImageDestinationFinalize(dest) : NO;
    CFRelease(dest);
    return success;
}

static BOOL DYPlusConvertAnimatedDataWithYYDecoder(NSData *data, NSURL *gifURL) {
    YYImageDecoder *decoder = DYPlusCreateYYDecoderWithData(data, 1.0f);
    if (!decoder) {
        return NO;
    }
    return DYPlusWriteGIFUsingYYDecoder(decoder, gifURL);
}

static BOOL DYPlusWriteStaticImageToGIF(UIImage *image, NSURL *gifURL) {
    CGImageRef imageRef = image.CGImage;
    if (!imageRef) {
        return NO;
    }

    CGImageDestinationRef dest = CGImageDestinationCreateWithURL((__bridge CFURLRef)gifURL, kUTTypeGIF, 1, NULL);
    if (!dest) {
        return NO;
    }

    NSDictionary *gifProperties = @{(__bridge NSString *)kCGImagePropertyGIFDictionary : @{(__bridge NSString *)kCGImagePropertyGIFLoopCount : @0}};
    CGImageDestinationSetProperties(dest, (__bridge CFDictionaryRef)gifProperties);

    NSDictionary *frameProperties = @{(__bridge NSString *)kCGImagePropertyGIFDictionary : @{(__bridge NSString *)kCGImagePropertyGIFDelayTime : @(kDYPlusDefaultFrameDelay)}};
    CGImageDestinationAddImage(dest, imageRef, (__bridge CFDictionaryRef)frameProperties);

    BOOL success = CGImageDestinationFinalize(dest);
    CFRelease(dest);
    return success;
}


@implementation DYPlusManager (Download)

+ (void)saveMedia:(NSURL *)mediaURL
        mediaType:(MediaType)mediaType
       completion:(void (^)(void))completion {
  void (^finish)(void) = ^{
    if (completion) {
      completion();
    }
  };
  if (mediaType == MediaTypeAudio || !mediaURL) {
    finish();
    return;
  }

  void (^handleAuthStatus)(PHAuthorizationStatus) = ^(PHAuthorizationStatus status) {
    BOOL authorized = (status == PHAuthorizationStatusAuthorized);
    if (@available(iOS 14, *)) {
      authorized = authorized || (status == PHAuthorizationStatusLimited);
    }
    if (!authorized) {
      if (mediaURL.isFileURL) {
        [[NSFileManager defaultManager] removeItemAtPath:mediaURL.path error:nil];
      }
      [self showToast:@"没有相册权限，无法保存"];
      finish();
      return;
    }

    // 如果是表情包类型，先检查实际格式
    if (mediaType == MediaTypeHeic) {
      // 检测文件的实际格式
      NSString *actualFormat = [self detectFileFormat:mediaURL];

      if ([actualFormat isEqualToString:@"webp"]) {
        // WebP格式处理
        [self convertWebpToGifSafely:mediaURL
                          completion:^(NSURL *gifURL, BOOL success) {
                            if (success && gifURL) {
                              [self
                                  saveGifToPhotoLibrary:gifURL
                                              mediaType:mediaType
                                             completion:^{
                                               // 清理原始文件
                                               [[NSFileManager defaultManager]
                                                   removeItemAtPath:mediaURL.path
                                                              error:nil];
                                               finish();
                                             }];
                            } else {
                              [self showToast:@"转换失败"];
                              // 清理临时文件
                              [[NSFileManager defaultManager]
                                  removeItemAtPath:mediaURL.path
                                             error:nil];
                              finish();
                            }
                          }];
      } else if ([actualFormat isEqualToString:@"heic"] ||
                 [actualFormat isEqualToString:@"heif"]) {
        // HEIC/HEIF格式处理
        [self convertHeicToGif:mediaURL
                    completion:^(NSURL *gifURL, BOOL success) {
                      if (success && gifURL) {
                        [self saveGifToPhotoLibrary:gifURL
                                          mediaType:mediaType
                                         completion:^{
                                           // 清理原始文件
                                           [[NSFileManager defaultManager]
                                               removeItemAtPath:mediaURL.path
                                                          error:nil];
                                           finish();
                                         }];
                      } else {
                        [self showToast:@"转换失败"];
                        // 清理临时文件
                        [[NSFileManager defaultManager]
                            removeItemAtPath:mediaURL.path
                                       error:nil];
                        finish();
                      }
                    }];
      } else if ([actualFormat isEqualToString:@"gif"]) {
        // 已经是GIF格式，直接保存
        [self saveGifToPhotoLibrary:mediaURL
                          mediaType:mediaType
                         completion:completion];
      } else {
        // 其他格式，尝试作为普通图像保存
        [[PHPhotoLibrary sharedPhotoLibrary]
            performChanges:^{
              UIImage *image =
                  [UIImage imageWithContentsOfFile:mediaURL.path];
              if (image) {
                [PHAssetChangeRequest creationRequestForAssetFromImage:image];
              }
            }
            completionHandler:^(BOOL success, NSError *_Nullable error) {
              if (!success) {
                [self showToast:@"保存失败"];
              }
              // 不管成功失败都清理临时文件
              [[NSFileManager defaultManager] removeItemAtPath:mediaURL.path
                                                         error:nil];
              finish();
            }];
      }
    } else {
      // 非表情包类型的正常保存流程
      [[PHPhotoLibrary sharedPhotoLibrary]
          performChanges:^{
            if (mediaType == MediaTypeVideo) {
              [PHAssetChangeRequest
                  creationRequestForAssetFromVideoAtFileURL:mediaURL];
            } else {
              UIImage *image =
                  [UIImage imageWithContentsOfFile:mediaURL.path];
              if (image) {
                [PHAssetChangeRequest creationRequestForAssetFromImage:image];
              }
            }
          }
          completionHandler:^(BOOL success, NSError *_Nullable error) {
            if (!success) {
              [self showToast:@"保存失败"];
            }
            // 不管成功失败都清理临时文件
            [[NSFileManager defaultManager] removeItemAtPath:mediaURL.path
                                                       error:nil];
            finish();
          }];
    }
  };

  if (@available(iOS 14, *)) {
    [PHPhotoLibrary requestAuthorizationForAccessLevel:PHAccessLevelAddOnly
                                               handler:handleAuthStatus];
  } else {
    [PHPhotoLibrary requestAuthorization:handleAuthStatus];
  }
}

// 检测文件格式的方法
+ (NSString *)detectFileFormat:(NSURL *)fileURL {
  // 签名只需要文件头，不能为几十 MB 的视频/图片映射整个文件。
  if (!fileURL.isFileURL) return @"unknown";
  NSFileHandle *handle = [NSFileHandle fileHandleForReadingFromURL:fileURL error:nil];
  NSData *fileData = nil;
  @try {
    fileData = [handle readDataUpToLength:32 error:nil];
  } @catch (__unused NSException *exception) {
    return @"unknown";
  } @finally {
    [handle closeAndReturnError:nil];
  }
  if (!fileData || fileData.length < 12) {
    return @"unknown";
  }

  // 转换为字节数组以便检查
  const unsigned char *bytes = [fileData bytes];

  // 检查WebP格式："RIFF" + 4字节 + "WEBP"
  if (bytes[0] == 'R' && bytes[1] == 'I' && bytes[2] == 'F' &&
      bytes[3] == 'F' && bytes[8] == 'W' && bytes[9] == 'E' &&
      bytes[10] == 'B' && bytes[11] == 'P') {
    return @"webp";
  }

  // 检查HEIF/HEIC格式："ftyp" 在第4-7字节位置
  if (bytes[4] == 'f' && bytes[5] == 't' && bytes[6] == 'y' &&
      bytes[7] == 'p') {
    if (fileData.length >= 16) {
      // 检查HEIC品牌
      if (bytes[8] == 'h' && bytes[9] == 'e' && bytes[10] == 'i' &&
          bytes[11] == 'c') {
        return @"heic";
      }
      // 检查HEIF品牌
      if (bytes[8] == 'h' && bytes[9] == 'e' && bytes[10] == 'i' &&
          bytes[11] == 'f') {
        return @"heif";
      }
      // 可能是其他HEIF变体
      return @"heif";
    }
  }

  // 检查GIF格式："GIF87a"或"GIF89a"
  if (bytes[0] == 'G' && bytes[1] == 'I' && bytes[2] == 'F') {
    return @"gif";
  }

  // 检查PNG格式
  if (bytes[0] == 0x89 && bytes[1] == 'P' && bytes[2] == 'N' &&
      bytes[3] == 'G') {
    return @"png";
  }

  // 检查JPEG格式
  if (bytes[0] == 0xFF && bytes[1] == 0xD8) {
    return @"jpeg";
  }

  return @"unknown";
}

// 保存GIF到相册的方法
+ (void)saveGifToPhotoLibrary:(NSURL *)gifURL
                    mediaType:(MediaType)mediaType
                   completion:(void (^)(void))completion {
  [[PHPhotoLibrary sharedPhotoLibrary]
      performChanges:^{
        // 获取GIF数据
        NSData *gifData = [NSData dataWithContentsOfURL:gifURL];
        if (!gifData) {
          return;
        }
        // 创建相册资源
        PHAssetCreationRequest *request =
            [PHAssetCreationRequest creationRequestForAsset];
        // 实例相册类资源参数
        PHAssetResourceCreationOptions *options =
            [[PHAssetResourceCreationOptions alloc] init];
        // 定义GIF参数
        options.uniformTypeIdentifier = @"com.compuserve.gif";
        // 保存GIF图片
        [request addResourceWithType:PHAssetResourceTypePhoto
                                data:gifData
                             options:options];
      }
      completionHandler:^(BOOL success, NSError *_Nullable error) {
        if (!success) {
          [self showToast:@"保存失败"];
        }
        // 不管成功失败都清理临时文件
        [[NSFileManager defaultManager] removeItemAtPath:gifURL.path error:nil];
        if (completion) {
          completion();
        }
      }];
}

+ (void)convertWebpToGifSafely:(NSURL *)webpURL
                    completion:
                        (void (^)(NSURL *gifURL, BOOL success))completion {
    if (!webpURL) {
        dispatch_async(dispatch_get_main_queue(), ^{
          if (completion) {
              completion(nil, NO);
          }
        });
        return;
    }

    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
      NSData *webpData = [NSData dataWithContentsOfURL:webpURL options:NSDataReadingMappedIfSafe error:nil];
      if (!webpData) {
          dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) {
                completion(nil, NO);
            }
          });
          return;
      }

      NSURL *gifURL = DYPlusTemporaryGIFURLForSourceURL(webpURL);
      [[NSFileManager defaultManager] removeItemAtURL:gifURL error:nil];

      BOOL success = DYPlusConvertAnimatedDataWithYYDecoder(webpData, gifURL);
      if (!success) {
          UIImage *fallbackImage = [UIImage imageWithData:webpData];
          if (fallbackImage) {
              success = DYPlusWriteStaticImageToGIF(fallbackImage, gifURL);
          }
      }

      if (!success) {
          [[NSFileManager defaultManager] removeItemAtURL:gifURL error:nil];
      }

      dispatch_async(dispatch_get_main_queue(), ^{
        if (completion) {
            completion(success ? gifURL : nil, success);
        }
      });
    });
}

// 将HEIC转换为GIF的方法
+ (void)convertHeicToGif:(NSURL *)heicURL
              completion:(void (^)(NSURL *gifURL, BOOL success))completion {
  dispatch_async(
      dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        // 1. 创建ImageSource
        CGImageSourceRef src =
            CGImageSourceCreateWithURL((__bridge CFURLRef)heicURL, NULL);
        if (!src) {
          dispatch_async(dispatch_get_main_queue(), ^{
            if (completion)
              completion(nil, NO);
          });
          return;
        }

        // 2. 获取帧数
        size_t count = CGImageSourceGetCount(src);
        // 3. 生成GIF路径
        NSString *gifFileName = [NSUUID.UUID.UUIDString stringByAppendingPathExtension:@"gif"];
        NSURL *gifURL = [NSURL
            fileURLWithPath:[[DYPlusPaths tempDir]
                                stringByAppendingPathComponent:gifFileName]];

        // 4. GIF属性
        NSDictionary *gifProperties = @{
          (__bridge NSString *)kCGImagePropertyGIFDictionary :
              @{(__bridge NSString *)kCGImagePropertyGIFLoopCount : @0}
        };

        // 5. 创建GIF目标
        CGImageDestinationRef dest = CGImageDestinationCreateWithURL(
            (__bridge CFURLRef)gifURL, kUTTypeGIF, count, NULL);
        if (!dest) {
          CFRelease(src);
          dispatch_async(dispatch_get_main_queue(), ^{
            if (completion)
              completion(nil, NO);
          });
          return;
        }
        CGImageDestinationSetProperties(
            dest, (__bridge CFDictionaryRef)gifProperties);

        // 6. 遍历帧并写入GIF
        for (size_t i = 0; i < count; i++) {
          CGImageRef imgRef = CGImageSourceCreateImageAtIndex(src, i, NULL);

          // 获取帧延迟
          float delayTime = 0.1f;
          CFDictionaryRef properties =
              CGImageSourceCopyPropertiesAtIndex(src, i, NULL);
          if (properties) {
            CFDictionaryRef gifDict =
                CFDictionaryGetValue(properties, kCGImagePropertyGIFDictionary);
            if (gifDict) {
              CFNumberRef delayNum =
                  CFDictionaryGetValue(gifDict, kCGImagePropertyGIFDelayTime);
              if (delayNum)
                CFNumberGetValue(delayNum, kCFNumberFloatType, &delayTime);
            }
            if (delayTime <= 0.01f || delayTime > 10.0f)
              delayTime = 0.1f;
            CFRelease(properties);
          }

          NSDictionary *frameProps = @{
            (__bridge NSString *)kCGImagePropertyGIFDictionary : @{
              (__bridge NSString *)kCGImagePropertyGIFDelayTime : @(delayTime)
            }
          };

          if (imgRef) {
            CGImageDestinationAddImage(dest, imgRef,
                                       (__bridge CFDictionaryRef)frameProps);
            CGImageRelease(imgRef);
          }
        }

        // 7. 完成GIF生成
        BOOL success = CGImageDestinationFinalize(dest);
        CFRelease(dest);
        CFRelease(src);

        dispatch_async(dispatch_get_main_queue(), ^{
          if (completion)
            completion(gifURL, success);
        });
      });
}

+ (void)downloadLivePhoto:(NSURL *)imageURL
                 videoURL:(NSURL *)videoURL
               completion:(void (^)(void))completion {
  if (!imageURL || !videoURL) {
    if (completion) {
      completion();
    }
    return;
  }

  // 获取共享实例，确保FileLinks字典存在
  DYPlusManager *manager = [DYPlusManager shared];
  NSDictionary *existingPaths = nil;
  NSString *uniqueKey =
      [NSString stringWithFormat:@"%@_%@", imageURL.absoluteString ?: @"",
                                 videoURL.absoluteString ?: @""];
  @synchronized(manager) {
    if (!manager.fileLinks) {
      manager.fileLinks = [NSMutableDictionary dictionary];
    }
    existingPaths = manager.fileLinks[uniqueKey];
  }

  // 检查是否已经存在此下载任务
  if (existingPaths) {
    NSString *imagePath = existingPaths[@"image"];
    NSString *videoPath = existingPaths[@"video"];

    // 使用异步检查以避免主线程阻塞
    dispatch_async(
        dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
          BOOL imageExists = imagePath.length > 0 &&
              [[NSFileManager defaultManager] fileExistsAtPath:imagePath];
          BOOL videoExists = videoPath.length > 0 &&
              [[NSFileManager defaultManager] fileExistsAtPath:videoPath];

          dispatch_async(dispatch_get_main_queue(), ^{
            if (imageExists && videoExists) {
              [[DYPlusManager shared] saveLivePhoto:imagePath videoUrl:videoPath];
              if (completion) {
                completion();
              }
              return;
            } else {
              // 文件不完整，需要重新下载
              [self startDownloadLivePhotoProcess:imageURL
                                         videoURL:videoURL
                                        uniqueKey:uniqueKey
                                       completion:completion];
            }
          });
        });
  } else {
    // 没有缓存，直接开始下载
    [self startDownloadLivePhotoProcess:imageURL
                               videoURL:videoURL
                              uniqueKey:uniqueKey
                             completion:completion];
  }
}

+ (void)startDownloadLivePhotoProcess:(NSURL *)imageURL
                             videoURL:(NSURL *)videoURL
                            uniqueKey:(NSString *)uniqueKey
                           completion:(void (^)(void))completion {
  if (!imageURL || !videoURL) {
    if (completion) {
      completion();
    }
    return;
  }

  // 创建临时目录
  NSString *livePhotoPath =
      [[DYPlusPaths tempDir] stringByAppendingPathComponent:@"LivePhoto"];

  NSFileManager *fileManager = [NSFileManager defaultManager];
  if (![fileManager fileExistsAtPath:livePhotoPath]) {
    [fileManager createDirectoryAtPath:livePhotoPath
           withIntermediateDirectories:YES
                            attributes:nil
                                 error:nil];
  }

  // 生成唯一标识符，防止多次调用时文件冲突
  NSString *uniqueID = [NSUUID UUID].UUIDString;
  NSString *imagePath = [livePhotoPath
      stringByAppendingPathComponent:[NSString stringWithFormat:@"%@.heic",
                                                                uniqueID]];
  NSString *videoPath = [livePhotoPath
      stringByAppendingPathComponent:[NSString
                                         stringWithFormat:@"%@.mp4", uniqueID]];

  // 存储文件路径，以便下次下载相同的URL时可以复用
  DYPlusManager *manager = [DYPlusManager shared];
  @synchronized(manager) {
    [manager.fileLinks setObject:@{@"image" : imagePath, @"video" : videoPath}
                          forKey:uniqueKey];
  }

  dispatch_async(dispatch_get_main_queue(), ^{
    // 创建进度视图
    CGRect screenBounds = [UIScreen mainScreen].bounds;
    DYPlusToast *progressView = [[DYPlusToast alloc] initWithFrame:screenBounds];
    [progressView show];

    NSString *batchKey = [NSString stringWithFormat:@"livephoto_%@", uniqueID];
    NSString *imageDownloadID =
        [NSString stringWithFormat:@"image_%@", uniqueID];
    NSString *videoDownloadID =
        [NSString stringWithFormat:@"video_%@", uniqueID];

    NSObject *stateLock = [NSObject new];
    __block BOOL cancelled = NO;
    __block BOOL finished = NO;
    __block BOOL imageDownloaded = NO;
    __block BOOL videoDownloaded = NO;
    __block NSURLSessionDownloadTask *imageTask = nil;
    __block NSURLSessionDownloadTask *videoTask = nil;
    __block NSTimer *progressTimer = nil;

    void (^finishSingle)(BOOL) = ^(BOOL allowSuccessAnim) {
      @synchronized(stateLock) {
        if (finished) {
          return;
        }
        finished = YES;
      }
      [manager unregisterCancelHandlerForKey:batchKey];
      [manager unregisterActiveTaskForKey:imageDownloadID];
      [manager unregisterActiveTaskForKey:videoDownloadID];
      @synchronized(manager) {
        [manager.progressViews removeObjectForKey:batchKey];
      }
      dispatch_async(dispatch_get_main_queue(), ^{
        [progressTimer invalidate];
        progressTimer = nil;
        progressView.allowSuccessAnimation = allowSuccessAnim;
        [progressView dismiss];
        if (completion) {
          completion();
        }
      });
    };

    dispatch_block_t cancelSingle = ^{
      NSURLSessionDownloadTask *imgToCancel = nil;
      NSURLSessionDownloadTask *vidToCancel = nil;
      @synchronized(stateLock) {
        if (cancelled || finished) {
          return;
        }
        cancelled = YES;
        imgToCancel = imageTask;
        vidToCancel = videoTask;
      }
      [imgToCancel cancel];
      [vidToCancel cancel];
      [[NSFileManager defaultManager] removeItemAtPath:imagePath error:nil];
      [[NSFileManager defaultManager] removeItemAtPath:videoPath error:nil];
      @synchronized(manager) {
        [manager.fileLinks removeObjectForKey:uniqueKey];
      }
      finishSingle(NO);
    };

    [manager registerCancelHandler:cancelSingle forKey:batchKey];
    @synchronized(manager) {
      [manager.progressViews setObject:progressView forKey:batchKey];
    }
    progressView.cancelBlock = cancelSingle;

    dispatch_group_t group = dispatch_group_create();
    NSURLSession *session = manager.fileDownloadSession;

    // 下载图片（流式写入临时文件后再移动，不占内存峰值）
    dispatch_group_enter(group);
    NSURLRequest *imageRequest =
        [NSURLRequest requestWithURL:imageURL
                         cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                     timeoutInterval:60.0];
    imageTask =
        [session downloadTaskWithRequest:imageRequest
                       completionHandler:^(NSURL *_Nullable location,
                                           NSURLResponse *_Nullable response,
                                           NSError *_Nullable error) {
                         [manager unregisterActiveTaskForKey:imageDownloadID];
                         BOOL isCancelled = NO;
                         @synchronized(stateLock) {
                           isCancelled = cancelled;
                         }
                         NSInteger statusCode = [response isKindOfClass:[NSHTTPURLResponse class]]
                             ? ((NSHTTPURLResponse *)response).statusCode
                             : 200;
                         if (!isCancelled && !error && location && statusCode < 400) {
                           [[NSFileManager defaultManager] removeItemAtPath:imagePath error:nil];
                           if ([[NSFileManager defaultManager] moveItemAtPath:location.path toPath:imagePath error:nil]) {
                             @synchronized(stateLock) {
                               imageDownloaded = YES;
                             }
                           }
                         }
                         dispatch_group_leave(group);
                       }];
    [manager registerActiveTask:imageTask forKey:imageDownloadID];

    // 下载视频
    dispatch_group_enter(group);
    NSURLRequest *videoRequest =
        [NSURLRequest requestWithURL:videoURL
                         cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                     timeoutInterval:60.0];
    videoTask =
        [session downloadTaskWithRequest:videoRequest
                       completionHandler:^(NSURL *_Nullable location,
                                           NSURLResponse *_Nullable response,
                                           NSError *_Nullable error) {
                         [manager unregisterActiveTaskForKey:videoDownloadID];
                         BOOL isCancelled = NO;
                         @synchronized(stateLock) {
                           isCancelled = cancelled;
                         }
                         NSInteger statusCode = [response isKindOfClass:[NSHTTPURLResponse class]]
                             ? ((NSHTTPURLResponse *)response).statusCode
                             : 200;
                         if (!isCancelled && !error && location && statusCode < 400) {
                           [[NSFileManager defaultManager] removeItemAtPath:videoPath error:nil];
                           if ([[NSFileManager defaultManager] moveItemAtPath:location.path toPath:videoPath error:nil]) {
                             @synchronized(stateLock) {
                               videoDownloaded = YES;
                             }
                           }
                         }
                         dispatch_group_leave(group);
                       }];
    [manager registerActiveTask:videoTask forKey:videoDownloadID];

    __weak DYPlusToast *weakProgressView = progressView;
    NSURLSessionDownloadTask *weakImgTask = imageTask;
    NSURLSessionDownloadTask *weakVidTask = videoTask;
    progressTimer = [NSTimer
        scheduledTimerWithTimeInterval:0.1
                               repeats:YES
                                 block:^(NSTimer *_Nonnull timer) {
                                   BOOL done = NO;
                                   float imgP = 0.0f;
                                   float vidP = 0.0f;
                                   @synchronized(stateLock) {
                                     done = cancelled || finished || (imageDownloaded && videoDownloaded);
                                     imgP = imageDownloaded ? 1.0f : (float)weakImgTask.progress.fractionCompleted;
                                     vidP = videoDownloaded ? 1.0f : (float)weakVidTask.progress.fractionCompleted;
                                   }
                                   [weakProgressView setProgress:(imgP + vidP) * 0.5f];
                                   if (done) {
                                     [timer invalidate];
                                   }
                                 }];

    // 启动下载任务
    [imageTask resume];
    [videoTask resume];

    // 当两个下载都完成后，保存实况照片
    dispatch_group_notify(group, dispatch_get_main_queue(), ^{
      BOOL wasCancelled = NO;
      @synchronized(stateLock) {
        wasCancelled = cancelled;
      }
      if (wasCancelled) {
        [[NSFileManager defaultManager] removeItemAtPath:imagePath error:nil];
        [[NSFileManager defaultManager] removeItemAtPath:videoPath error:nil];
        return;
      }

      // 检查文件是否真的存在
      BOOL imageExists =
          [[NSFileManager defaultManager] fileExistsAtPath:imagePath];
      BOOL videoExists =
          [[NSFileManager defaultManager] fileExistsAtPath:videoPath];

      if (imageExists && videoExists) {
        @try {
          // 添加iOS版本检查
          if (@available(iOS 15.0, *)) {
            [[DYPlusManager shared] saveLivePhoto:imagePath videoUrl:videoPath];
          }
        } @catch (NSException *exception) {
          // 删除失败的文件
          [[NSFileManager defaultManager] removeItemAtPath:imagePath error:nil];
          [[NSFileManager defaultManager] removeItemAtPath:videoPath error:nil];
          @synchronized(manager) {
            [manager.fileLinks removeObjectForKey:uniqueKey];
          }
          [DYPlusManager showToast:@"保存实况照片失败"];
        }
      } else {
        // 清理不完整的文件
        if (imageExists)
          [[NSFileManager defaultManager] removeItemAtPath:imagePath error:nil];
        if (videoExists)
          [[NSFileManager defaultManager] removeItemAtPath:videoPath error:nil];
        @synchronized(manager) {
          [manager.fileLinks removeObjectForKey:uniqueKey];
        }
        [DYPlusManager showToast:@"下载实况照片失败"];
      }

      finishSingle(imageExists && videoExists);
    });
  });
}

// 保留 KVO 回调转发兜底
- (void)observeValueForKeyPath:(NSString *)keyPath
                      ofObject:(id)object
                        change:(NSDictionary<NSKeyValueChangeKey, id> *)change
                       context:(void *)context {
  [super observeValueForKeyPath:keyPath
                       ofObject:object
                         change:change
                        context:context];
}

+ (void)downloadMedia:(NSURL *)url
            mediaType:(MediaType)mediaType
           completion:(void (^)(BOOL success))completion {
  [self downloadMediaWithProgress:url
                        mediaType:mediaType
                         progress:nil
                       completion:^(BOOL success, NSURL *fileURL) {
                         if (success) {
                           if (mediaType == MediaTypeAudio) {
                             dispatch_async(dispatch_get_main_queue(), ^{
                               UIActivityViewController *activityVC =
                                   [[UIActivityViewController alloc]
                                       initWithActivityItems:@[ fileURL ]
                                       applicationActivities:nil];

                               [activityVC
                                   setCompletionWithItemsHandler:^(
                                       UIActivityType _Nullable activityType,
                                       BOOL completed,
                                       NSArray *_Nullable returnedItems,
                                       NSError *_Nullable error) {
                                     [[NSFileManager defaultManager]
                                         removeItemAtURL:fileURL
                                                   error:nil];
                                   }];
                               UIViewController *rootVC =
                                   [UIApplication sharedApplication]
                                       .keyWindow.rootViewController;
                               [rootVC presentViewController:activityVC
                                                    animated:YES
                                                  completion:nil];
                               if (completion) {
                                 completion(YES);
                               }
                             });
                           } else {
                             [self saveMedia:fileURL
                                   mediaType:mediaType
                                  completion:^{
                                    if (completion) {
                                      completion(YES);
                                    }
                                  }];
                           }
                         } else {
                           if (completion) {
                             completion(NO);
                           }
                         }
                       }];
}

+ (void)downloadMediaWithProgress:(NSURL *)url
                        mediaType:(MediaType)mediaType
                         progress:(void (^)(float progress))progressBlock
                       completion:
                           (void (^)(BOOL success, NSURL *fileURL))completion {
  if (!url) {
    dispatch_async(dispatch_get_main_queue(), ^{
      if (completion) {
        completion(NO, nil);
      }
    });
    return;
  }

  dispatch_async(dispatch_get_main_queue(), ^{
    CGRect screenBounds = [UIScreen mainScreen].bounds;
    DYPlusToast *progressView = [[DYPlusToast alloc] initWithFrame:screenBounds];

    NSString *downloadID = [NSUUID UUID].UUIDString;
    DYPlusManager *manager = [DYPlusManager shared];

    @synchronized(manager) {
      [manager.progressViews setObject:progressView forKey:downloadID];
    }

    [manager setCompletionBlock:completion forDownloadID:downloadID];
    [manager setMediaType:mediaType forDownloadID:downloadID];

    NSURLSessionDownloadTask *downloadTask = [manager.downloadSession downloadTaskWithURL:url];

    @synchronized(manager) {
      [manager.downloadTasks setObject:downloadTask forKey:downloadID];
      [manager.taskProgressMap setObject:@0.0 forKey:downloadID];
    }

    __weak NSURLSessionDownloadTask *weakTask = downloadTask;
    progressView.cancelBlock = ^{
      [manager unregisterCancelHandlerForKey:downloadID];
      void (^pendingCompletion)(BOOL success, NSURL *fileURL) = nil;
      @synchronized(manager) {
        pendingCompletion = manager.completionBlocks[downloadID];
        [manager.completionBlocks removeObjectForKey:downloadID];
        [manager.progressViews removeObjectForKey:downloadID];
        [manager.downloadTasks removeObjectForKey:downloadID];
        [manager.taskProgressMap removeObjectForKey:downloadID];
        [manager.mediaTypeMap removeObjectForKey:downloadID];
      }
      [weakTask cancel];
      if (pendingCompletion) {
        pendingCompletion(NO, nil);
      }
    };
    [manager registerCancelHandler:progressView.cancelBlock forKey:downloadID];

    [progressView show];
    [downloadTask resume];
  });
}

+ (NSString *)getMediaTypeDescription:(MediaType)mediaType {
  switch (mediaType) {
  case MediaTypeVideo:
    return @"视频";
  case MediaTypeImage:
    return @"图片";
  case MediaTypeAudio:
    return @"音频";
  case MediaTypeHeic:
    return @"表情包";
  default:
    return @"文件";
  }
}

// 取消所有下载
+ (void)cancelAllDownloads {
  DYPlusManager *manager = [DYPlusManager shared];
  NSArray<NSURLSessionTask *> *tasksToCancel = nil;
  NSArray<DYPlusToast *> *progressViewsToDismiss = nil;
  NSArray<dispatch_block_t> *handlersToRun = nil;
  NSArray<void (^)(BOOL, NSURL *)> *singleCompletions = nil;
  NSMutableArray<dispatch_block_t> *batchCompletions = [NSMutableArray array];

  @synchronized(manager) {
    tasksToCancel = [manager.downloadTasks.allValues copy];
    progressViewsToDismiss = [manager.progressViews.allValues copy];
    handlersToRun = [manager.cancelHandlers.allValues copy];
    singleCompletions = [manager.completionBlocks.allValues copy];

    for (NSString *batchID in manager.batchCompletionBlocks.allKeys) {
      void (^cb)(NSInteger, NSInteger) = manager.batchCompletionBlocks[batchID];
      NSInteger successCount = [manager.batchSuccessCountMap[batchID] integerValue];
      NSInteger totalCount = [manager.batchTotalCountMap[batchID] integerValue];
      if (cb) {
        [batchCompletions addObject:^{
          cb(successCount, totalCount);
        }];
      }
    }

    [manager.downloadTasks removeAllObjects];
    [manager.progressViews removeAllObjects];
    [manager.cancelHandlers removeAllObjects];
    [manager.completionBlocks removeAllObjects];
    [manager.taskProgressMap removeAllObjects];
    [manager.mediaTypeMap removeAllObjects];
    [manager.downloadToBatchMap removeAllObjects];
    [manager.batchCompletedCountMap removeAllObjects];
    [manager.batchSuccessCountMap removeAllObjects];
    [manager.batchTotalCountMap removeAllObjects];
    [manager.batchProgressBlocks removeAllObjects];
    [manager.batchCompletionBlocks removeAllObjects];
  }

  for (NSURLSessionTask *task in tasksToCancel) {
    [task cancel];
  }

  for (dispatch_block_t handler in handlersToRun) {
    handler();
  }

  for (DYPlusToast *progressView in progressViewsToDismiss) {
    progressView.isCancelled = YES;
    progressView.cancelBlock = nil;
    [progressView dismiss];
  }

  if (singleCompletions.count > 0 || batchCompletions.count > 0) {
    dispatch_async(dispatch_get_main_queue(), ^{
      for (void (^cb)(BOOL, NSURL *) in singleCompletions) {
        cb(NO, nil);
      }
      for (dispatch_block_t batchCB in batchCompletions) {
        batchCB();
      }
    });
  }

  NSString *livePhotoPath = [[DYPlusPaths tempDir] stringByAppendingPathComponent:@"LivePhotoBatch"];
  NSFileManager *fileManager = [NSFileManager defaultManager];
  if ([fileManager fileExistsAtPath:livePhotoPath]) {
    NSError *error = nil;
    [fileManager removeItemAtPath:livePhotoPath error:&error];
    if (error) {
      NSLog(@"清理实况照片临时目录失败: %@", error.localizedDescription);
    }
  }
  
  NSString *generalLivePhotoPath = [[DYPlusPaths tempDir] stringByAppendingPathComponent:@"LivePhoto"];
  if ([fileManager fileExistsAtPath:generalLivePhotoPath]) {
    NSError *error = nil;
    [fileManager removeItemAtPath:generalLivePhotoPath error:&error];
    if (error) {
      NSLog(@"清理LivePhoto临时目录失败: %@", error.localizedDescription);
    }
  }
}

+ (void)downloadAllImages:(NSMutableArray *)imageURLs {
  if (imageURLs.count == 0) {
    return;
  }

  [self downloadAllImagesWithProgress:imageURLs
                             progress:nil
                           completion:^(NSInteger successCount,
                                        NSInteger totalCount){
                           }];
}

+ (void)downloadAllImagesWithProgress:(NSMutableArray *)imageURLs
                             progress:(void (^)(NSInteger current,
                                                NSInteger total))progressBlock
                           completion:
                               (void (^)(NSInteger successCount,
                                         NSInteger totalCount))completion {
  if (imageURLs.count == 0) {
    if (completion) {
      completion(0, 0);
    }
    return;
  }

  NSArray *urlsCopy = [imageURLs copy];
  dispatch_async(dispatch_get_main_queue(), ^{
    CGRect screenBounds = [UIScreen mainScreen].bounds;
    DYPlusToast *progressView = [[DYPlusToast alloc] initWithFrame:screenBounds];
    NSString *batchID = [NSUUID UUID].UUIDString;
    DYPlusManager *manager = [DYPlusManager shared];

    @synchronized(manager) {
      [manager.progressViews setObject:progressView forKey:batchID];
    }

    [progressView show];

    NSInteger totalCount = urlsCopy.count;
    [manager setBatchInfo:batchID
               totalCount:totalCount
            progressBlock:progressBlock
          completionBlock:completion];

    dispatch_block_t cancelBatch = ^{
      [manager unregisterCancelHandlerForKey:batchID];
      NSMutableArray<NSURLSessionTask *> *tasksToCancel = [NSMutableArray array];
      void (^completionBlock)(NSInteger, NSInteger) = nil;
      NSInteger currentSuccess = 0;

      @synchronized(manager) {
        NSArray *downloadIDs = [manager.downloadToBatchMap allKeysForObject:batchID];
        for (NSString *downloadID in downloadIDs) {
          NSURLSessionTask *task = manager.downloadTasks[downloadID];
          if (task) {
            [tasksToCancel addObject:task];
          }
          [manager.downloadTasks removeObjectForKey:downloadID];
          [manager.taskProgressMap removeObjectForKey:downloadID];
          [manager.mediaTypeMap removeObjectForKey:downloadID];
          [manager.downloadToBatchMap removeObjectForKey:downloadID];
        }
        currentSuccess = [manager.batchSuccessCountMap[batchID] integerValue];
        completionBlock = manager.batchCompletionBlocks[batchID];
        [manager.progressViews removeObjectForKey:batchID];
        [manager.batchCompletedCountMap removeObjectForKey:batchID];
        [manager.batchSuccessCountMap removeObjectForKey:batchID];
        [manager.batchTotalCountMap removeObjectForKey:batchID];
        [manager.batchProgressBlocks removeObjectForKey:batchID];
        [manager.batchCompletionBlocks removeObjectForKey:batchID];
      }

      for (NSURLSessionTask *task in tasksToCancel) {
        [task cancel];
      }
      progressView.isCancelled = YES;
      [progressView dismiss];
      if (completionBlock) {
        dispatch_async(dispatch_get_main_queue(), ^{
          completionBlock(currentSuccess, totalCount);
        });
      }
    };

    [manager registerCancelHandler:cancelBatch forKey:batchID];
    progressView.cancelBlock = cancelBatch;

    for (id urlObj in urlsCopy) {
      NSString *urlString = [urlObj isKindOfClass:[NSString class]] ? urlObj : nil;
      NSURL *url = urlString.length > 0 ? [NSURL URLWithString:urlString] : nil;
      if (!url) {
        [manager incrementCompletedAndUpdateProgressForBatch:batchID
                                                     success:NO];
        continue;
      }

      NSString *downloadID = [NSUUID UUID].UUIDString;
      NSURLSessionDownloadTask *downloadTask =
          [manager.downloadSession downloadTaskWithURL:url];

      BOOL batchActive = NO;
      @synchronized(manager) {
        batchActive = (manager.batchTotalCountMap[batchID] != nil);
        if (batchActive) {
          [manager.downloadToBatchMap setObject:batchID forKey:downloadID];
          [manager.downloadTasks setObject:downloadTask forKey:downloadID];
          [manager.taskProgressMap setObject:@0.0 forKey:downloadID];
          [manager.mediaTypeMap setObject:@(MediaTypeImage) forKey:downloadID];
        }
      }
      if (!batchActive) {
        [downloadTask cancel];
        break;
      }
      [downloadTask resume];
    }
  });
}

// 设置批量下载信息
- (void)setBatchInfo:(NSString *)batchID
          totalCount:(NSInteger)totalCount
       progressBlock:(void (^)(NSInteger current, NSInteger total))progressBlock
     completionBlock:(void (^)(NSInteger successCount,
                               NSInteger totalCount))completionBlock {
  @synchronized(self) {
    [self.batchTotalCountMap setObject:@(totalCount) forKey:batchID];
    [self.batchCompletedCountMap setObject:@(0) forKey:batchID];
    [self.batchSuccessCountMap setObject:@(0) forKey:batchID];

    if (progressBlock) {
      [self.batchProgressBlocks setObject:[progressBlock copy] forKey:batchID];
    }

    if (completionBlock) {
      [self.batchCompletionBlocks setObject:[completionBlock copy]
                                     forKey:batchID];
    }
  }
}

// 关联单个下载到批量下载
- (void)associateDownload:(NSString *)downloadID
              withBatchID:(NSString *)batchID {
  @synchronized(self) {
    [self.downloadToBatchMap setObject:batchID forKey:downloadID];
  }
}

// 批量下载完成计数并更新进度
- (void)incrementCompletedAndUpdateProgressForBatch:(NSString *)batchID
                                            success:(BOOL)success {
  DYPlusToast *progressView = nil;
  void (^progressBlock)(NSInteger current, NSInteger total) = nil;
  void (^completionBlock)(NSInteger successCount, NSInteger totalCount) = nil;
  NSInteger completedCount = 0;
  NSInteger totalCount = 0;
  NSInteger successCount = 0;
  BOOL isDone = NO;

  @synchronized(self) {
    NSNumber *totalCountNum = self.batchTotalCountMap[batchID];
    if (!totalCountNum) {
      // 批次已被取消或完成，禁止重复回调或重复 dispatch_group_leave
      return;
    }

    NSNumber *completedCountNum = self.batchCompletedCountMap[batchID];
    completedCount =
        completedCountNum ? [completedCountNum integerValue] + 1 : 1;
    [self.batchCompletedCountMap setObject:@(completedCount) forKey:batchID];

    if (success) {
      NSNumber *successCountNum = self.batchSuccessCountMap[batchID];
      successCount =
          successCountNum ? [successCountNum integerValue] + 1 : 1;
      [self.batchSuccessCountMap setObject:@(successCount) forKey:batchID];
    } else {
      successCount = [self.batchSuccessCountMap[batchID] integerValue];
    }

    totalCount = [totalCountNum integerValue];
    progressView = self.progressViews[batchID];
    progressBlock = self.batchProgressBlocks[batchID];

    if (completedCount >= totalCount) {
      isDone = YES;
      completionBlock = self.batchCompletionBlocks[batchID];

      [self.cancelHandlers removeObjectForKey:batchID];
      [self.progressViews removeObjectForKey:batchID];
      [self.batchCompletedCountMap removeObjectForKey:batchID];
      [self.batchSuccessCountMap removeObjectForKey:batchID];
      [self.batchTotalCountMap removeObjectForKey:batchID];
      [self.batchProgressBlocks removeObjectForKey:batchID];
      [self.batchCompletionBlocks removeObjectForKey:batchID];

      NSArray *downloadIDs = [self.downloadToBatchMap allKeysForObject:batchID];
      for (NSString *downloadID in downloadIDs) {
        [self.downloadToBatchMap removeObjectForKey:downloadID];
      }
    }
  }

  dispatch_async(dispatch_get_main_queue(), ^{
    if (progressView && !progressView.isCancelled) {
      float progress = totalCount > 0 ? (float)completedCount / totalCount : 0;
      [progressView setProgress:progress];
    }

    if (progressBlock) {
      progressBlock(completedCount, totalCount);
    }

    if (isDone) {
      progressView.allowSuccessAnimation = (successCount > 0);
      progressView.cancelBlock = nil;
      [progressView dismiss];
      if (completionBlock) {
        completionBlock(successCount, totalCount);
      }
    }
  });
}

// 保存完成回调
- (void)setCompletionBlock:(void (^)(BOOL success, NSURL *fileURL))completion
             forDownloadID:(NSString *)downloadID {
  if (completion) {
    @synchronized(self) {
      [self.completionBlocks setObject:[completion copy] forKey:downloadID];
    }
  }
}

// 保存媒体类型
- (void)setMediaType:(MediaType)mediaType forDownloadID:(NSString *)downloadID {
  @synchronized(self) {
    [self.mediaTypeMap setObject:@(mediaType) forKey:downloadID];
  }
}

#pragma mark - NSURLSessionDownloadDelegate

- (void)URLSession:(NSURLSession *)session
                 downloadTask:(NSURLSessionDownloadTask *)downloadTask
                 didWriteData:(int64_t)bytesWritten
            totalBytesWritten:(int64_t)totalBytesWritten
    totalBytesExpectedToWrite:(int64_t)totalBytesExpectedToWrite {
  if (totalBytesExpectedToWrite <= 0) {
    return;
  }

  float progress = (float)totalBytesWritten / totalBytesExpectedToWrite;

  dispatch_async(dispatch_get_main_queue(), ^{
    NSString *downloadIDForTask = nil;

    @synchronized(self) {
      for (NSString *key in self.downloadTasks.allKeys) {
        NSURLSessionTask *task = self.downloadTasks[key];
        if (task == downloadTask) {
          downloadIDForTask = key;
          break;
        }
      }

      if (downloadIDForTask) {
        [self.taskProgressMap setObject:@(progress) forKey:downloadIDForTask];
      }
    }

    if (downloadIDForTask) {
      DYPlusToast *progressView = nil;
      @synchronized(self) {
        progressView = self.progressViews[downloadIDForTask];
      }
      if (progressView) {
        if (!progressView.isCancelled) {
          [progressView setProgress:progress];
        }
      }
    }
  });
}

// 下载完成的代理方法
- (void)URLSession:(NSURLSession *)session
                 downloadTask:(NSURLSessionDownloadTask *)downloadTask
    didFinishDownloadingToURL:(NSURL *)location {
  NSString *downloadIDForTask = nil;
  NSString *batchID = nil;
  BOOL isBatchDownload = NO;
  MediaType mediaType = MediaTypeImage;

  @synchronized(self) {
    for (NSString *key in self.downloadTasks.allKeys) {
      NSURLSessionTask *task = self.downloadTasks[key];
      if (task == downloadTask) {
        downloadIDForTask = key;
        break;
      }
    }

    if (!downloadIDForTask) {
      return;
    }

    batchID = self.downloadToBatchMap[downloadIDForTask];
    isBatchDownload = (batchID != nil);

    NSNumber *mediaTypeNumber = self.mediaTypeMap[downloadIDForTask];
    if (mediaTypeNumber) {
      mediaType = (MediaType)[mediaTypeNumber integerValue];
    }

    if (isBatchDownload) {
      [self.downloadTasks removeObjectForKey:downloadIDForTask];
      [self.taskProgressMap removeObjectForKey:downloadIDForTask];
      [self.mediaTypeMap removeObjectForKey:downloadIDForTask];
      [self.downloadToBatchMap removeObjectForKey:downloadIDForTask];
    }
  }

  // URL 文件名是不可信输入，使用 UUID 避免目录穿越及并发同名下载覆盖。
  NSString *extension = downloadTask.originalRequest.URL.pathExtension.lowercaseString;
  NSSet *extensions = [NSSet setWithArray:@[@"png", @"jpg", @"jpeg", @"heic", @"heif", @"webp", @"gif", @"mp4", @"mov", @"m4a", @"mp3", @"aac"]];
  if (![extensions containsObject:extension]) {
    switch (mediaType) {
      case MediaTypeVideo: extension = @"mp4"; break;
      case MediaTypeAudio: extension = @"mp3"; break;
      case MediaTypeHeic: extension = @"heic"; break;
      default: extension = @"jpg"; break;
    }
  }
  NSString *fileName = [NSUUID.UUID.UUIDString stringByAppendingPathExtension:extension];
  NSURL *tempDir = [NSURL fileURLWithPath:[DYPlusPaths tempDir]];
  NSURL *destinationURL = [tempDir URLByAppendingPathComponent:fileName];
  NSError *moveError = nil;

  [[NSFileManager defaultManager] moveItemAtURL:location
                                          toURL:destinationURL
                                          error:&moveError];

  if (isBatchDownload) {
    if (!moveError) {
      [DYPlusManager saveMedia:destinationURL
                   mediaType:mediaType
                  completion:^{
                    [[DYPlusManager shared]
                        incrementCompletedAndUpdateProgressForBatch:batchID
                                                            success:YES];
                  }];
    } else {
      [[DYPlusManager shared] incrementCompletedAndUpdateProgressForBatch:batchID
                                                                success:NO];
    }
  } else {
    dispatch_async(dispatch_get_main_queue(), ^{
      DYPlusToast *progressView = nil;
      BOOL wasCancelled = NO;
      void (^completionBlock)(BOOL success, NSURL *fileURL) = nil;

      @synchronized(self) {
        progressView = self.progressViews[downloadIDForTask];
        wasCancelled = progressView.isCancelled;
        completionBlock = self.completionBlocks[downloadIDForTask];

        [self.cancelHandlers removeObjectForKey:downloadIDForTask];
        [self.progressViews removeObjectForKey:downloadIDForTask];
        [self.downloadTasks removeObjectForKey:downloadIDForTask];
        [self.taskProgressMap removeObjectForKey:downloadIDForTask];
        [self.completionBlocks removeObjectForKey:downloadIDForTask];
        [self.mediaTypeMap removeObjectForKey:downloadIDForTask];
      }

      progressView.allowSuccessAnimation = !moveError;
      progressView.cancelBlock = nil;
      [progressView dismiss];

      if (wasCancelled) {
        if (!moveError) {
          [[NSFileManager defaultManager] removeItemAtURL:destinationURL error:nil];
        }
        if (completionBlock) {
          completionBlock(NO, nil);
        }
        return;
      }

      if (!moveError) {
        if (completionBlock) {
          completionBlock(YES, destinationURL);
        }
      } else {
        if (completionBlock) {
          completionBlock(NO, nil);
        }
      }
    });
  }
}

- (void)URLSession:(NSURLSession *)session
                    task:(NSURLSessionTask *)task
    didCompleteWithError:(NSError *)error {
  if (!error) {
    return;
  }

  NSString *downloadIDForTask = nil;
  NSString *batchID = nil;
  BOOL isBatchDownload = NO;

  @synchronized(self) {
    for (NSString *key in self.downloadTasks.allKeys) {
      NSURLSessionTask *existingTask = self.downloadTasks[key];
      if (existingTask == task) {
        downloadIDForTask = key;
        break;
      }
    }

    if (!downloadIDForTask) {
      return;
    }

    batchID = self.downloadToBatchMap[downloadIDForTask];
    isBatchDownload = (batchID != nil);

    if (isBatchDownload) {
      [self.downloadTasks removeObjectForKey:downloadIDForTask];
      [self.taskProgressMap removeObjectForKey:downloadIDForTask];
      [self.mediaTypeMap removeObjectForKey:downloadIDForTask];
      [self.downloadToBatchMap removeObjectForKey:downloadIDForTask];
    }
  }

  if (isBatchDownload) {
    [[DYPlusManager shared] incrementCompletedAndUpdateProgressForBatch:batchID
                                                              success:NO];
  } else {
    dispatch_async(dispatch_get_main_queue(), ^{
      DYPlusToast *progressView = nil;
      void (^completionBlock)(BOOL success, NSURL *fileURL) = nil;

      @synchronized(self) {
        progressView = self.progressViews[downloadIDForTask];
        completionBlock = self.completionBlocks[downloadIDForTask];

        [self.cancelHandlers removeObjectForKey:downloadIDForTask];
        [self.progressViews removeObjectForKey:downloadIDForTask];
        [self.downloadTasks removeObjectForKey:downloadIDForTask];
        [self.taskProgressMap removeObjectForKey:downloadIDForTask];
        [self.completionBlocks removeObjectForKey:downloadIDForTask];
        [self.mediaTypeMap removeObjectForKey:downloadIDForTask];
      }

      progressView.cancelBlock = nil;
      [progressView dismiss];

      if (error.code != NSURLErrorCancelled) {
        [DYPlusManager showToast:@"下载失败"];
      }

      if (completionBlock) {
        completionBlock(NO, nil);
      }
    });
  }
}

// MARK: 以下都是创建保存实况的调用方法
- (void)saveLivePhoto:(NSString *)imageSourcePath
             videoUrl:(NSString *)videoSourcePath {
  // 首先检查iOS版本
  if (@available(iOS 15.0, *)) {
    // iOS 15及更高版本使用本地变量无共享状态的实现
    NSURL *photoURL = [NSURL fileURLWithPath:imageSourcePath];
    NSURL *videoURL = [NSURL fileURLWithPath:videoSourcePath];
    BOOL available = [PHAssetCreationRequest supportsAssetResourceTypes:@[
      @(PHAssetResourceTypePhoto), @(PHAssetResourceTypePairedVideo)
    ]];
    if (!available) {
      return;
    }
    void (^handleAuth)(PHAuthorizationStatus) = ^(PHAuthorizationStatus status) {
      BOOL authorized = (status == PHAuthorizationStatusAuthorized) ||
                        (status == PHAuthorizationStatusLimited);
      if (!authorized) {
        [[NSFileManager defaultManager] removeItemAtPath:imageSourcePath error:nil];
        [[NSFileManager defaultManager] removeItemAtPath:videoSourcePath error:nil];
        [DYPlusManager showToast:@"没有相册权限，无法保存实况照片"];
        return;
      }
      NSString *identifier = [NSUUID UUID].UUIDString;
      NSString *photoFile = [self filePathFromTmp:[NSString stringWithFormat:@"live_photo_%@.jpg", identifier]];
      NSString *videoFile = [self filePathFromTmp:[NSString stringWithFormat:@"live_video_%@.mov", identifier]];
      if (![self addMetadataToPhoto:photoURL outputFile:photoFile identifier:identifier]) {
        [[NSFileManager defaultManager] removeItemAtPath:imageSourcePath error:nil];
        [[NSFileManager defaultManager] removeItemAtPath:videoSourcePath error:nil];
        [[NSFileManager defaultManager] removeItemAtPath:photoFile error:nil];
        [DYPlusManager showToast:@"保存实况照片失败"];
        return;
      }

      AVAssetReader *localReader = nil;
      AVAssetWriter *localWriter = nil;
      dispatch_queue_t localQueue = dispatch_queue_create("com.dyplus.livephoto.single", DISPATCH_QUEUE_SERIAL);
      dispatch_group_t localGroup = dispatch_group_create();
      [self addMetadataToVideoWithLocalVars:videoURL
                                  photoFile:photoFile
                                 outputFile:videoFile
                                 identifier:identifier
                                     reader:&localReader
                                     writer:&localWriter
                                      queue:localQueue
                                      group:localGroup
                                   complete:^(BOOL success, NSString *outPhotoFile,
                                              NSString *outVideoFile, NSError *error) {
                                     if (!success || !outPhotoFile || !outVideoFile) {
                                       [[NSFileManager defaultManager] removeItemAtPath:imageSourcePath error:nil];
                                       [[NSFileManager defaultManager] removeItemAtPath:videoSourcePath error:nil];
                                       if (photoFile) [[NSFileManager defaultManager] removeItemAtPath:photoFile error:nil];
                                       if (videoFile) [[NSFileManager defaultManager] removeItemAtPath:videoFile error:nil];
                                       [DYPlusManager showToast:@"保存实况照片失败"];
                                       return;
                                     }
                                     NSURL *photo = [NSURL fileURLWithPath:outPhotoFile];
                                     NSURL *video = [NSURL fileURLWithPath:outVideoFile];
                                     [[PHPhotoLibrary sharedPhotoLibrary]
                                         performChanges:^{
                                           PHAssetCreationRequest *request =
                                               [PHAssetCreationRequest creationRequestForAsset];
                                           [request addResourceWithType:PHAssetResourceTypePhoto
                                                                fileURL:photo
                                                                options:nil];
                                           [request
                                               addResourceWithType:PHAssetResourceTypePairedVideo
                                                           fileURL:video
                                                           options:nil];
                                         }
                                         completionHandler:^(BOOL saved,
                                                             NSError *_Nullable saveError) {
                                           [[NSFileManager defaultManager]
                                               removeItemAtPath:imageSourcePath
                                                          error:nil];
                                           [[NSFileManager defaultManager]
                                               removeItemAtPath:videoSourcePath
                                                          error:nil];
                                           [[NSFileManager defaultManager]
                                               removeItemAtPath:outPhotoFile
                                                          error:nil];
                                           [[NSFileManager defaultManager]
                                               removeItemAtPath:outVideoFile
                                                          error:nil];
                                           if (!saved) {
                                             [DYPlusManager showToast:@"保存实况照片失败"];
                                           }
                                         }];
                                   }];
    };
    [PHPhotoLibrary requestAuthorizationForAccessLevel:PHAccessLevelAddOnly
                                               handler:handleAuth];
  } else {
    dispatch_async(dispatch_get_main_queue(), ^{
      [DYPlusManager
          showToast:@"当前iOS版本不支持实况照片，将分别保存图片和视频"];
    });
  }
}

- (BOOL)addMetadataToPhoto:(NSURL *)photoURL
                outputFile:(NSString *)outputFile
                identifier:(NSString *)identifier {
  if (!photoURL || outputFile.length == 0 || identifier.length == 0) {
    return NO;
  }
  UIImage *image = [UIImage imageWithContentsOfFile:photoURL.path];
  CGImageRef imageRef = image.CGImage;
  if (!imageRef) {
    return NO;
  }
  NSDictionary *imageMetadata = @{
    (NSString *)kCGImagePropertyMakerAppleDictionary : @{@"17" : identifier}
  };
  // 使用全新 NSMutableData，避免在源图片字节后追加导致文件损坏；并确保 CFRelease(dest)。
  NSMutableData *outData = [NSMutableData data];
  CGImageDestinationRef dest = CGImageDestinationCreateWithData(
      (__bridge CFMutableDataRef)outData, kUTTypeJPEG, 1, NULL);
  if (!dest) {
    return NO;
  }
  CGImageDestinationAddImage(dest, imageRef, (__bridge CFDictionaryRef)imageMetadata);
  BOOL finalized = CGImageDestinationFinalize(dest);
  CFRelease(dest);
  if (!finalized || outData.length == 0) {
    return NO;
  }
  return [outData writeToFile:outputFile atomically:YES];
}

- (AVMetadataItem *)createContentIdentifierMetadataItem:(NSString *)identifier {
  AVMutableMetadataItem *item = [AVMutableMetadataItem metadataItem];
  item.keySpace = AVMetadataKeySpaceQuickTimeMetadata;
  item.key = AVMetadataQuickTimeMetadataKeyContentIdentifier;
  item.value = identifier;
  return item;
}

- (AVAssetWriterInput *)createStillImageTimeAssetWriterInput {
  NSArray *spec = @[ @{
    (NSString *)
    kCMMetadataFormatDescriptionMetadataSpecificationKey_Identifier :
        @"mdta/com.apple.quicktime.still-image-time",
    (NSString *)kCMMetadataFormatDescriptionMetadataSpecificationKey_DataType :
        (NSString *)kCMMetadataBaseDataType_SInt8
  } ];
  CMFormatDescriptionRef desc = NULL;
  OSStatus status = CMMetadataFormatDescriptionCreateWithMetadataSpecifications(
      kCFAllocatorDefault, kCMMetadataFormatType_Boxed,
      (__bridge CFArrayRef)spec, &desc);
  if (status != noErr || !desc) {
    if (desc) {
      CFRelease(desc);
    }
    return nil;
  }
  AVAssetWriterInput *input =
      [AVAssetWriterInput assetWriterInputWithMediaType:AVMediaTypeMetadata
                                         outputSettings:nil
                                       sourceFormatHint:desc];
  CFRelease(desc);
  return input;
}

- (AVMetadataItem *)createStillImageTimeMetadataItem {
  AVMutableMetadataItem *item = [AVMutableMetadataItem metadataItem];
  item.keySpace = AVMetadataKeySpaceQuickTimeMetadata;
  item.key = @"com.apple.quicktime.still-image-time";
  item.value = @(-1);
  item.dataType = (NSString *)kCMMetadataBaseDataType_SInt8;
  return item;
}
- (NSString *)filePathFromTmp:(NSString *)filename {
  NSString *tempPath = [DYPlusPaths tempDir];
  NSString *filePath = [tempPath stringByAppendingPathComponent:filename];
  return filePath;
}

- (void)deleteFile:(NSString *)file {
  NSFileManager *fm = [NSFileManager defaultManager];
  if ([fm fileExistsAtPath:file]) {
    [fm removeItemAtPath:file error:nil];
  }
}

+ (void)downloadAllLivePhotos:(NSArray<NSDictionary *> *)livePhotos {
  if (livePhotos.count == 0) {
    return;
  }

  [self downloadAllLivePhotosWithProgress:livePhotos
                                 progress:nil
                               completion:^(NSInteger successCount,
                                            NSInteger totalCount){
                               }];
}
+ (void)downloadAllLivePhotosWithProgress:(NSArray<NSDictionary *> *)livePhotos
                                 progress:(void (^)(NSInteger current, NSInteger total))progressBlock
                               completion:(void (^)(NSInteger successCount, NSInteger totalCount))completion {
    if (livePhotos.count == 0) {
        if (completion) {
            completion(0, 0);
        }
        return;
    }

    NSInteger totalCount = livePhotos.count;

    // 检查iOS版本是否支持实况照片
    BOOL supportsLivePhoto = NO;
    if (@available(iOS 15.0, *)) {
        supportsLivePhoto = YES;
    }

    if (!supportsLivePhoto) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self showToast:@"当前iOS版本不支持实况照片"];
            if (completion) {
                completion(0, totalCount);
            }
        });
        return;
    }

    NSArray<NSDictionary *> *livePhotosCopy = [livePhotos copy];

    // 创建进度显示UI
    dispatch_async(dispatch_get_main_queue(), ^{
        CGRect screenBounds = [UIScreen mainScreen].bounds;
        DYPlusToast *progressView = [[DYPlusToast alloc] initWithFrame:screenBounds];
        [progressView show];

        DYPlusManager *manager = [DYPlusManager shared];
        NSString *batchID = [NSUUID UUID].UUIDString;
        NSString *livePhotoPath = [[[DYPlusPaths tempDir] stringByAppendingPathComponent:@"LivePhotoBatch"]
                                   stringByAppendingPathComponent:batchID];
        NSFileManager *fileManager = [NSFileManager defaultManager];
        [fileManager createDirectoryAtPath:livePhotoPath withIntermediateDirectories:YES attributes:nil error:nil];

        NSObject *batchLock = [NSObject new];
        __block BOOL cancelled = NO;
        __block BOOL finished = NO;
        NSMutableSet<NSString *> *batchTaskIDs = [NSMutableSet set];

        NSMutableArray<NSMutableDictionary *> *downloadedFiles = [NSMutableArray arrayWithCapacity:totalCount];
        for (NSInteger i = 0; i < totalCount; i++) {
            NSDictionary *entry = [livePhotosCopy[i] isKindOfClass:[NSDictionary class]] ? livePhotosCopy[i] : @{};
            NSString *imgURL = [entry[@"imageURL"] isKindOfClass:[NSString class]] ? entry[@"imageURL"] : @"";
            NSString *vidURL = [entry[@"videoURL"] isKindOfClass:[NSString class]] ? entry[@"videoURL"] : @"";
            [downloadedFiles addObject:[@{@"imageURL": imgURL,
                                          @"videoURL": vidURL,
                                          @"imagePath": [NSNull null],
                                          @"videoPath": [NSNull null]} mutableCopy]];
        }

        // 进度计算 - 为三个阶段分配权重
        NSInteger totalSteps = totalCount * 10; // 每个实况照片总共10步(4+4+2)
        __block NSInteger completedSteps = 0;

        void (^finishBatch)(NSInteger, BOOL) = ^(NSInteger finalSuccess, BOOL allowSuccessAnim) {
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
                [[NSFileManager defaultManager] removeItemAtPath:livePhotoPath error:nil];
            });
            dispatch_async(dispatch_get_main_queue(), ^{
                progressView.allowSuccessAnimation = allowSuccessAnim;
                progressView.cancelBlock = nil;
                [progressView dismiss];
                if (completion) {
                    completion(finalSuccess, totalCount);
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
            progressView.isCancelled = YES;
            finishBatch(0, NO);
        };

        [manager registerCancelHandler:cancelBatch forKey:batchID];
        @synchronized(manager) {
            [manager.progressViews setObject:progressView forKey:batchID];
        }
        progressView.cancelBlock = cancelBatch;

        BOOL (^isBatchCancelled)(void) = ^BOOL {
            @synchronized(batchLock) {
                return cancelled || finished;
            }
        };

        // 更新进度的block
        void (^updateProgress)(NSString *) = ^(__unused NSString *statusText) {
            NSInteger currentSteps = 0;
            @synchronized(batchLock) {
                if (cancelled || finished) {
                    return;
                }
                currentSteps = completedSteps;
            }
            float progress = totalSteps > 0 ? (float)currentSteps / totalSteps : 0.0f;

            dispatch_async(dispatch_get_main_queue(), ^{
                if (isBatchCancelled()) {
                    return;
                }
                [progressView setProgress:progress];
                if (progressBlock) {
                    progressBlock(currentSteps, totalSteps);
                }
            });
        };

        // 下载完成后的处理
        void (^finishProcess)(void) = ^{
            if (isBatchCancelled()) {
                return;
            }
            __block NSInteger successCount = 0;

            void (^handleAuth)(PHAuthorizationStatus) = ^(PHAuthorizationStatus status) {
                if (isBatchCancelled()) {
                    return;
                }
                BOOL authorized = (status == PHAuthorizationStatusAuthorized) ||
                                  (status == PHAuthorizationStatusLimited);
                if (!authorized) {
                    [self showToast:@"没有相册权限，无法保存实况照片"];
                    finishBatch(0, NO);
                    return;
                }

                dispatch_queue_t processQueue = dispatch_queue_create("com.dyyy.livephoto.process", DISPATCH_QUEUE_SERIAL);
                dispatch_group_t saveGroup = dispatch_group_create();

                NSMutableArray<NSDictionary *> *validItems = [NSMutableArray array];
                @synchronized(batchLock) {
                    for (NSMutableDictionary *fileInfo in downloadedFiles) {
                        NSString *imagePath = fileInfo[@"imagePath"];
                        NSString *videoPath = fileInfo[@"videoPath"];
                        if ([imagePath isKindOfClass:[NSString class]] &&
                            [videoPath isKindOfClass:[NSString class]] &&
                            [fileManager fileExistsAtPath:imagePath] &&
                            [fileManager fileExistsAtPath:videoPath]) {
                            [validItems addObject:@{@"imagePath": imagePath, @"videoPath": videoPath}];
                        }
                    }
                }

                if (validItems.count == 0) {
                    finishBatch(0, NO);
                    return;
                }

                for (NSDictionary *fileInfo in validItems) {
                    if (isBatchCancelled()) {
                        break;
                    }
                    NSString *imagePath = fileInfo[@"imagePath"];
                    NSString *videoPath = fileInfo[@"videoPath"];

                    dispatch_group_enter(saveGroup);

                    dispatch_async(processQueue, ^{
                        if (isBatchCancelled()) {
                            [fileManager removeItemAtPath:imagePath error:nil];
                            [fileManager removeItemAtPath:videoPath error:nil];
                            dispatch_group_leave(saveGroup);
                            return;
                        }

                        NSString *identifier = [NSUUID UUID].UUIDString;
                        NSString *photoFile = [livePhotoPath stringByAppendingPathComponent:[NSString stringWithFormat:@"photo_%@.jpg", identifier]];
                        NSString *videoFile = [livePhotoPath stringByAppendingPathComponent:[NSString stringWithFormat:@"video_%@.mov", identifier]];

                        BOOL photoOK = [[DYPlusManager shared] addMetadataToPhoto:[NSURL fileURLWithPath:imagePath]
                                                                       outputFile:photoFile
                                                                       identifier:identifier];
                        if (!photoOK) {
                            [fileManager removeItemAtPath:imagePath error:nil];
                            [fileManager removeItemAtPath:videoPath error:nil];
                            [fileManager removeItemAtPath:photoFile error:nil];
                            @synchronized(batchLock) {
                                completedSteps += 2;
                            }
                            updateProgress(nil);
                            dispatch_group_leave(saveGroup);
                            return;
                        }

                        AVAssetReader *localReader = nil;
                        AVAssetWriter *localWriter = nil;
                        dispatch_queue_t localQueue = dispatch_queue_create("com.dyplus.livephoto.track", DISPATCH_QUEUE_SERIAL);
                        dispatch_group_t localGroup = dispatch_group_create();

                        [[DYPlusManager shared] addMetadataToVideoWithLocalVars:[NSURL fileURLWithPath:videoPath]
                                                                      photoFile:photoFile
                                                                     outputFile:videoFile
                                                                     identifier:identifier
                                                                         reader:&localReader
                                                                         writer:&localWriter
                                                                          queue:localQueue
                                                                          group:localGroup
                                                                       complete:^(BOOL success, NSString *outPhotoFile, NSString *outVideoFile, NSError *error) {
                            if (isBatchCancelled() || !success || !outPhotoFile || !outVideoFile) {
                                [fileManager removeItemAtPath:imagePath error:nil];
                                [fileManager removeItemAtPath:videoPath error:nil];
                                if (photoFile) [fileManager removeItemAtPath:photoFile error:nil];
                                if (videoFile) [fileManager removeItemAtPath:videoFile error:nil];

                                @synchronized(batchLock) {
                                    completedSteps += 2;
                                }
                                updateProgress(nil);
                                dispatch_group_leave(saveGroup);
                                return;
                            }

                            NSURL *photo = [NSURL fileURLWithPath:outPhotoFile];
                            NSURL *video = [NSURL fileURLWithPath:outVideoFile];

                            [[PHPhotoLibrary sharedPhotoLibrary] performChanges:^{
                                PHAssetCreationRequest *request = [PHAssetCreationRequest creationRequestForAsset];
                                [request addResourceWithType:PHAssetResourceTypePhoto fileURL:photo options:nil];
                                [request addResourceWithType:PHAssetResourceTypePairedVideo fileURL:video options:nil];
                            } completionHandler:^(BOOL saved, NSError *_Nullable saveError) {
                                [fileManager removeItemAtPath:imagePath error:nil];
                                [fileManager removeItemAtPath:videoPath error:nil];
                                [fileManager removeItemAtPath:outPhotoFile error:nil];
                                [fileManager removeItemAtPath:outVideoFile error:nil];

                                @synchronized(batchLock) {
                                    if (saved && !cancelled && !finished) {
                                        successCount++;
                                    }
                                    completedSteps += 2;
                                }
                                updateProgress(nil);
                                dispatch_group_leave(saveGroup);
                            }];
                        }];
                    });
                }

                dispatch_group_notify(saveGroup, dispatch_get_main_queue(), ^{
                    if (isBatchCancelled()) {
                        return;
                    }
                    NSInteger finalSuccess = 0;
                    @synchronized(batchLock) {
                        finalSuccess = successCount;
                    }
                    finishBatch(finalSuccess, finalSuccess > 0);
                });
            };

            [PHPhotoLibrary requestAuthorizationForAccessLevel:PHAccessLevelAddOnly handler:handleAuth];
        };

        NSURLSession *fileSession = manager.fileDownloadSession;

        // 第一阶段：批量下载所有图片（流式下载落盘，避免整份 NSData 占满内存）
        dispatch_group_t imageDownloadGroup = dispatch_group_create();
        updateProgress(@"正在下载图片...");

        for (NSInteger i = 0; i < totalCount; i++) {
            if (isBatchCancelled()) {
                break;
            }
            NSString *imageURLString = nil;
            @synchronized(batchLock) {
                imageURLString = downloadedFiles[i][@"imageURL"];
            }
            NSURL *imageURL = imageURLString.length > 0 ? [NSURL URLWithString:imageURLString] : nil;

            if (!imageURL) {
                @synchronized(batchLock) {
                    completedSteps += 4;
                }
                updateProgress(nil);
                continue;
            }

            dispatch_group_enter(imageDownloadGroup);

            NSString *uniqueID = [NSUUID UUID].UUIDString;
            NSString *imagePath = [livePhotoPath stringByAppendingPathComponent:[NSString stringWithFormat:@"%@.heic", uniqueID]];
            NSString *taskID = [NSString stringWithFormat:@"lp_img_%@_%@", batchID, uniqueID];

            NSURLRequest *request = [NSURLRequest requestWithURL:imageURL
                                                     cachePolicy:NSURLRequestUseProtocolCachePolicy
                                                 timeoutInterval:60.0];
            NSURLSessionDownloadTask *imageTask = [fileSession downloadTaskWithRequest:request completionHandler:^(NSURL *location, NSURLResponse *response, NSError *error) {
                [manager unregisterActiveTaskForKey:taskID];
                BOOL shouldSave = NO;
                @synchronized(batchLock) {
                    [batchTaskIDs removeObject:taskID];
                    shouldSave = !cancelled && !finished;
                }

                NSInteger statusCode = [response isKindOfClass:[NSHTTPURLResponse class]]
                    ? ((NSHTTPURLResponse *)response).statusCode
                    : 200;
                if (shouldSave && !error && location && statusCode < 400) {
                    [[NSFileManager defaultManager] removeItemAtPath:imagePath error:nil];
                    if ([[NSFileManager defaultManager] moveItemAtPath:location.path toPath:imagePath error:nil]) {
                        @synchronized(batchLock) {
                            if (!cancelled && !finished) {
                                downloadedFiles[i][@"imagePath"] = imagePath;
                            } else {
                                [[NSFileManager defaultManager] removeItemAtPath:imagePath error:nil];
                            }
                        }
                    }
                }

                @synchronized(batchLock) {
                    completedSteps += 4;
                }
                updateProgress(nil);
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

        // 所有图片下载完成后，开始下载视频
        dispatch_group_notify(imageDownloadGroup, dispatch_get_main_queue(), ^{
            if (isBatchCancelled()) {
                return;
            }
            updateProgress(@"正在下载视频...");

            dispatch_group_t videoDownloadGroup = dispatch_group_create();

            for (NSInteger i = 0; i < totalCount; i++) {
                if (isBatchCancelled()) {
                    break;
                }
                NSString *imagePath = nil;
                NSString *videoURLString = nil;
                @synchronized(batchLock) {
                    id imgObj = downloadedFiles[i][@"imagePath"];
                    imagePath = [imgObj isKindOfClass:[NSString class]] ? imgObj : nil;
                    videoURLString = downloadedFiles[i][@"videoURL"];
                }

                if (!imagePath) {
                    @synchronized(batchLock) {
                        completedSteps += 4;
                    }
                    updateProgress(nil);
                    continue;
                }

                NSURL *videoURL = videoURLString.length > 0 ? [NSURL URLWithString:videoURLString] : nil;
                if (!videoURL) {
                    @synchronized(batchLock) {
                        completedSteps += 4;
                    }
                    updateProgress(nil);
                    continue;
                }

                dispatch_group_enter(videoDownloadGroup);

                NSString *baseName = [[imagePath lastPathComponent] stringByDeletingPathExtension];
                NSString *videoPath = [livePhotoPath stringByAppendingPathComponent:[NSString stringWithFormat:@"%@.mp4", baseName]];
                NSString *taskID = [NSString stringWithFormat:@"lp_vid_%@_%@", batchID, baseName];

                NSURLRequest *request = [NSURLRequest requestWithURL:videoURL
                                                         cachePolicy:NSURLRequestUseProtocolCachePolicy
                                                     timeoutInterval:60.0];
                NSURLSessionDownloadTask *videoTask = [fileSession downloadTaskWithRequest:request completionHandler:^(NSURL *location, NSURLResponse *response, NSError *error) {
                    [manager unregisterActiveTaskForKey:taskID];
                    BOOL shouldSave = NO;
                    @synchronized(batchLock) {
                        [batchTaskIDs removeObject:taskID];
                        shouldSave = !cancelled && !finished;
                    }

                    NSInteger statusCode = [response isKindOfClass:[NSHTTPURLResponse class]]
                        ? ((NSHTTPURLResponse *)response).statusCode
                        : 200;
                    if (shouldSave && !error && location && statusCode < 400) {
                        [[NSFileManager defaultManager] removeItemAtPath:videoPath error:nil];
                        if ([[NSFileManager defaultManager] moveItemAtPath:location.path toPath:videoPath error:nil]) {
                            @synchronized(batchLock) {
                                if (!cancelled && !finished) {
                                    downloadedFiles[i][@"videoPath"] = videoPath;
                                } else {
                                    [[NSFileManager defaultManager] removeItemAtPath:videoPath error:nil];
                                }
                            }
                        }
                    }

                    @synchronized(batchLock) {
                        completedSteps += 4;
                    }
                    updateProgress(nil);
                    dispatch_group_leave(videoDownloadGroup);
                }];

                BOOL canResume = NO;
                @synchronized(batchLock) {
                    if (!cancelled && !finished) {
                        [batchTaskIDs addObject:taskID];
                        canResume = YES;
                    }
                }
                if (canResume) {
                    [manager registerActiveTask:videoTask forKey:taskID];
                    [videoTask resume];
                } else {
                    [videoTask cancel];
                    dispatch_group_leave(videoDownloadGroup);
                }
            }

            // 所有视频下载完成后，开始合成实况照片
            dispatch_group_notify(videoDownloadGroup, dispatch_get_main_queue(), ^{
                if (isBatchCancelled()) {
                    return;
                }
                finishProcess();
            });
        });
    });
}

// 使用本地变量处理视频
- (void)addMetadataToVideoWithLocalVars:(NSURL *)videoURL
                              photoFile:(NSString *)photoFile
                             outputFile:(NSString *)outputFile
                             identifier:(NSString *)identifier
                                 reader:(AVAssetReader **)readerPtr
                                 writer:(AVAssetWriter **)writerPtr
                                  queue:(dispatch_queue_t)workQueue
                                  group:(dispatch_group_t)workGroup
                               complete:(void (^)(BOOL success, NSString *photoFile, NSString *videoFile, NSError *error))complete {
    NSError *error = nil;
    AVAsset *videoAsset = [AVAsset assetWithURL:videoURL];
    AVAssetReader *assetReader = [AVAssetReader assetReaderWithAsset:videoAsset error:&error];
    if (error || !assetReader) {
        if (complete) complete(NO, photoFile, nil, error);
        return;
    }
    
    if (readerPtr) *readerPtr = assetReader;
    
    NSMutableArray<AVMetadataItem *> *metadata = [videoAsset.metadata mutableCopy] ?: [NSMutableArray array];
    AVMetadataItem *item = [self createContentIdentifierMetadataItem:identifier];
    [metadata addObject:item];
    NSURL *videoFileURL = [NSURL fileURLWithPath:outputFile];
    [self deleteFile:outputFile];
    
    AVAssetWriter *assetWriter = [AVAssetWriter assetWriterWithURL:videoFileURL fileType:AVFileTypeQuickTimeMovie error:&error];
    if (error || !assetWriter) {
        if (complete) complete(NO, photoFile, nil, error);
        return;
    }
    
    if (writerPtr) *writerPtr = assetWriter;
    [assetWriter setMetadata:metadata];
    
    NSArray<AVAssetTrack *> *tracks = [videoAsset tracks];
    for (AVAssetTrack *track in tracks) {
        NSDictionary *readerOutputSettings = nil;
        NSDictionary *writerOuputSettings = nil;
        if ([track.mediaType isEqualToString:AVMediaTypeAudio]) {
            readerOutputSettings = @{AVFormatIDKey : @(kAudioFormatLinearPCM)};
            writerOuputSettings = @{
                AVFormatIDKey : @(kAudioFormatMPEG4AAC),
                AVSampleRateKey : @(44100),
                AVNumberOfChannelsKey : @(2),
                AVEncoderBitRateKey : @(128000)
            };
        }
        
        AVAssetReaderTrackOutput *output = [AVAssetReaderTrackOutput assetReaderTrackOutputWithTrack:track outputSettings:readerOutputSettings];
        AVAssetWriterInput *input = [AVAssetWriterInput assetWriterInputWithMediaType:track.mediaType outputSettings:writerOuputSettings];
        
        if ([assetReader canAddOutput:output] && [assetWriter canAddInput:input]) {
            [assetReader addOutput:output];
            [assetWriter addInput:input];
        }
    }
    
    AVAssetWriterInput *metaInput = [self createStillImageTimeAssetWriterInput];
    AVAssetWriterInputMetadataAdaptor *adaptor = metaInput ? [AVAssetWriterInputMetadataAdaptor assetWriterInputMetadataAdaptorWithAssetWriterInput:metaInput] : nil;
    if (metaInput && [assetWriter canAddInput:metaInput]) {
        [assetWriter addInput:metaInput];
    }
    
    if (![assetWriter startWriting]) {
        if (complete) complete(NO, photoFile, nil, assetWriter.error);
        return;
    }
    [assetWriter startSessionAtSourceTime:kCMTimeZero];
    if (![assetReader startReading]) {
        [assetWriter cancelWriting];
        if (complete) complete(NO, photoFile, nil, assetReader.error);
        return;
    }
    
    if (adaptor) {
        AVMetadataItem *timedItem = [self createStillImageTimeMetadataItem];
        CMTimeRange timedRange = CMTimeRangeMake(kCMTimeZero, CMTimeMake(1, 100));
        AVTimedMetadataGroup *timedMetadataGroup = [[AVTimedMetadataGroup alloc] initWithItems:@[ timedItem ] timeRange:timedRange];
        [adaptor appendTimedMetadataGroup:timedMetadataGroup];
        [metaInput markAsFinished];
    }
    
    // AVAssetWriterInput requestMediaDataWhenReadyOnQueue: 要求串行队列
    dispatch_queue_t serialQueue = dispatch_queue_create("com.dyplus.livephoto.track", DISPATCH_QUEUE_SERIAL);
    NSInteger trackCount = MIN(assetReader.outputs.count, assetWriter.inputs.count);
    for (NSInteger i = 0; i < trackCount; ++i) {
        dispatch_group_enter(workGroup);
        [self writeTrackWithLocalVars:i reader:assetReader writer:assetWriter queue:serialQueue group:workGroup];
    }
    
    dispatch_group_notify(workGroup, dispatch_get_main_queue(), ^{
        [assetReader cancelReading];
        [assetWriter finishWritingWithCompletionHandler:^{
            AVAssetWriterStatus status = assetWriter.status;
            if (status == AVAssetWriterStatusCompleted) {
                if (complete) complete(YES, photoFile, outputFile, nil);
            } else {
                if (complete) complete(NO, photoFile, nil, assetWriter.error);
            }
        }];
    });
}

// 处理视频曲目的写入（必须在串行队列上执行，且每条轨道只 leave 一次）
- (void)writeTrackWithLocalVars:(NSInteger)trackIndex 
                         reader:(AVAssetReader *)assetReader
                         writer:(AVAssetWriter *)assetWriter
                          queue:(dispatch_queue_t)workQueue
                          group:(dispatch_group_t)workGroup {
    AVAssetReaderOutput *output = assetReader.outputs[trackIndex];
    AVAssetWriterInput *input = assetWriter.inputs[trackIndex];
    __block BOOL finished = NO;

    [input requestMediaDataWhenReadyOnQueue:workQueue usingBlock:^{
        if (finished) {
            return;
        }
        while (input.readyForMoreMediaData) {
            AVAssetReaderStatus status = assetReader.status;
            CMSampleBufferRef buffer = NULL;
            if ((status == AVAssetReaderStatusReading) && (buffer = [output copyNextSampleBuffer])) {
                BOOL success = [input appendSampleBuffer:buffer];
                CFRelease(buffer);
                if (!success) {
                    finished = YES;
                    [input markAsFinished];
                    dispatch_group_leave(workGroup);
                    return;
                }
            } else {
                finished = YES;
                [input markAsFinished];
                dispatch_group_leave(workGroup);
                return;
            }
        }
    }];
}

+ (void)parseAndDownloadVideoWithShareLink:(NSString *)shareLink
                                    apiKey:(NSString *)apiKey {
  if (shareLink.length == 0 || apiKey.length == 0) {
    [self showToast:@"分享链接或API密钥无效"];
    return;
  }

  NSMutableCharacterSet *queryValueCharacters = [NSCharacterSet.URLQueryAllowedCharacterSet mutableCopy];
  [queryValueCharacters removeCharactersInString:@"&=+?#"];
  NSString *apiUrl = [apiKey stringByAppendingString:[shareLink stringByAddingPercentEncodingWithAllowedCharacters:queryValueCharacters] ?: @""];
  NSURL *url = [NSURL URLWithString:apiUrl];
  DYPlusFetchRemoteConfiguration(url, ^(NSData *data, __unused NSURLResponse *response, NSError *error) {
          NSError *jsonError = nil;
          NSDictionary *dataDict = error ? nil : DYPlusDownloadResponse(data, &jsonError);
          dispatch_async(dispatch_get_main_queue(), ^{
            if (error) {
              [self showToast:[NSString
                                  stringWithFormat:@"接口请求失败: %@",
                                                   error.localizedDescription]];
              return;
            }

            if (!dataDict) {
              [self showToast:jsonError.localizedDescription ?: @"解析接口返回数据失败"];
              return;
            }
            NSArray *videos = dataDict[@"videos"];
            NSArray *images = dataDict[@"images"];
            NSArray *videoList = dataDict[@"video_list"];
            BOOL hasVideos =
                [videos isKindOfClass:[NSArray class]] && videos.count > 0;
            BOOL hasImages =
                [images isKindOfClass:[NSArray class]] && images.count > 0;
            BOOL hasVideoList = [videoList isKindOfClass:[NSArray class]] &&
                                videoList.count > 0;
            BOOL shouldShowQualityOptions =
                [[NSUserDefaults standardUserDefaults]
                    boolForKey:@"DYYYShowAllVideoQuality"];

            // 如果启用了显示清晰度选项，并且存在 videoList，则弹出选择面板
            if (shouldShowQualityOptions && hasVideoList) {
              AWEUserActionSheetView *actionSheet =
                  [[NSClassFromString(@"AWEUserActionSheetView") alloc] init];
              NSMutableArray *actions = [NSMutableArray array];

              for (NSDictionary *videoDict in videoList) {
                NSString *url = videoDict[@"url"];
                NSString *level = videoDict[@"level"];
                if (url.length > 0 && level.length > 0) {
                  AWEUserSheetAction *qualityAction = [NSClassFromString(
                      @"AWEUserSheetAction")
                      actionWithTitle:level
                              imgName:nil
                              handler:^{
                                NSURL *videoDownloadUrl =
                                    [NSURL URLWithString:url];
                                [self
                                    downloadMedia:videoDownloadUrl
                                        mediaType:MediaTypeVideo
                                       completion:^(BOOL success) {
                                         if (success) {
                                         } else {
                                           [self showToast:
                                                     [NSString
                                                         stringWithFormat:
                                                             @"已取消保存 (%@)",
                                                             level]];
                                         }
                                       }];
                              }];
                  [actions addObject:qualityAction];
                }
              }

              // 附加批量下载选项（如果开启清晰度选项 + 有视频/图片）
              if (hasVideos || hasImages) {
                AWEUserSheetAction *batchDownloadAction =
                    [NSClassFromString(@"AWEUserSheetAction")
                        actionWithTitle:@"批量下载所有资源"
                                imgName:nil
                                handler:^{
                                  [self batchDownloadResources:videos
                                                        images:images];
                                }];
                [actions addObject:batchDownloadAction];
              }

              if (actions.count > 0) {
                [actionSheet setActions:actions];
                [actionSheet show];
                return;
              }
            }

            // 如果未开启清晰度选项，但有 video_list，自动下载第一个清晰度
            if (!shouldShowQualityOptions && hasVideoList) {
              NSDictionary *firstVideo = videoList.firstObject;
              NSString *url = firstVideo[@"url"];
              NSString *level = firstVideo[@"level"] ?: @"默认清晰度";

              if (url.length > 0) {
                NSURL *videoDownloadUrl = [NSURL URLWithString:url];
                [self downloadMedia:videoDownloadUrl
                          mediaType:MediaTypeVideo
                         completion:^(BOOL success) {
                           if (success) {
                           } else {
                             [self showToast:[NSString stringWithFormat:
                                                           @"已取消保存 (%@)",
                                                           level]];
                           }
                         }];
                return;
              }
            }

            [self batchDownloadResources:videos images:images];
          });
        });
}

+ (void)batchDownloadResources:(NSArray *)videos images:(NSArray *)images {
  BOOL hasVideos = [videos isKindOfClass:[NSArray class]] && videos.count > 0;
  BOOL hasImages = [images isKindOfClass:[NSArray class]] && images.count > 0;

  NSMutableArray<id> *videoFiles =
      [NSMutableArray arrayWithCapacity:videos.count];
  NSMutableArray<id> *imageFiles =
      [NSMutableArray arrayWithCapacity:images.count];
  for (NSInteger i = 0; i < videos.count; i++)
    [videoFiles addObject:[NSNull null]];
  for (NSInteger i = 0; i < images.count; i++)
    [imageFiles addObject:[NSNull null]];

  dispatch_group_t downloadGroup = dispatch_group_create();

  if (hasVideos) {
    for (NSInteger i = 0; i < videos.count; i++) {
      NSDictionary *videoDict = videos[i];
      NSString *videoUrl = videoDict[@"url"];
      if (videoUrl.length == 0) {
        continue;
      }
      dispatch_group_enter(downloadGroup);
      NSURL *videoDownloadUrl = [NSURL URLWithString:videoUrl];
      [self downloadMediaWithProgress:videoDownloadUrl
                            mediaType:MediaTypeVideo
                             progress:nil
                           completion:^(BOOL success, NSURL *fileURL) {
                             if (success && fileURL) {
                               @synchronized(videoFiles) {
                                 videoFiles[i] = fileURL;
                               }
                             }
                             dispatch_group_leave(downloadGroup);
                           }];
    }
  }

  if (hasImages) {
    for (NSInteger i = 0; i < images.count; i++) {
      NSString *imageUrl = images[i];
      if (imageUrl.length == 0) {
        continue;
      }
      dispatch_group_enter(downloadGroup);
      NSURL *imageDownloadUrl = [NSURL URLWithString:imageUrl];
      [self downloadMediaWithProgress:imageDownloadUrl
                            mediaType:MediaTypeImage
                             progress:nil
                           completion:^(BOOL success, NSURL *fileURL) {
                             if (success && fileURL) {
                               @synchronized(imageFiles) {
                                 imageFiles[i] = fileURL;
                               }
                             }
                             dispatch_group_leave(downloadGroup);
                           }];
    }
  }

  dispatch_group_notify(downloadGroup, dispatch_get_main_queue(), ^{
    for (id file in videoFiles) {
      if ([file isKindOfClass:[NSURL class]]) {
        [self saveMedia:(NSURL *)file mediaType:MediaTypeVideo completion:nil];
      }
    }

    for (id file in imageFiles) {
      if ([file isKindOfClass:[NSURL class]]) {
        [self saveMedia:(NSURL *)file mediaType:MediaTypeImage completion:nil];
      }
    }
  });
}

@end
