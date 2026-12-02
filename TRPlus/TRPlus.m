#import <UIKit/UIKit.h>
#import <objc/runtime.h>

@interface TSLocalizationManager : NSObject
+ (instancetype)sharedInstance;
- (NSString *)localizedStringForKey:(NSString *)key;
@end

@interface TSPresentationDelegate : NSObject
+ (UIAlertController *)activityController;
+ (void)setActivityController:(UIAlertController *)controller;
+ (void)stopActivityWithCompletion:(void (^)(void))completion;
+ (void)presentViewController:(UIViewController *)viewControllerToPresent animated:(BOOL)flag completion:(void (^)(void))completion;
@end

@interface TSInstallationController : NSObject
+ (void)handleAppInstallFromRemoteURL:(NSURL *)remoteURL completion:(void (^)(BOOL, NSError *))completion;
+ (void)handleAppInstallFromFile:(NSString *)path forceInstall:(BOOL)force completion:(void (^)(BOOL, NSError *))completion;
+ (void)presentInstallationAlertIfEnabledForFile:(NSString *)path isRemoteInstall:(BOOL)remoteInstall completion:(void (^)(BOOL, NSError *))completion;
@end

@interface TSAppInfo : NSObject
- (instancetype)initWithIPAPath:(NSString *)ipaPath;
- (instancetype)initWithAppBundlePath:(NSString *)bundlePath;
- (void)sync_loadBasicInfo;
- (NSString *)displayName;
- (NSString *)bundleIdentifier;
@end

@interface TSApplicationsManager : NSObject
+ (instancetype)sharedInstance;
- (BOOL)openApplicationWithBundleID:(NSString *)bundleID;
@end

static NSString *TSLoc(NSString *key, NSString *fallback) {
    Class cls = objc_getClass("TSLocalizationManager");
    if (cls && [cls respondsToSelector:@selector(sharedInstance)]) {
        id mgr = [cls sharedInstance];
        if ([mgr respondsToSelector:@selector(localizedStringForKey:)]) {
            NSString *val = [mgr localizedStringForKey:key];
            if (val.length > 0 && ![val isEqualToString:key]) {
                return val;
            }
        }
    }
    return fallback;
}

static NSString *TSFormatBytes(int64_t bytes) {
    if (bytes < 0) bytes = 0;
    if (bytes < 1024) {
        return [NSString stringWithFormat:@"%lld B", bytes];
    } else if (bytes < 1024 * 1024) {
        return [NSString stringWithFormat:@"%.1f KB", (double)bytes / 1024.0];
    } else if (bytes < 1024LL * 1024LL * 1024LL) {
        return [NSString stringWithFormat:@"%.2f MB", (double)bytes / 1048576.0];
    } else {
        return [NSString stringWithFormat:@"%.2f GB", (double)bytes / 1073741824.0];
    }
}

static NSString *TSFormatSpeed(double bytesPerSec) {
    if (bytesPerSec < 1024.0) {
        return [NSString stringWithFormat:@"%.0f B/s", bytesPerSec];
    } else if (bytesPerSec < 1048576.0) {
        return [NSString stringWithFormat:@"%.1f KB/s", bytesPerSec / 1024.0];
    } else {
        return [NSString stringWithFormat:@"%.2f MB/s", bytesPerSec / 1048576.0];
    }
}

@interface TSDownloadProgressContentViewController : UIViewController
@property (nonatomic, strong) UILabel *percentLabel;
@property (nonatomic, strong) UIView *trackView;
@property (nonatomic, strong) UIView *fillView;
@property (nonatomic, strong) NSLayoutConstraint *fillWidthConstraint;
@property (nonatomic, strong) UILabel *detailLabel;
@property (nonatomic, assign) double currentFraction;
- (void)updateProgress:(double)fraction received:(int64_t)received expected:(int64_t)expected speed:(double)speed;
@end

static const CGFloat kTSAlertContentWidth = 270.0;
static const CGFloat kTSProgressBarWidth = 230.0;

@implementation TSDownloadProgressContentViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.preferredContentSize = CGSizeMake(kTSAlertContentWidth, 82.0);

    NSLayoutConstraint *widthConstraint = [self.view.widthAnchor constraintEqualToConstant:kTSAlertContentWidth];
    widthConstraint.priority = 999;
    widthConstraint.active = YES;

    NSLayoutConstraint *heightConstraint = [self.view.heightAnchor constraintEqualToConstant:82.0];
    heightConstraint.priority = 999;
    heightConstraint.active = YES;

    UILabel *pct = [[UILabel alloc] init];
    pct.translatesAutoresizingMaskIntoConstraints = NO;
    pct.textAlignment = NSTextAlignmentCenter;
    pct.numberOfLines = 1;
    pct.lineBreakMode = NSLineBreakByTruncatingTail;
    pct.adjustsFontSizeToFitWidth = YES;
    pct.minimumScaleFactor = 0.75;
    [pct setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    [pct setContentHuggingPriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    pct.font = [UIFont monospacedDigitSystemFontOfSize:22.0 weight:UIFontWeightSemibold];
    if (@available(iOS 13.0, *)) {
        pct.textColor = [UIColor labelColor];
    }
    pct.text = @"0.0%";
    [self.view addSubview:pct];
    self.percentLabel = pct;

    UIView *track = [[UIView alloc] init];
    track.translatesAutoresizingMaskIntoConstraints = NO;
    if (@available(iOS 13.0, *)) {
        track.backgroundColor = [UIColor systemFillColor];
    } else {
        track.backgroundColor = [UIColor colorWithWhite:0.85 alpha:1.0];
    }
    track.layer.cornerRadius = 3.0;
    track.clipsToBounds = YES;
    [self.view addSubview:track];
    self.trackView = track;

    UIView *fill = [[UIView alloc] init];
    fill.translatesAutoresizingMaskIntoConstraints = NO;
    fill.backgroundColor = [UIColor systemBlueColor];
    fill.layer.cornerRadius = 3.0;
    [track addSubview:fill];
    self.fillView = fill;

    self.fillWidthConstraint = [fill.widthAnchor constraintEqualToConstant:0.0];

    UILabel *detail = [[UILabel alloc] init];
    detail.translatesAutoresizingMaskIntoConstraints = NO;
    detail.textAlignment = NSTextAlignmentCenter;
    detail.numberOfLines = 1;
    detail.lineBreakMode = NSLineBreakByTruncatingTail;
    detail.font = [UIFont monospacedDigitSystemFontOfSize:12.0 weight:UIFontWeightRegular];
    if (@available(iOS 13.0, *)) {
        detail.textColor = [UIColor secondaryLabelColor];
    } else {
        detail.textColor = [UIColor darkGrayColor];
    }
    detail.adjustsFontSizeToFitWidth = YES;
    detail.minimumScaleFactor = 0.75;
    [detail setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    [detail setContentHuggingPriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    detail.text = @"正在连接...";
    [self.view addSubview:detail];
    self.detailLabel = detail;

    [NSLayoutConstraint activateConstraints:@[
        [track.topAnchor constraintEqualToAnchor:pct.bottomAnchor constant:10.0],
        [track.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [track.widthAnchor constraintEqualToConstant:kTSProgressBarWidth],
        [track.leadingAnchor constraintGreaterThanOrEqualToAnchor:self.view.leadingAnchor constant:20.0],
        [track.trailingAnchor constraintLessThanOrEqualToAnchor:self.view.trailingAnchor constant:-20.0],
        [track.heightAnchor constraintEqualToConstant:6.0],

        [pct.topAnchor constraintEqualToAnchor:self.view.topAnchor constant:4.0],
        [pct.leadingAnchor constraintEqualToAnchor:track.leadingAnchor],
        [pct.trailingAnchor constraintEqualToAnchor:track.trailingAnchor],

        [fill.leadingAnchor constraintEqualToAnchor:track.leadingAnchor],
        [fill.topAnchor constraintEqualToAnchor:track.topAnchor],
        [fill.bottomAnchor constraintEqualToAnchor:track.bottomAnchor],
        self.fillWidthConstraint,

        [detail.topAnchor constraintEqualToAnchor:track.bottomAnchor constant:8.0],
        [detail.leadingAnchor constraintEqualToAnchor:track.leadingAnchor],
        [detail.trailingAnchor constraintEqualToAnchor:track.trailingAnchor],
        [detail.bottomAnchor constraintLessThanOrEqualToAnchor:self.view.bottomAnchor constant:-12.0]
    ]];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat w = (self.trackView.bounds.size.width > 0.0) ? self.trackView.bounds.size.width : kTSProgressBarWidth;
    self.fillWidthConstraint.constant = w * (CGFloat)self.currentFraction;
}

- (void)updateProgress:(double)fraction received:(int64_t)received expected:(int64_t)expected speed:(double)speed {
    if (expected > 0) {
        if (fraction < 0.0) fraction = 0.0;
        if (fraction > 1.0) fraction = 1.0;
        self.currentFraction = fraction;
        self.percentLabel.text = [NSString stringWithFormat:@"%.1f%%", fraction * 100.0];

        NSString *sizePart = [NSString stringWithFormat:@"%@ / %@", TSFormatBytes(received), TSFormatBytes(expected)];
        if (speed > 0.0) {
            self.detailLabel.text = [NSString stringWithFormat:@"%@ · %@", sizePart, TSFormatSpeed(speed)];
        } else {
            self.detailLabel.text = sizePart;
        }

        CGFloat w = (self.trackView.bounds.size.width > 0.0) ? self.trackView.bounds.size.width : kTSProgressBarWidth;
        self.fillWidthConstraint.constant = w * (CGFloat)fraction;
        [UIView animateWithDuration:0.12
                              delay:0.0
                            options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionCurveEaseOut
                         animations:^{
            [self.trackView layoutIfNeeded];
        } completion:nil];
    } else if (received > 0) {
        self.percentLabel.text = TSFormatBytes(received);
        if (speed > 0.0) {
            self.detailLabel.text = [NSString stringWithFormat:@"已下载 %@ · %@", TSFormatBytes(received), TSFormatSpeed(speed)];
        } else {
            self.detailLabel.text = [NSString stringWithFormat:@"已下载 %@", TSFormatBytes(received)];
        }
    }
}

@end

static void ts_hook_handleAppInstallFromRemoteURL(id self, SEL _cmd, NSURL *remoteURL, void (^completion)(BOOL, NSError *));
static void (*ts_orig_handleAppInstallFromFile)(id, SEL, NSString *, BOOL, void (^)(BOOL, NSError *));
static void ts_hook_handleAppInstallFromFile(id self, SEL _cmd, NSString *path, BOOL force, void (^completion)(BOOL, NSError *));
static NSMutableSet *ts_activeInstallWrappers = nil;

static void TSExtractAppMetaFromPath(NSString *path, NSString **outBundleID, NSString **outDisplayName) {
    if (outBundleID) *outBundleID = nil;
    if (outDisplayName) *outDisplayName = nil;
    if (path.length == 0) return;

    BOOL isDir = NO;
    if (![[NSFileManager defaultManager] fileExistsAtPath:path isDirectory:&isDir]) return;

    Class appInfoCls = objc_getClass("TSAppInfo");
    if (!appInfoCls) return;

    @try {
        id info = [appInfoCls alloc];
        info = isDir ? [info initWithAppBundlePath:path] : [info initWithIPAPath:path];
        if (!info) return;
        [info sync_loadBasicInfo];
        if (outBundleID) *outBundleID = [info bundleIdentifier];
        if (outDisplayName) *outDisplayName = [info displayName];
    } @catch (NSException *exception) {
        (void)exception;
    }
}

static void TSPromptOpenInstalledApp(NSString *bundleID, NSString *displayName) {
    if (bundleID.length == 0) return;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.15 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        Class presentationCls = objc_getClass("TSPresentationDelegate");
        if (!presentationCls) return;

        NSString *title = TSLoc(@"BATCH_INSTALL_STATUS_SUCCESS", @"安装成功");
        NSString *message = displayName.length > 0
            ? [NSString stringWithFormat:@"“%@”已安装完成，是否立即打开？", displayName]
            : @"应用已安装完成，是否立即打开？";
        NSString *cancelTitle = TSLoc(@"CANCEL_BUTTON", @"取消");
        NSString *openTitle = TSLoc(@"ACTION_OPEN", @"打开");

        UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
                                                                       message:message
                                                                preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:cancelTitle
                                                  style:UIAlertActionStyleCancel
                                                handler:nil]];
        UIAlertAction *openAction = [UIAlertAction actionWithTitle:openTitle
                                                             style:UIAlertActionStyleDefault
                                                           handler:^(UIAlertAction * _Nonnull action) {
            (void)action;
            Class appsMgrCls = objc_getClass("TSApplicationsManager");
            if (appsMgrCls) {
                [[appsMgrCls sharedInstance] openApplicationWithBundleID:bundleID];
            }
        }];
        [alert addAction:openAction];
        alert.preferredAction = openAction;

        [presentationCls presentViewController:alert animated:YES completion:nil];
    });
}

static void ts_hook_handleAppInstallFromFile(id self, SEL _cmd, NSString *path, BOOL force, void (^completion)(BOOL, NSError *)) {
    if (!ts_orig_handleAppInstallFromFile) {
        if (completion) completion(NO, nil);
        return;
    }

    if (completion && ts_activeInstallWrappers) {
        BOOL alreadyWrapped = NO;
        @synchronized(ts_activeInstallWrappers) {
            alreadyWrapped = [ts_activeInstallWrappers containsObject:(id)completion];
        }
        if (alreadyWrapped) {
            ts_orig_handleAppInstallFromFile(self, _cmd, path, force, completion);
            return;
        }
    }

    NSString *bundleID = nil;
    NSString *displayName = nil;
    TSExtractAppMetaFromPath(path, &bundleID, &displayName);

    __block __weak id weakWrapped = nil;
    void (^wrapped)(BOOL, NSError *) = [^(BOOL didInstall, NSError *error) {
        id strongSelfBlock = weakWrapped;
        if (strongSelfBlock && ts_activeInstallWrappers) {
            @synchronized(ts_activeInstallWrappers) {
                [ts_activeInstallWrappers removeObject:strongSelfBlock];
            }
        }
        if (completion) {
            completion(didInstall, error);
        }
        if (didInstall && !error && bundleID.length > 0) {
            TSPromptOpenInstalledApp(bundleID, displayName);
        }
    } copy];

    weakWrapped = wrapped;
    if (ts_activeInstallWrappers) {
        @synchronized(ts_activeInstallWrappers) {
            [ts_activeInstallWrappers addObject:wrapped];
        }
    }

    ts_orig_handleAppInstallFromFile(self, _cmd, path, force, wrapped);
}

@interface TSRemoteDownloadDelegate : NSObject <NSURLSessionDownloadDelegate>
@property (nonatomic, copy) void (^completion)(BOOL, NSError *);
@property (nonatomic, strong) TSDownloadProgressContentViewController *contentVC;
@property (nonatomic, copy) NSString *downloadedFilePath;
@property (nonatomic, assign) CFAbsoluteTime lastUpdateTime;
@property (nonatomic, assign) CFAbsoluteTime lastSpeedTime;
@property (nonatomic, assign) int64_t lastSpeedBytes;
@property (nonatomic, assign) double smoothedSpeed;
@end

@implementation TSRemoteDownloadDelegate

+ (void)load {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        ts_activeInstallWrappers = [NSMutableSet set];
        Class cls = objc_getClass("TSInstallationController");
        if (!cls) return;
        Method remoteMethod = class_getClassMethod(cls, @selector(handleAppInstallFromRemoteURL:completion:));
        if (remoteMethod) {
            method_setImplementation(remoteMethod, (IMP)ts_hook_handleAppInstallFromRemoteURL);
        }
        Method fileMethod = class_getClassMethod(cls, @selector(handleAppInstallFromFile:forceInstall:completion:));
        if (fileMethod) {
            ts_orig_handleAppInstallFromFile = (void (*)(id, SEL, NSString *, BOOL, void (^)(BOOL, NSError *)))method_setImplementation(fileMethod, (IMP)ts_hook_handleAppInstallFromFile);
        }
    });
}

- (void)URLSession:(NSURLSession *)session
      downloadTask:(NSURLSessionDownloadTask *)downloadTask
      didWriteData:(int64_t)bytesWritten
 totalBytesWritten:(int64_t)totalBytesWritten
totalBytesExpectedToWrite:(int64_t)totalBytesExpectedToWrite {
    (void)session;
    (void)downloadTask;
    (void)bytesWritten;

    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    BOOL isFinal = (totalBytesExpectedToWrite > 0 && totalBytesWritten >= totalBytesExpectedToWrite);
    double speedSnapshot = 0.0;

    @synchronized(self) {
        if (self.lastSpeedTime == 0.0) {
            self.lastSpeedTime = now;
            self.lastSpeedBytes = totalBytesWritten;
        } else {
            double dt = now - self.lastSpeedTime;
            if (dt >= 0.25) {
                double instSpeed = (double)(totalBytesWritten - self.lastSpeedBytes) / dt;
                if (instSpeed < 0.0) instSpeed = 0.0;
                self.smoothedSpeed = (self.smoothedSpeed > 0.0) ? (0.65 * self.smoothedSpeed + 0.35 * instSpeed) : instSpeed;
                self.lastSpeedTime = now;
                self.lastSpeedBytes = totalBytesWritten;
            }
        }

        if (!isFinal && self.lastUpdateTime > 0.0 && (now - self.lastUpdateTime) < 0.06) {
            return;
        }
        self.lastUpdateTime = now;
        speedSnapshot = self.smoothedSpeed;
    }

    double frac = (totalBytesExpectedToWrite > 0)
        ? ((double)totalBytesWritten / (double)totalBytesExpectedToWrite)
        : 0.0;

    dispatch_async(dispatch_get_main_queue(), ^{
        [self.contentVC updateProgress:frac
                              received:totalBytesWritten
                              expected:totalBytesExpectedToWrite
                                 speed:speedSnapshot];
    });
}

- (void)URLSession:(NSURLSession *)session
      downloadTask:(NSURLSessionDownloadTask *)downloadTask
didFinishDownloadingToURL:(NSURL *)location {
    (void)session;
    (void)downloadTask;
    NSString *tmpPath = [NSTemporaryDirectory() stringByAppendingPathComponent:@"tmp.ipa"];
    NSFileManager *fm = [NSFileManager defaultManager];
    [fm removeItemAtPath:tmpPath error:nil];

    BOOL moved = [fm moveItemAtPath:location.path toPath:tmpPath error:nil];
    self.downloadedFilePath = moved ? tmpPath : nil;
}

- (void)URLSession:(NSURLSession *)session
              task:(NSURLSessionTask *)task
didCompleteWithError:(NSError *)error {
    (void)task;
    [session finishTasksAndInvalidate];

    dispatch_async(dispatch_get_main_queue(), ^{
        Class presentationCls = objc_getClass("TSPresentationDelegate");
        Class installCls = objc_getClass("TSInstallationController");
        void (^completion)(BOOL, NSError *) = self.completion;
        self.completion = nil;

        void (^finishBlock)(void) = ^{
            if (error) {
                if ([error.domain isEqualToString:NSURLErrorDomain] && error.code == NSURLErrorCancelled) {
                    if (completion) completion(NO, error);
                    return;
                }
                NSString *errTitle = TSLoc(@"ERROR_TITLE", @"Error");
                NSString *dlFailedFmt = TSLoc(@"DOWNLOAD_FAILED", @"Download failed: %@");
                NSString *msg = [NSString stringWithFormat:dlFailedFmt, error.localizedDescription];
                UIAlertController *errAlert = [UIAlertController alertControllerWithTitle:errTitle
                                                                                  message:msg
                                                                           preferredStyle:UIAlertControllerStyleAlert];
                NSString *closeTitle = TSLoc(@"CLOSE_BUTTON", @"Close");
                [errAlert addAction:[UIAlertAction actionWithTitle:closeTitle style:UIAlertActionStyleDefault handler:nil]];
                [presentationCls presentViewController:errAlert animated:YES completion:^{
                    if (completion) completion(NO, error);
                }];
                return;
            }

            NSString *tmpPath = self.downloadedFilePath ?: [NSTemporaryDirectory() stringByAppendingPathComponent:@"tmp.ipa"];
            [installCls presentInstallationAlertIfEnabledForFile:tmpPath
                                                 isRemoteInstall:YES
                                                      completion:^(BOOL didInstall, NSError *installError) {
                [[NSFileManager defaultManager] removeItemAtPath:tmpPath error:nil];
                if (completion) completion(didInstall, installError);
            }];
        };

        if ([presentationCls activityController]) {
            [presentationCls stopActivityWithCompletion:finishBlock];
        } else {
            finishBlock();
        }
    });
}

@end

static void ts_hook_handleAppInstallFromRemoteURL(id self, SEL _cmd, NSURL *remoteURL, void (^completion)(BOOL, NSError *)) {
    (void)self;
    (void)_cmd;
    if (!remoteURL) {
        if (completion) completion(NO, nil);
        return;
    }

    NSURLRequest *request = [NSURLRequest requestWithURL:remoteURL];
    dispatch_async(dispatch_get_main_queue(), ^{
        TSDownloadProgressContentViewController *contentVC = [[TSDownloadProgressContentViewController alloc] init];
        TSRemoteDownloadDelegate *delegate = [[TSRemoteDownloadDelegate alloc] init];
        delegate.completion = completion;
        delegate.contentVC = contentVC;

        NSURLSessionConfiguration *config = [NSURLSessionConfiguration defaultSessionConfiguration];
        NSURLSession *session = [NSURLSession sessionWithConfiguration:config delegate:delegate delegateQueue:nil];
        NSURLSessionDownloadTask *task = [session downloadTaskWithRequest:request];

        Class presentationCls = objc_getClass("TSPresentationDelegate");
        NSString *title = TSLoc(@"DOWNLOADING", @"正在下载...");
        NSString *cancelTitle = TSLoc(@"CANCEL_BUTTON", @"Cancel");

        UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
                                                                       message:nil
                                                                preferredStyle:UIAlertControllerStyleAlert];
        [alert setValue:contentVC forKey:@"contentViewController"];
        [alert addAction:[UIAlertAction actionWithTitle:cancelTitle
                                                  style:UIAlertActionStyleCancel
                                                handler:^(UIAlertAction * _Nonnull action) {
            (void)action;
            [presentationCls setActivityController:nil];
            [task cancel];
            [session invalidateAndCancel];
        }]];

        [presentationCls setActivityController:alert];
        [presentationCls presentViewController:alert animated:YES completion:nil];
        [task resume];
    });
}
