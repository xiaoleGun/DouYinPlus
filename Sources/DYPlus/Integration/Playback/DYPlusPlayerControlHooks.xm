#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import "Core/Utilities/DYPlusUtils.h"
#import "Services/Media/DYPlusManager.h"
#import "Integration/Headers/DYPlusAwemeHeaders.h"

%hook AWEURLModel
%new
- (NSURL *)getDYPlusSrcURLDownload {
    if (!self.originURLList || self.originURLList.count == 0) return nil;
    
    NSURL *bestURL = nil;
    
    for (NSString *url in self.originURLList) {
        if ([url containsString:@"watermark=0"] || 
            [url containsString:@"remove_watermark=1"] || 
            [url containsString:@"noWatermark=1"]) {
            bestURL = [NSURL URLWithString:url];
            break;
        }
    }
    
    if (!bestURL) {
        for (NSString *url in self.originURLList) {
            if ([url containsString:@"video_mp4"] || 
                [url hasSuffix:@".mp4"] || 
                [url hasSuffix:@".mov"] ||
                [url hasSuffix:@".m4v"] ||
                [url hasSuffix:@".avi"] ||
                [url hasSuffix:@".wmv"] ||
                [url hasSuffix:@".flv"] ||
                [url hasSuffix:@".mkv"] ||
                [url hasSuffix:@".webm"] ||
                [url containsString:@"/video/"] ||
                [url containsString:@"type=video"]) {
                bestURL = [NSURL URLWithString:url];
                break;
            }
            
            if ([url hasSuffix:@".jpeg"] || 
                [url hasSuffix:@".jpg"] ||
                [url hasSuffix:@".png"] ||
                [url hasSuffix:@".gif"] ||
                [url hasSuffix:@".webp"] ||
                [url hasSuffix:@".heic"] ||
                [url hasSuffix:@".tiff"] ||
                [url hasSuffix:@".bmp"] ||
                [url containsString:@"/image/"] ||
                [url containsString:@"type=image"]) {
                bestURL = [NSURL URLWithString:url];
                break;
            }
        }
    }
    
    if (!bestURL) {
        NSString *highestRes = nil;
        int highestValue = 0;
        
        for (NSString *url in self.originURLList) {
            NSArray *resMarkers = @[@"1080p", @"720p", @"4k", @"2k", @"uhd", @"hd", @"high", @"best"];
            for (NSString *marker in resMarkers) {
                if ([url.lowercaseString containsString:marker.lowercaseString]) {
                    int value = 0;
                    if ([marker isEqualToString:@"4k"] || [marker isEqualToString:@"uhd"]) value = 4;
                    else if ([marker isEqualToString:@"2k"]) value = 3;
                    else if ([marker isEqualToString:@"1080p"]) value = 2;
                    else if ([marker isEqualToString:@"720p"] || [marker isEqualToString:@"hd"]) value = 1;
                    else value = 0;
                    
                    if (value > highestValue) {
                        highestValue = value;
                        highestRes = url;
                    }
                    break;
                }
            }
        }
        
        if (highestRes) {
            bestURL = [NSURL URLWithString:highestRes];
        }
    }
    
    if (!bestURL && self.originURLList.count > 0) {
        bestURL = [NSURL URLWithString:self.originURLList.lastObject];
    }
    
    if (!bestURL && self.originURLList.count > 0) {
        bestURL = [NSURL URLWithString:self.originURLList.firstObject];
    }
    
    if (bestURL && bestURL.scheme && bestURL.host) {
        return bestURL;
    } else if (self.originURLList.count > 0) {
        return [NSURL URLWithString:self.originURLList.lastObject];
    }
    
    return nil;
}
%end

%hook URLModel
%new
- (NSURL *)getDYPlusSrcURLDownload {
    if (!self.originURLList || self.originURLList.count == 0) return nil;
    
    NSURL *bestURL = nil;
    
    for (NSString *url in self.originURLList) {
        if ([url containsString:@"watermark=0"] || 
            [url containsString:@"remove_watermark=1"] || 
            [url containsString:@"noWatermark=1"]) {
            bestURL = [NSURL URLWithString:url];
            break;
        }
    }
    
    if (!bestURL) {
        for (NSString *url in self.originURLList) {
            if ([url containsString:@"video_mp4"] || 
                [url hasSuffix:@".mp4"] || 
                [url hasSuffix:@".mov"] ||
                [url hasSuffix:@".m4v"] ||
                [url hasSuffix:@".avi"] ||
                [url hasSuffix:@".wmv"] ||
                [url hasSuffix:@".flv"] ||
                [url hasSuffix:@".mkv"] ||
                [url hasSuffix:@".webm"] ||
                [url containsString:@"/video/"] ||
                [url containsString:@"type=video"]) {
                bestURL = [NSURL URLWithString:url];
                break;
            }
            
            if ([url hasSuffix:@".jpeg"] || 
                [url hasSuffix:@".jpg"] ||
                [url hasSuffix:@".png"] ||
                [url hasSuffix:@".gif"] ||
                [url hasSuffix:@".webp"] ||
                [url hasSuffix:@".heic"] ||
                [url hasSuffix:@".tiff"] ||
                [url hasSuffix:@".bmp"] ||
                [url containsString:@"/image/"] ||
                [url containsString:@"type=image"]) {
                bestURL = [NSURL URLWithString:url];
                break;
            }
        }
    }
    
    if (!bestURL) {
        NSString *highestRes = nil;
        int highestValue = 0;
        
        for (NSString *url in self.originURLList) {
            NSArray *resMarkers = @[@"1080p", @"720p", @"4k", @"2k", @"uhd", @"hd", @"high", @"best"];
            for (NSString *marker in resMarkers) {
                if ([url.lowercaseString containsString:marker.lowercaseString]) {
                    int value = 0;
                    if ([marker isEqualToString:@"4k"] || [marker isEqualToString:@"uhd"]) value = 4;
                    else if ([marker isEqualToString:@"2k"]) value = 3;
                    else if ([marker isEqualToString:@"1080p"]) value = 2;
                    else if ([marker isEqualToString:@"720p"] || [marker isEqualToString:@"hd"]) value = 1;
                    else value = 0;
                    
                    if (value > highestValue) {
                        highestValue = value;
                        highestRes = url;
                    }
                    break;
                }
            }
        }
        
        if (highestRes) {
            bestURL = [NSURL URLWithString:highestRes];
        }
    }
    
    if (!bestURL && self.originURLList.count > 0) {
        bestURL = [NSURL URLWithString:self.originURLList.lastObject];
    }
    
    if (!bestURL && self.originURLList.count > 0) {
        bestURL = [NSURL URLWithString:self.originURLList.firstObject];
    }
    
    if (bestURL && bestURL.scheme && bestURL.host) {
        return bestURL;
    } else if (self.originURLList.count > 0) {
        return [NSURL URLWithString:self.originURLList.lastObject];
    }
    
    return nil;
}
%end

typedef NS_ENUM(NSInteger, DYPlusVideoQualityMode) {
    DYPlusVideoQualityModeNone = 0,
    DYPlusVideoQualityModeHighest,
    DYPlusVideoQualityModeOriginal,
    DYPlusVideoQualityMode1080p,
    DYPlusVideoQualityMode720p,
};

static DYPlusVideoQualityMode DYPlusPreferredVideoQualityMode(void) {
    if (DYPlusCachedBool(@"DYYYDefaultQualityOriginal")) return DYPlusVideoQualityModeOriginal;
    if (DYPlusCachedBool(@"DYYYDefaultQuality1080p")) return DYPlusVideoQualityMode1080p;
    if (DYPlusCachedBool(@"DYYYDefaultQuality720p")) return DYPlusVideoQualityMode720p;
    if (DYPlusCachedBool(@"DYYYEnableVideoHighestQuality") || DYPlusCachedBool(@"DYYYDefaultQualityBest")) {
        return DYPlusVideoQualityModeHighest;
    }
    return DYPlusVideoQualityModeNone;
}

static NSInteger DYPlusVideoBSBitrate(id model) {
    SEL selectors[] = { @selector(bitrate), @selector(videoBitrate), @selector(realBitrate) };
    for (size_t i = 0; i < sizeof(selectors) / sizeof(selectors[0]); i++) {
        if ([model respondsToSelector:selectors[i]]) {
            id val = ((id (*)(id, SEL))objc_msgSend)(model, selectors[i]);
            if ([val respondsToSelector:@selector(integerValue)]) {
                NSInteger b = [val integerValue];
                if (b > 0) return b;
            }
        }
    }
    return 0;
}

static NSInteger DYPlusVideoBSQualityType(id model) {
    if ([model respondsToSelector:@selector(qualityType)]) {
        id val = ((id (*)(id, SEL))objc_msgSend)(model, @selector(qualityType));
        if ([val respondsToSelector:@selector(integerValue)]) {
            return [val integerValue];
        }
    }
    return 0;
}

static NSString *DYPlusVideoBSGearText(id model) {
    NSString *gearName = @"";
    if ([model respondsToSelector:@selector(gearName)]) {
        id v = ((id (*)(id, SEL))objc_msgSend)(model, @selector(gearName));
        if ([v isKindOfClass:[NSString class]]) gearName = v;
    }
    NSString *vGearTag = @"";
    if ([model respondsToSelector:@selector(vGearTag)]) {
        id v = ((id (*)(id, SEL))objc_msgSend)(model, @selector(vGearTag));
        if ([v isKindOfClass:[NSString class]]) vGearTag = v;
    }
    return [[NSString stringWithFormat:@"%@ %@", gearName, vGearTag] lowercaseString];
}

static BOOL DYPlusVideoBSMatchesMode(id model, DYPlusVideoQualityMode mode) {
    NSString *gearText = DYPlusVideoBSGearText(model);
    NSInteger qType = DYPlusVideoBSQualityType(model);
    if (mode == DYPlusVideoQualityModeOriginal) {
        if ([gearText containsString:@"original"] ||
            [gearText containsString:@"source"] ||
            [gearText containsString:@"raw"] ||
            [gearText containsString:@"4k"] ||
            [gearText containsString:@"2160"] ||
            [gearText containsString:@"2k"] ||
            [gearText containsString:@"1440"] ||
            (qType > 0 && qType < 10)) {
            return YES;
        }
    } else if (mode == DYPlusVideoQualityMode1080p) {
        if ([gearText containsString:@"1080"] ||
            [gearText containsString:@"fhd"] ||
            (qType >= 10 && qType < 20)) {
            return YES;
        }
    } else if (mode == DYPlusVideoQualityMode720p) {
        if ([gearText containsString:@"720"] ||
            ([gearText containsString:@"hd"] && ![gearText containsString:@"fhd"] && ![gearText containsString:@"uhd"]) ||
            (qType >= 20 && qType < 30)) {
            return YES;
        }
    }

    if ([model respondsToSelector:@selector(playAddr)]) {
        id playAddr = ((id (*)(id, SEL))objc_msgSend)(model, @selector(playAddr));
        if ([playAddr respondsToSelector:@selector(originURLList)]) {
            id urls = ((id (*)(id, SEL))objc_msgSend)(playAddr, @selector(originURLList));
            if ([urls isKindOfClass:[NSArray class]]) {
                for (id item in (NSArray *)urls) {
                    if (![item isKindOfClass:[NSString class]]) continue;
                    NSString *lower = [(NSString *)item lowercaseString];
                    if (mode == DYPlusVideoQualityModeOriginal &&
                        ([lower containsString:@"original"] || [lower containsString:@"source"])) {
                        return YES;
                    } else if (mode == DYPlusVideoQualityMode1080p && [lower containsString:@"1080"]) {
                        return YES;
                    } else if (mode == DYPlusVideoQualityMode720p && [lower containsString:@"720"]) {
                        return YES;
                    }
                }
            }
        }
    }
    return NO;
}

static id DYPlusSelectPreferredBSModel(NSArray *models, DYPlusVideoQualityMode mode) {
    if (![models isKindOfClass:[NSArray class]] || models.count == 0 || mode == DYPlusVideoQualityModeNone) {
        return nil;
    }
    Class bsClass = NSClassFromString(@"AWEVideoBSModel");
    if (!bsClass) return nil;

    id overallHighest = nil;
    NSInteger overallHighestBitrate = -1;
    id matchedHighest = nil;
    NSInteger matchedHighestBitrate = -1;
    id fallback1080OrLower = nil;
    NSInteger fallback1080Bitrate = -1;
    id fallback720OrLower = nil;
    NSInteger fallback720Bitrate = -1;
    id overallLowest = nil;
    NSInteger overallLowestBitrate = NSIntegerMax;

    for (id model in models) {
        if (![model isKindOfClass:bsClass]) continue;
        NSInteger bitrate = DYPlusVideoBSBitrate(model);
        NSInteger qType = DYPlusVideoBSQualityType(model);

        if (!overallHighest || bitrate > overallHighestBitrate) {
            overallHighest = model;
            overallHighestBitrate = bitrate;
        }
        if (!overallLowest || bitrate < overallLowestBitrate) {
            overallLowest = model;
            overallLowestBitrate = bitrate;
        }
        if (mode != DYPlusVideoQualityModeHighest && DYPlusVideoBSMatchesMode(model, mode)) {
            if (!matchedHighest || bitrate > matchedHighestBitrate) {
                matchedHighest = model;
                matchedHighestBitrate = bitrate;
            }
        }
        if (qType >= 10 && (!fallback1080OrLower || bitrate > fallback1080Bitrate)) {
            fallback1080OrLower = model;
            fallback1080Bitrate = bitrate;
        }
        if (qType >= 20 && (!fallback720OrLower || bitrate > fallback720Bitrate)) {
            fallback720OrLower = model;
            fallback720Bitrate = bitrate;
        }
    }

    switch (mode) {
        case DYPlusVideoQualityModeHighest:
            return overallHighest;
        case DYPlusVideoQualityModeOriginal:
            return matchedHighest ?: overallHighest;
        case DYPlusVideoQualityMode1080p:
            return matchedHighest ?: (fallback1080OrLower ?: overallHighest);
        case DYPlusVideoQualityMode720p:
            return matchedHighest ?: (fallback720OrLower ?: overallLowest);
        case DYPlusVideoQualityModeNone:
        default:
            return nil;
    }
}

// 默认视频清晰度选择
%hook AWEVideoModel

- (AWEURLModel *)playURL {
    DYPlusVideoQualityMode mode = DYPlusPreferredVideoQualityMode();
    if (mode == DYPlusVideoQualityModeNone) {
        return %orig;
    }

    NSArray *bitrateModels = [self bitrateModels];
    id preferred = DYPlusSelectPreferredBSModel(bitrateModels, mode);
    if (preferred && [preferred respondsToSelector:@selector(playAddr)]) {
        id playAddr = ((id (*)(id, SEL))objc_msgSend)(preferred, @selector(playAddr));
        if (playAddr && [playAddr isKindOfClass:%c(AWEURLModel)]) {
            return playAddr;
        }
    }

    return %orig;
}

- (NSArray *)bitrateModels {
    NSArray *originalModels = %orig;
    if (![originalModels isKindOfClass:[NSArray class]] || originalModels.count <= 1) {
        return originalModels;
    }

    DYPlusVideoQualityMode mode = DYPlusPreferredVideoQualityMode();
    if (mode == DYPlusVideoQualityModeNone) {
        return originalModels;
    }

    id preferred = DYPlusSelectPreferredBSModel(originalModels, mode);
    if (preferred) {
        return @[ preferred ];
    }

    return originalModels;
}

%end


%ctor {
	// 仅在首次无清晰度配置时初始化默认清晰度选项
	NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
	if (![defaults objectForKey:@"DYYYDefaultQualityBest"] &&
	    ![defaults objectForKey:@"DYYYDefaultQualityOriginal"] &&
	    ![defaults objectForKey:@"DYYYDefaultQuality1080p"] &&
	    ![defaults objectForKey:@"DYYYDefaultQuality720p"]) {
		[defaults setBool:YES forKey:@"DYYYDefaultQualityBest"];
		[defaults setBool:NO forKey:@"DYYYDefaultQualityOriginal"];
		[defaults setBool:NO forKey:@"DYYYDefaultQuality1080p"];
		[defaults setBool:NO forKey:@"DYYYDefaultQuality720p"];
	}
	%init;
}
