//
//  DOUIManager.m
//  Dopamine
//
//  Created by tomt000 on 24/01/2024.
//

#import "DOUIManager.h"
#import "DOEnvironmentManager.h"
#import "DOThemeManager.h"
#import "DOTheme.h"
#import "NSString+Version.h"
#import <pthread.h>
#import <sys/utsname.h>

// 关闭远程版本检测；改为 YES 即可恢复原有检测与发布信息请求。
static const BOOL DOVersionUpdateCheckEnabled = NO;

// The report emits fixed tokens only, never the matching log itself.
static NSString *DODiagnosticStage(NSString *message)
{
    static NSDictionary<NSString *, NSString *> *stages;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSDictionary<NSString *, NSString *> *localized = @{
            @"Patchfinding": @"prepare-system-info",
            @"Building Phys R/W Primitive": @"prepare-runtime",
            @"Cleaning Up Exploits": @"runtime-cleanup",
            @"Elevating Privileges": @"initialize-privileges",
            @"Loading BaseBin TrustCache": @"load-base-components",
            @"Initializing Environment": @"initialize-environment",
            @"Hiding Jailbreak": @"configure-environment",
            @"Removing Jailbreak": @"remove-environment",
        };
        NSMutableDictionary<NSString *, NSString *> *map = [@{
            @"Updating BaseBin": @"update-base-components",
            @"Downloading Bootstrap": @"download-bootstrap",
            @"Extracting Bootstrap": @"extract-bootstrap",
            @"Finalizing Bootstrap": @"finalize-bootstrap",
            @"Updating Bundled Packages": @"update-bundled-packages",
            @"Updating Symlinks": @"update-environment-links",
        } mutableCopy];
        for (NSString *key in [localized.allKeys sortedArrayUsingSelector:@selector(compare:)])
            map[DOLocalizedString(key)] = localized[key];
        stages = [map copy];
    });
    return stages[message];
}

static NSString *DODiagnosticPublicField(id value, NSString *pattern)
{
    if (![value isKindOfClass:NSString.class] || ![value length] || [value length] > 40)
        return @"unknown";
    NSString *text = value;
    NSRange match = [text rangeOfString:pattern options:NSRegularExpressionSearch];
    return NSEqualRanges(match, NSMakeRange(0, text.length)) ? text : @"unknown";
}

@interface DOUIManager ()
@property (nonatomic, copy) NSString *diagnosticStatus;
@property (nonatomic, copy) NSString *diagnosticError;
@property (nonatomic, strong) NSMutableArray<NSString *> *diagnosticStages;
@end

@implementation DOUIManager

+ (instancetype)sharedInstance
{
    static DOUIManager *sharedInstance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        sharedInstance = [[DOUIManager alloc] init];
    });
    return sharedInstance;
}

- (id)init
{
    if (self = [super init]){
        _bootlogoPath = [NSHomeDirectory() stringByAppendingPathComponent:@"Documents/bootlogo.png"];
        _preferenceManager = [DOPreferenceManager sharedManager];
        _logRecord = [NSMutableArray new];
        _logLock = [NSLock new];
    }
    return self;
}

- (BOOL)isUpdateAvailable
{
    if (!DOVersionUpdateCheckEnabled) return NO;

    NSString *latestVersion = [self getLatestReleaseTag];
    NSString *currentVersion = [self getLaunchedReleaseTag];
    return [latestVersion numericalVersionRepresentation] > [currentVersion numericalVersionRepresentation];
}

- (NSArray *)getUpdatesInRange:(NSString *)start end:(NSString *)end
{
    NSArray *releases = [self getLatestReleases];
    if (releases.count == 0)
        return @[];

    long long startVersion = [start numericalVersionRepresentation];
    long long endVersion = [end numericalVersionRepresentation];
    NSMutableArray *updates = [NSMutableArray new];
    for (NSDictionary *release in releases) {
        NSString *version = release[@"tag_name"];
        NSNumber *prerelease = release[@"prerelease"];
        if ([prerelease boolValue]) {
            // Skip prereleases
            continue;
        }
        long long numericalVersion = [version numericalVersionRepresentation];
        if (numericalVersion > startVersion && numericalVersion <= endVersion) {
            [updates addObject:release];
        }
    }
    return updates;
}

- (NSArray *)getLatestReleases
{
    if (!DOVersionUpdateCheckEnabled) return @[];

    static dispatch_once_t onceToken;
    static NSArray *releases;
    dispatch_once(&onceToken, ^{
        NSURL *url = [NSURL URLWithString:@"https://api.github.com/repos/roothide/Dopamine-roothide/releases"];
        NSData *data = [NSData dataWithContentsOfURL:url];
        if (data) {
            NSError *error;
            releases = [NSJSONSerialization JSONObjectWithData:data options:kNilOptions error:&error];
            if (error)
            {
                onceToken = 0;
                releases = @[];
            }
        }
    });
    return releases;
}

- (BOOL)environmentUpdateAvailable
{
    if (![[DOEnvironmentManager sharedManager] jailbrokenVersion])
        return NO;

/********************************************** roothide specfic ***********************************/
    NSString *jailbrokenVersion = [[DOEnvironmentManager sharedManager] jailbrokenVersionRootHide];
/********************************************** roothide specfic ***********************************/
    NSString *launchedVersion = [self getLaunchedReleaseTag];
    
    return [launchedVersion numericalVersionRepresentation] > [jailbrokenVersion numericalVersionRepresentation];
}

- (bool)launchedReleaseNeedsManualUpdate
{
    NSString *launchedTag = [self getLaunchedReleaseTag];
    NSDictionary *launchedVersion;
    for (NSDictionary *release in [self getLatestReleases]) {
        if ([release[@"tag_name"] isEqualToString:launchedTag]) {
            launchedVersion = release;
            break;
        }
    }
    if (!launchedVersion)
        return false;
    return [launchedVersion[@"body"] containsString:@"*Manual Updates*"];
}

- (NSString*)getLatestReleaseTag
{
    NSArray *releases = [self getLatestReleases];
    for (NSDictionary *release in releases) {
        NSNumber *prerelease = release[@"prerelease"];
        if ([prerelease boolValue]) {
            continue;
        }
        return release[@"tag_name"];
    }
    return nil;
}

- (NSString*)getLaunchedReleaseTag
{
/******************************************************** roothide specfic *******************************************************/
    return [[[[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleShortVersionString"] componentsSeparatedByString:@"-"] lastObject];
/*********************************************************************************************************************************/
}

- (NSArray*)availablePackageManagers
{
    NSString *path = [[NSBundle mainBundle] pathForResource:@"PkgManagers" ofType:@"plist"];
    return [NSArray arrayWithContentsOfFile:path];
}

- (NSArray*)enabledPackageManagerKeys
{
    NSArray *enabledPkgManagers = [_preferenceManager preferenceValueForKey:@"enabledPkgManagers"] ?: @[];
    NSMutableArray *enabledKeys = [NSMutableArray new];
    NSArray *availablePkgManagers = [self availablePackageManagers];

    [availablePkgManagers enumerateObjectsUsingBlock:^(id  _Nonnull obj, NSUInteger idx, BOOL * _Nonnull stop) {
        NSString *key = obj[@"Key"];
        if ([enabledPkgManagers containsObject:key]) {
            [enabledKeys addObject:key];
        }
    }];

    return enabledKeys;
}

- (NSArray*)enabledPackageManagers
{
    NSMutableArray *enabledPkgManagers = [NSMutableArray new];
    NSArray *enabledKeys = [self enabledPackageManagerKeys];

    [[self availablePackageManagers] enumerateObjectsUsingBlock:^(id  _Nonnull obj, NSUInteger idx, BOOL * _Nonnull stop) {
        NSString *key = obj[@"Key"];
        if ([enabledKeys containsObject:key]) {
            [enabledPkgManagers addObject:obj];
        }
    }];

    return enabledPkgManagers;
}

- (void)resetPackageManagers
{
    [_preferenceManager removePreferenceValueForKey:@"enabledPkgManagers"];
}

- (void)resetSettings
{
    [_preferenceManager removePreferenceValueForKey:@"verboseLogsEnabled"];
    [_preferenceManager removePreferenceValueForKey:@"tweakInjectionEnabled"];
    [self resetPackageManagers];
}

- (void)setPackageManager:(NSString*)key enabled:(BOOL)enabled
{
    NSMutableArray *pkgManagers = [self enabledPackageManagerKeys].mutableCopy;
    
    if (enabled && ![pkgManagers containsObject:key]) {
        [pkgManagers addObject:key];
    }
    else if (!enabled && [pkgManagers containsObject:key]) {
        [pkgManagers removeObject:key];
    }

    [_preferenceManager setPreferenceValue:pkgManagers forKey:@"enabledPkgManagers"];
}

- (BOOL)isDebug
{
    NSNumber *debug = [_preferenceManager preferenceValueForKey:@"verboseLogsEnabled"];
    return debug == nil ? NO : [debug boolValue];
}

- (BOOL)enableTweaks
{
    NSNumber *tweaks = [_preferenceManager preferenceValueForKey:@"tweakInjectionEnabled"];
    return tweaks == nil ? YES : [tweaks boolValue];
}

- (void)sendLog:(NSString*)log debug:(BOOL)debug update:(BOOL)update
{
    if (!self.logView || !log)
        return;

    [_logLock lock];

    [self.logRecord addObject:log];
    if (!debug && !update && self.diagnosticStages && [self.diagnosticStatus isEqualToString:@"running"]) {
        NSString *stage = DODiagnosticStage(log);
        if (stage && ![self.diagnosticStages.lastObject isEqualToString:stage]) {
            if (self.diagnosticStages.count == 12)
                [self.diagnosticStages removeObjectAtIndex:0];
            [self.diagnosticStages addObject:stage];
        }
    }

    BOOL isDebug = self.logView.class == DODebugLogView.class;
    if (debug && !isDebug) {
        [_logLock unlock];
        return;
    }
        
    
    if (update) {
        if ([self.logView respondsToSelector:@selector(updateLog:)]) {
            [self.logView updateLog:log];
        }
    }
    else {
        [self.logView showLog:log];
    }
    [_logLock unlock];
}

- (void)sendLog:(NSString*)log debug:(BOOL)debug
{
    [self sendLog:log debug:debug update:NO];
}

- (void)shareLogRecordFromView:(UIView *)sourceView
{
    if (self.logRecord.count == 0)
        return;

    NSString *log = [self.logRecord componentsJoinedByString:@"\n"];
    UIActivityViewController *activityViewController = [[UIActivityViewController alloc] initWithActivityItems:@[log] applicationActivities:nil];
    activityViewController.popoverPresentationController.sourceView = sourceView;
    activityViewController.popoverPresentationController.sourceRect = sourceView.bounds;
    [[UIApplication sharedApplication].keyWindow.rootViewController presentViewController:activityViewController animated:YES completion:nil];
}

- (void)beginDiagnosticAttempt
{
    [_logLock lock];
    self.diagnosticStages = [NSMutableArray array];
    self.diagnosticStatus = @"running";
    self.diagnosticError = nil;
    [_logLock unlock];
}

- (void)finishDiagnosticAttemptWithError:(NSError *)error didRemove:(BOOL)didRemove
{
    [_logLock lock];
    self.diagnosticStatus = error ? @"failed" : (didRemove ? @"removed" : @"ready-for-userspace-reboot");
    self.diagnosticError = nil;
    if (error) {
        NSString *category = nil;
        if ([error.domain isEqualToString:@"JBErrorDomain"])
            category = @"jailbreak";
        else if ([error.domain isEqualToString:@"BootstrapErrorDomain"])
            category = @"bootstrap";
        else if ([error.domain isEqualToString:@"RootHide"])
            category = @"roothide";
        else if ([error.domain isEqualToString:NSPOSIXErrorDomain])
            category = @"posix";
        else if ([error.domain isEqualToString:NSURLErrorDomain])
            category = @"network";
        self.diagnosticError = category && error.code >= -65535 && error.code <= 65535
            ? [NSString stringWithFormat:@"%@ / %ld", category, (long)error.code] : @"other / omitted";
    }
    [_logLock unlock];
}

- (NSString *)diagnosticSummary
{
    [_logLock lock];
    NSString *status = self.diagnosticStatus ?: @"not-recorded-in-this-session";
    NSString *error = self.diagnosticError ?: @"none-recorded";
    NSArray<NSString *> *stages = [self.diagnosticStages copy];
    [_logLock unlock];

    NSOperatingSystemVersion ios = NSProcessInfo.processInfo.operatingSystemVersion;
    struct utsname info;
    NSString *model = uname(&info) == 0 ? [NSString stringWithUTF8String:info.machine] : nil;
    DOEnvironmentManager *environment = [DOEnvironmentManager sharedManager];
    NSBundle *bundle = NSBundle.mainBundle;
    return [NSString stringWithFormat:
        @"Dopamine RootHide Diagnostic (v1)\niOS: %ld.%ld.%ld\nDevice model: %@\nApp version: %@\nApp build: %@\nSource revision: %@\nLast operation (this session): %@\nRecent stages: %@\nError category/code: %@",
        (long)ios.majorVersion, (long)ios.minorVersion, (long)ios.patchVersion,
        DODiagnosticPublicField(model, @"(?:iPhone|iPad|iPod)[0-9]{1,3},[0-9]{1,3}"),
        DODiagnosticPublicField([bundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"], @"[0-9]{1,5}(?:\\.[0-9]{1,5}){0,3}"),
        DODiagnosticPublicField([bundle objectForInfoDictionaryKey:@"CFBundleVersion"], @"[0-9]{1,5}(?:\\.[0-9]{1,5}){0,3}"),
        DODiagnosticPublicField(environment.nightlyHash, @"[A-Fa-f0-9]{7,40}"), status,
        stages.count ? [stages componentsJoinedByString:@" → "] : @"none-recorded", error];
}

- (void)presentDiagnosticPreviewFromController:(UIViewController *)controller
{
    if (controller.presentedViewController || !controller.viewIfLoaded.window)
        return;
    NSString *summary = [self diagnosticSummary];
    UIViewController *preview = [[UIViewController alloc] init];
    preview.title = DOLocalizedString(@"Diagnostic_Title");
    preview.view.backgroundColor = UIColor.systemBackgroundColor;

    UILabel *notice = [[UILabel alloc] init];
    notice.text = DOLocalizedString(@"Diagnostic_PreviewNotice");
    notice.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    notice.adjustsFontForContentSizeCategory = YES;
    notice.textColor = UIColor.secondaryLabelColor;
    notice.numberOfLines = 0;

    UITextView *text = [[UITextView alloc] init];
    text.text = summary;
    text.editable = NO;
    text.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    text.adjustsFontForContentSizeCategory = YES;
    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[notice, text]];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 8.0;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [preview.view addSubview:stack];
    UILayoutGuide *safe = preview.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [stack.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:16.0],
        [stack.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-16.0],
        [stack.topAnchor constraintEqualToAnchor:safe.topAnchor constant:12.0],
        [stack.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-8.0],
    ]];

    __weak UIViewController *weakPreview = preview;
    UIButtonConfiguration *closeConfiguration = [UIButtonConfiguration plainButtonConfiguration];
    closeConfiguration.title = DOLocalizedString(@"Button_Close");
    UIButton *close = [UIButton buttonWithConfiguration:closeConfiguration primaryAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
        [weakPreview dismissViewControllerAnimated:YES completion:nil];
    }]];
    UIButtonConfiguration *shareConfiguration = [UIButtonConfiguration plainButtonConfiguration];
    shareConfiguration.image = [UIImage systemImageNamed:@"square.and.arrow.up"];
    UIButton *share = [UIButton buttonWithConfiguration:shareConfiguration primaryAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
        UIViewController *presenter = weakPreview;
        if (!presenter || presenter.presentedViewController)
            return;
        UIActivityViewController *activity = [[UIActivityViewController alloc] initWithActivityItems:@[summary] applicationActivities:nil];
        UIView *anchor = presenter.navigationItem.rightBarButtonItem.customView;
        activity.popoverPresentationController.sourceView = anchor;
        activity.popoverPresentationController.sourceRect = anchor.bounds;
        [presenter presentViewController:activity animated:YES completion:nil];
    }]];
    share.accessibilityLabel = DOLocalizedString(@"Button_Share");
    preview.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithCustomView:close];
    preview.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithCustomView:share];

    // Retain the failure screen and let the user return after sharing.
    UINavigationController *modal = [[UINavigationController alloc] initWithRootViewController:preview];
    modal.modalPresentationStyle = UIModalPresentationOverFullScreen;
    [controller presentViewController:modal animated:YES completion:nil];
}

- (void)completeJailbreak
{
    if (!self.logView)
        return;

    [self.logView didComplete];
}

- (void)observeFileDescriptor:(int)fd withCallback:(void (^)(char *line))callbackBlock
{
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        int stdout_pipe[2];
        int stdout_orig[2];
        if (pipe(stdout_pipe) != 0 || pipe(stdout_orig) != 0) {
            return;
        }

        dup2(fd, stdout_orig[1]);
        close(stdout_orig[0]);
        
        dup2(stdout_pipe[1], fd);
        close(stdout_pipe[1]);
        
        char cur = 0;
        char line[1024];
        int line_index = 0;
        ssize_t bytes_read;

        while ((bytes_read = read(stdout_pipe[0], &cur, sizeof(cur))) > 0) {
            @autoreleasepool {
                write(stdout_orig[1], &cur, bytes_read);

                if (cur == '\n') {
                    line[line_index] = '\0';
                    callbackBlock(line);
                    line_index = 0;
                } else {
                    if (line_index < sizeof(line) - 1) {
                        line[line_index++] = cur;
                    }
                }
            }
        }
        close(stdout_pipe[0]);
    });
}

- (void)startLogCapture
{
    [self observeFileDescriptor:STDOUT_FILENO withCallback:^(char *line) {
        NSString *str = [NSString stringWithUTF8String:line];
        [self sendLog:str debug:YES];
    }];
    
    [self observeFileDescriptor:STDERR_FILENO withCallback:^(char *line) {
        NSString *str = [NSString stringWithUTF8String:line];
        [self sendLog:str debug:YES];
    }];
}

- (NSString *)localizedStringForKey:(NSString*)key
{
    static NSBundle *regionalChineseBundle;
    static NSBundle *traditionalChineseBundle;
    static dispatch_once_t localizationOnce;
    dispatch_once(&localizationOnce, ^{
        NSBundle *mainBundle = NSBundle.mainBundle;
        NSString *locale = mainBundle.preferredLocalizations.firstObject;
        if ([locale isEqualToString:@"zh-TW"] || [locale isEqualToString:@"zh-HK"]) {
            NSString *regionalPath = [mainBundle pathForResource:locale ofType:@"lproj"];
            NSString *traditionalPath = [mainBundle pathForResource:@"zh-Hant" ofType:@"lproj"];
            if (regionalPath) regionalChineseBundle = [NSBundle bundleWithPath:regionalPath];
            if (traditionalPath) traditionalChineseBundle = [NSBundle bundleWithPath:traditionalPath];
        }
    });

    NSString *candidate = regionalChineseBundle ?
        [regionalChineseBundle localizedStringForKey:key value:key table:nil] : NSLocalizedString(key, nil);
    if ([candidate isEqualToString:key] && traditionalChineseBundle)
        candidate = [traditionalChineseBundle localizedStringForKey:key value:key table:nil];
    if ([candidate isEqualToString:key]) {
        if (!_fallbackLocalizations) {
            _fallbackLocalizations = [NSDictionary dictionaryWithContentsOfFile:[[NSBundle mainBundle].bundlePath stringByAppendingPathComponent:@"en.lproj/Localizable.strings"]];
        }
        candidate = _fallbackLocalizations[key];
        if (!candidate) candidate = key;
    }
    return candidate;
}

- (UIImage *)renderBootLogo
{
    return [[[DOThemeManager sharedInstance] enabledTheme] generateBootLogo];
}

@end


NSString *DOLocalizedString(NSString *key)
{
    return [[DOUIManager sharedInstance] localizedStringForKey:key];
}
