//
//  DOMainViewController.h
//  Dopamine
//
//  Created by tomt000 on 08/01/2024.
//

#import <UIKit/UIKit.h>
#import "DOActionMenuDelegate.h"
#import "DOHeaderView.h"
#import "DOGlobalAppearance.h"
#import "DOActionMenuView.h"
#import "DOCreditsViewController.h"
#import "DOSettingsController.h"
#import "DOJailbreakButton.h"

NS_ASSUME_NONNULL_BEGIN

@interface DOMainViewController : UIViewController <DOActionMenuDelegate>

// Shares the real home layout without starting observers, timers or update checks.
- (instancetype)initForWallpaperPreview;

// Visible panels in return-animation order, excluding the avatar and profile.
- (NSArray<UIView *> *)glassReturnPanels;
// The profile text and, only when visible, the avatar; these never spring.
- (NSArray<UIView *> *)glassReturnProfileViews;

@end

NS_ASSUME_NONNULL_END
