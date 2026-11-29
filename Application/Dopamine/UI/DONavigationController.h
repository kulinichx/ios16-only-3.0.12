//
//  DONavigationController.h
//  Dopamine
//
//  Created by tomt000 on 04/01/2024.
//

#import <UIKit/UIKit.h>
#import "UIImage+Blur.h"
#import "DOMainViewController.h"
#import "Transition/DOModalTransitionScale.h"
#import "Transition/DOModalTransitionPush.h"

NS_ASSUME_NONNULL_BEGIN

// The full-screen wallpaper editor shares the home's rendering and luminance sampling.
FOUNDATION_EXPORT UIImage *DOCustomGlassNavigationCreateBlurredImage(UIImage *image, CGFloat blurIntensity);
FOUNDATION_EXPORT CGFloat DOCustomGlassWallpaperEffectiveLuminance(UIImage *image, UIImageView *imageView,
    UIView *viewport, CGFloat normalizedY);
FOUNDATION_EXPORT CGFloat DOCustomGlassNavigationScrimAlpha(CGFloat luminance, CGFloat hierarchyBias);

@interface DONavigationController : UINavigationController <UINavigationControllerDelegate>

// Main-thread, terminal cleanup before this controller's window is replaced
// or disconnected. A retired controller must never restart wallpaper playback.
- (void)customGlassPrepareForWindowReplacement;
- (void)customGlassPauseForJailbreak;

@end

NS_ASSUME_NONNULL_END
