//
//  DOLogCrashViewController.m
//  Dopamine
//
//  Created by tomt000 on 14/02/2024.
//

#import "DOLogCrashViewController.h"
#import "DOPSListController.h"
#import "DOPSListItemsController.h"
#import "DOActionMenuButton.h"
#import "DOGlobalAppearance.h"
#import "DOUIManager.h"

@interface DOLogCrashViewController ()

@property (nonatomic, retain) NSString *title;

@end

@implementation DOLogCrashViewController

- (id)initWithTitle:(NSString*)title
{
    if (self = [super init])
    {
        self.title = title;
    }
    return self;
}

- (void)viewDidLoad
{
    [super viewDidLoad];
    [DOPSListController setupViewControllerStyle:self];

    UIView *header = [DOPSListItemsController makeHeader:DOLocalizedString(@"Log_Error") withTarget:self];
    header.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:header];

    [NSLayoutConstraint activateConstraints:@[
        [header.topAnchor constraintEqualToAnchor:self.view.topAnchor constant:5],
        [header.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [header.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [header.heightAnchor constraintEqualToConstant:70]
    ]];

    __weak typeof(self) weakSelf = self;
    UIButton *diagnosticButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [diagnosticButton addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
        [[DOUIManager sharedInstance] presentDiagnosticPreviewFromController:weakSelf];
    }] forControlEvents:UIControlEventTouchUpInside];
    [diagnosticButton setTitle:DOLocalizedString(@"Diagnostic_Title") forState:UIControlStateNormal];

    __block __weak DOActionMenuButton *rawShareButton;
    UIAction *shareAction = [UIAction actionWithTitle:DOLocalizedString(@"Diagnostic_ShareRaw") image:[UIImage systemImageNamed:@"square.and.arrow.up" withConfiguration:[DOGlobalAppearance smallIconImageConfiguration]] identifier:@"share" handler:^(__kindof UIAction * _Nonnull action) {
        UIView *sourceView = rawShareButton;
        if (sourceView)
            [[DOUIManager sharedInstance] shareLogRecordFromView:sourceView];
    }];
    DOActionMenuButton *shareButton = [DOActionMenuButton buttonWithAction:shareAction chevron:NO];
    rawShareButton = shareButton;

    UIStackView *shareActions = [[UIStackView alloc] initWithArrangedSubviews:@[diagnosticButton, shareButton]];
    shareActions.axis = UILayoutConstraintAxisVertical;
    shareActions.alignment = UIStackViewAlignmentCenter;
    shareActions.spacing = 4.0;
    shareActions.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:shareActions];

    [NSLayoutConstraint activateConstraints:@[
        [shareActions.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [shareActions.leadingAnchor constraintGreaterThanOrEqualToAnchor:self.view.safeAreaLayoutGuide.leadingAnchor constant:12],
        [diagnosticButton.heightAnchor constraintGreaterThanOrEqualToConstant:44],
        [shareButton.heightAnchor constraintEqualToConstant:30],
        [shareActions.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor constant:-8]
    ]];

    {
        _logView = [UITextView textViewUsingTextLayoutManager:false];
    }
    _logView.translatesAutoresizingMaskIntoConstraints = NO;

    [self.view addSubview:_logView];

    [NSLayoutConstraint activateConstraints:@[
        [_logView.topAnchor constraintEqualToAnchor:header.bottomAnchor constant:-12],
        [_logView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:20],
        [_logView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-20],
        [_logView.bottomAnchor constraintEqualToAnchor:shareActions.topAnchor constant:-10]
    ]];

    NSArray *reverseLog = [[[DOUIManager sharedInstance] logRecord] reverseObjectEnumerator].allObjects;
    _logView.text = [reverseLog componentsJoinedByString:@"\n"];
    _logView.editable = NO;
    _logView.font = [UIFont systemFontOfSize:14];
    _logView.textColor = [UIColor whiteColor];
    _logView.backgroundColor = [UIColor clearColor];
}

- (void)viewWillDisappear:(BOOL)animated
{
    [super viewWillDisappear:animated];
    // A diagnostic preview or share sheet is not a request to leave this screen.
    if (!self.isMovingFromParentViewController && !self.isBeingDismissed && !self.navigationController.isBeingDismissed)
        return;
    [[UIApplication sharedApplication] performSelector:@selector(suspend)];
    [NSThread sleepForTimeInterval:0.3];
    exit(0);
}

- (void)dismiss
{
    [self.navigationController popViewControllerAnimated:YES];
}

@end
