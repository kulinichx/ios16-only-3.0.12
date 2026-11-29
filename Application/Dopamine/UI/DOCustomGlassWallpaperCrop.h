#pragma once
#include <math.h>

static const double DOCustomGlassWallpaperHorizontalOverscan = 48.0;
static const double DOCustomGlassWallpaperVerticalOverscan = 140.0;
static const double DOCustomGlassWallpaperMaximumZoom = 4.0;

typedef struct { double zoom, x, y; } DOCustomGlassWallpaperCrop;
typedef struct { double x, y, width, height; } DOCustomGlassWallpaperRect;

static inline double DOCustomGlassWallpaperClamp(double value, double low, double high, double fallback)
{
    return isfinite(value) ? fmin(high, fmax(low, value)) : fallback;
}

static inline DOCustomGlassWallpaperCrop DOCustomGlassWallpaperNormalize(DOCustomGlassWallpaperCrop crop)
{
    return (DOCustomGlassWallpaperCrop){
        DOCustomGlassWallpaperClamp(crop.zoom, 1, DOCustomGlassWallpaperMaximumZoom, 1),
        DOCustomGlassWallpaperClamp(crop.x, -1, 1, 0),
        DOCustomGlassWallpaperClamp(crop.y, -1, 1, 0),
    };
}

// Frame in viewport coordinates. The offsets are fractions of the available
// travel on each axis, so a saved composition still covers the frame on rotate.
static inline DOCustomGlassWallpaperRect DOCustomGlassWallpaperFrame(double width, double height,
    double imageWidth, double imageHeight, DOCustomGlassWallpaperCrop crop)
{
    if (!(width > 0 && height > 0 && imageWidth > 0 && imageHeight > 0))
        return (DOCustomGlassWallpaperRect){0};
    crop = DOCustomGlassWallpaperNormalize(crop);
    double fullWidth = width + 2 * DOCustomGlassWallpaperHorizontalOverscan;
    double fullHeight = height + 2 * DOCustomGlassWallpaperVerticalOverscan;
    double scale = fmax(fullWidth / imageWidth, fullHeight / imageHeight) * crop.zoom;
    double drawnWidth = imageWidth * scale;
    double drawnHeight = imageHeight * scale;
    return (DOCustomGlassWallpaperRect){
        (width - drawnWidth) / 2 + crop.x * fmax(0, drawnWidth - fullWidth) / 2,
        (height - drawnHeight) / 2 + crop.y * fmax(0, drawnHeight - fullHeight) / 2,
        drawnWidth, drawnHeight,
    };
}

// Pan is the scale == 1 case. For a pinch, keep the source point under
// the old centroid at the new centroid unless a coverage boundary intervenes.
static inline DOCustomGlassWallpaperCrop DOCustomGlassWallpaperMove(double width, double height,
    double imageWidth, double imageHeight, DOCustomGlassWallpaperCrop crop,
    double oldX, double oldY, double newX, double newY, double scale)
{
    crop = DOCustomGlassWallpaperNormalize(crop);
    DOCustomGlassWallpaperRect old = DOCustomGlassWallpaperFrame(width, height, imageWidth, imageHeight, crop);
    if (old.width <= 0 || old.height <= 0)
        return crop;
    double zoom = DOCustomGlassWallpaperClamp(crop.zoom * scale, 1, DOCustomGlassWallpaperMaximumZoom, crop.zoom);
    DOCustomGlassWallpaperRect centered = DOCustomGlassWallpaperFrame(width, height, imageWidth, imageHeight,
        (DOCustomGlassWallpaperCrop){zoom, 0, 0});
    double travelX = (centered.width - width) / 2 - DOCustomGlassWallpaperHorizontalOverscan;
    double travelY = (centered.height - height) / 2 - DOCustomGlassWallpaperVerticalOverscan;
    // Retain an axis that has no travel in this orientation for later rotation.
    double x = travelX > 0.0001 ? (newX - (oldX - old.x) * centered.width / old.width - centered.x) / travelX : crop.x;
    double y = travelY > 0.0001 ? (newY - (oldY - old.y) * centered.height / old.height - centered.y) / travelY : crop.y;
    return DOCustomGlassWallpaperNormalize((DOCustomGlassWallpaperCrop){zoom, x, y});
}

#ifdef __OBJC__
#import "DOCustomGlassMediaStore.h"

static NSString * const DOCustomGlassWallpaperCropKey = @"DOCustomGlassTheme.WallpaperCrop";
static NSString * const DOCustomGlassWallpaperPhotoAssetKey = @"DOCustomGlassTheme.WallpaperPhotoAsset";

// PhotoKit local identifiers include a library suffix. Photos routing expects
// only the UUID, never the complete identifier or the wallpaper file name.
static inline NSString *DOCustomGlassWallpaperPhotoUUID(NSString *identifier)
{
    if (![identifier isKindOfClass:NSString.class]) return nil;
    NSString *component = [identifier componentsSeparatedByString:@"/"].firstObject;
    return [[NSUUID alloc] initWithUUIDString:component].UUIDString;
}

static inline NSString *DOCustomGlassWallpaperStaticFilename(void)
{
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    if ([defaults stringForKey:DOCustomGlassMediaStoreWallpaperVideoFilenameKey].length)
        return nil;
    NSString *filename = [defaults stringForKey:DOCustomGlassMediaStoreWallpaperFilenameKey];
    return DOCustomGlassMediaStoreIsSafeFilename(filename) ? filename : nil;
}

static inline DOCustomGlassWallpaperCrop DOCustomGlassWallpaperReadCrop(NSString *filename)
{
    NSDictionary *entry = [NSUserDefaults.standardUserDefaults dictionaryForKey:DOCustomGlassWallpaperCropKey];
    if (filename.length && [filename isEqual:entry[@"filename"]] &&
        [entry[@"zoom"] isKindOfClass:NSNumber.class] && [entry[@"x"] isKindOfClass:NSNumber.class] &&
        [entry[@"y"] isKindOfClass:NSNumber.class]) {
        return DOCustomGlassWallpaperNormalize((DOCustomGlassWallpaperCrop){
            [entry[@"zoom"] doubleValue], [entry[@"x"] doubleValue], [entry[@"y"] doubleValue],
        });
    }
    return (DOCustomGlassWallpaperCrop){1, 0, 0};
}

static inline NSString *DOCustomGlassWallpaperReadPhotoAsset(NSString *filename)
{
    NSDictionary *entry = [NSUserDefaults.standardUserDefaults dictionaryForKey:DOCustomGlassWallpaperPhotoAssetKey];
    if (filename.length && [filename isEqualToString:DOCustomGlassWallpaperStaticFilename()] &&
        [filename isEqual:entry[@"filename"]] && DOCustomGlassWallpaperPhotoUUID(entry[@"assetIdentifier"]))
        return entry[@"assetIdentifier"];
    return nil;
}

static inline NSDictionary *DOCustomGlassWallpaperCropEntry(NSString *filename, DOCustomGlassWallpaperCrop crop)
{
    crop = DOCustomGlassWallpaperNormalize(crop);
    return @{@"filename": filename, @"zoom": @(crop.zoom), @"x": @(crop.x), @"y": @(crop.y)};
}

static inline BOOL DOCustomGlassWallpaperSaveNewPhotoWithAsset(UIImage *image, DOCustomGlassWallpaperCrop crop,
                                                              NSProgress *request, NSString *assetIdentifier)
{
    if (!request || request.cancelled)
        return NO;
    NSString *filename = DOCustomGlassMediaStoreStageImage(image, @"wallpaper", NULL);
    if (!filename)
        return NO;
    // Publish the new file and its framing together; a failed commit leaves
    // the old wallpaper (including a possible video) and its crop untouched.
    NSDictionary *changes = @{
        DOCustomGlassMediaStoreWallpaperFilenameKey: filename,
        DOCustomGlassMediaStoreWallpaperVideoFilenameKey: NSNull.null,
        DOCustomGlassWallpaperCropKey: DOCustomGlassWallpaperCropEntry(filename, crop),
        DOCustomGlassWallpaperPhotoAssetKey: DOCustomGlassWallpaperPhotoUUID(assetIdentifier)
            ? @{@"filename": filename, @"assetIdentifier": assetIdentifier} : (id)NSNull.null,
    };
    if (!DOCustomGlassMediaStoreCommit(changes, request)) {
        DOCustomGlassMediaStoreRemoveFile(filename);
        return NO;
    }
    return YES;
}

static inline BOOL DOCustomGlassWallpaperSaveNewPhoto(UIImage *image, DOCustomGlassWallpaperCrop crop,
                                                     NSProgress *request)
{
    return DOCustomGlassWallpaperSaveNewPhotoWithAsset(image, crop, request, nil);
}

static inline BOOL DOCustomGlassWallpaperWriteCrop(NSString *filename, DOCustomGlassWallpaperCrop crop)
{
    @synchronized(NSUserDefaults.class) {
        // Never apply an old editor session to a wallpaper replaced during import.
        if (!filename.length || ![filename isEqualToString:DOCustomGlassWallpaperStaticFilename()])
            return NO;
        return DOCustomGlassThemeSyncCommitChanges(@{
            DOCustomGlassWallpaperCropKey: DOCustomGlassWallpaperCropEntry(filename, crop),
        });
    }
}
#endif
