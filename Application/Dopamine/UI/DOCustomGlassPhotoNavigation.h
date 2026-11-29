#pragma once
#import <Photos/Photos.h>
#import <dlfcn.h>
#import "DOCustomGlassWallpaperCrop.h"

static inline BOOL DOCustomGlassPhotoCanLocate(NSString *identifier)
{
    if (!DOCustomGlassWallpaperPhotoUUID(identifier)) return NO;
    PHAuthorizationStatus status = [PHPhotoLibrary authorizationStatusForAccessLevel:PHAccessLevelReadWrite];
    // Do not prompt for broader library access just to build the menu. Limited
    // access cannot establish that an unlisted original has actually been deleted.
    if (status == PHAuthorizationStatusAuthorized)
        return [PHAsset fetchAssetsWithLocalIdentifiers:@[identifier] options:nil].count > 0;
    return YES;
}

// Matches iOS 16.5 PhotosUIPrivate's
// -[PUWallpaperPosterEditorController _showPhotoInLibrary]. Resolve private
// entry points defensively; never fall back to merely opening the Photos app.
static inline BOOL DOCustomGlassPhotoNavigationFail(NSInteger code, NSError **error)
{
    if (error) *error = [NSError errorWithDomain:@"PhotoNavigation" code:code userInfo:nil];
    return NO;
}

static inline BOOL DOCustomGlassPhotoOpenOriginalWithError(NSString *identifier, NSError **outError)
{
    if (outError) *outError = nil;
    if (!DOCustomGlassPhotoCanLocate(identifier)) return DOCustomGlassPhotoNavigationFail(1, outError);
    NSString *uuid = DOCustomGlassWallpaperPhotoUUID(identifier);
    static void *services;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        services = dlopen("/System/Library/PrivateFrameworks/FrontBoardServices.framework/FrontBoardServices", RTLD_LAZY);
        if (!NSClassFromString(@"LSApplicationWorkspace"))
            dlopen("/System/Library/Frameworks/MobileCoreServices.framework/MobileCoreServices", RTLD_LAZY);
    });
    if (!services) return DOCustomGlassPhotoNavigationFail(2, outError);
    NSString * __unsafe_unretained *unlock = (NSString * __unsafe_unretained *)dlsym(services, "FBSOpenApplicationOptionKeyUnlockDevice");
    NSString * __unsafe_unretained *prompt = (NSString * __unsafe_unretained *)dlsym(services, "FBSOpenApplicationOptionKeyPromptUnlockDevice");
    Class workspaceClass = NSClassFromString(@"LSApplicationWorkspace");
    SEL factory = NSSelectorFromString(@"defaultWorkspace");
    SEL open = NSSelectorFromString(@"openSensitiveURL:withOptions:error:");
    if (!unlock || !*unlock || !prompt || !*prompt) return DOCustomGlassPhotoNavigationFail(3, outError);
    if (![workspaceClass respondsToSelector:factory]) return DOCustomGlassPhotoNavigationFail(4, outError);
    id workspace = ((id (*)(id, SEL))[workspaceClass methodForSelector:factory])(workspaceClass, factory);
    if (![workspace respondsToSelector:open]) return DOCustomGlassPhotoNavigationFail(5, outError);
    NSURL *url = [NSURL URLWithString:[NSString stringWithFormat:
        @"photos://contentmode?id=photos&assetuuid=%@&oneUp=1", uuid]];
    NSError *error = nil;
    BOOL opened = ((BOOL (*)(id, SEL, NSURL *, NSDictionary *, NSError **))[workspace methodForSelector:open])(
        workspace, open, url, @{*unlock: @YES, *prompt: @YES}, &error);
    // A successful launch is not proof of asset navigation; that needs device QA.
    if (!opened) {
        // Do not expose userInfo: it may contain the private asset URL.
        if (outError) *outError = error
            ? [NSError errorWithDomain:error.domain code:error.code userInfo:nil]
            : [NSError errorWithDomain:@"PhotoNavigation" code:6 userInfo:nil];
        NSLog(@"[CustomGlass][Photos] Open failed (%@, %ld)", error.domain, (long)error.code);
    }
    return opened;
}

static inline BOOL DOCustomGlassPhotoOpenOriginal(NSString *identifier)
{
    return DOCustomGlassPhotoOpenOriginalWithError(identifier, NULL);
}
