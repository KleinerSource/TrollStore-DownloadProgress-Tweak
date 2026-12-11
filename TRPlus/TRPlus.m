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

@interface TSIPAPackageDetailViewController : UIViewController
@property (nonatomic, strong) NSURLSession *downloadSession;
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

static NSString * const kTRPlusBackgroundSessionID = @"com.opa334.TrollStore.TRPlus.bgdownload";

@interface TRPlusDownloadTaskContext : NSObject
@property (nonatomic, strong) NSURLSessionDownloadTask *task;
@property (nonatomic, strong) NSURLSession *fallbackSession;
@property (nonatomic, strong) NSURLRequest *originalRequest;
@property (nonatomic, strong) TSDownloadProgressContentViewController *contentVC;
@property (nonatomic, copy) void (^completion)(BOOL, NSError *);
@property (nonatomic, copy) NSString *downloadedFilePath;
@property (nonatomic, assign) BOOL cancelled;
@property (nonatomic, assign) BOOL usedFallback;
@property (nonatomic, assign) NSInteger retryCount;
@property (nonatomic, assign) CFAbsoluteTime lastUpdateTime;
@property (nonatomic, assign) CFAbsoluteTime lastSpeedTime;
@property (nonatomic, assign) int64_t lastSpeedBytes;
@property (nonatomic, assign) double smoothedSpeed;
@end

@implementation TRPlusDownloadTaskContext
@end

@interface TRPlusBackgroundDownloadManager : NSObject <NSURLSessionDownloadDelegate>
@property (nonatomic, strong) NSURLSession *bgSession;
@property (nonatomic, strong) NSMutableDictionary<NSNumber *, TRPlusDownloadTaskContext *> *installContexts;
@property (nonatomic, strong) NSMutableDictionary<NSNumber *, id<NSURLSessionDownloadDelegate>> *forwardedDelegates;
@property (nonatomic, strong) NSMutableDictionary<NSString *, void (^)(void)> *bgCompletionHandlers;
@property (nonatomic, strong) NSMutableArray<dispatch_block_t> *pendingForegroundActions;
@property (nonatomic, assign) UIBackgroundTaskIdentifier bgTaskID;
+ (instancetype)sharedManager;
- (TRPlusDownloadTaskContext *)startInstallDownloadWithRequest:(NSURLRequest *)request
                                                     contentVC:(TSDownloadProgressContentViewController *)contentVC
                                                    completion:(void (^)(BOOL, NSError *))completion;
- (void)cancelInstallContext:(TRPlusDownloadTaskContext *)ctx;
- (NSURLSessionDownloadTask *)startForwardedDownloadWithURL:(NSURL *)url
                                                 delegate:(id<NSURLSessionDownloadDelegate>)delegate;
- (void)handleEventsForBackgroundURLSession:(NSString *)identifier
                          completionHandler:(void (^)(void))completionHandler;
@end

static void ts_hook_handleAppInstallFromRemoteURL(id self, SEL _cmd, NSURL *remoteURL, void (^completion)(BOOL, NSError *));
static void (*ts_orig_handleAppInstallFromFile)(id, SEL, NSString *, BOOL, void (^)(BOOL, NSError *));
static void ts_hook_handleAppInstallFromFile(id self, SEL _cmd, NSString *path, BOOL force, void (^completion)(BOOL, NSError *));
static void (*ts_orig_ipaDetailViewDidLoad)(id, SEL);
static void ts_hook_ipaDetailViewDidLoad(id self, SEL _cmd);
static void (*ts_orig_handleEventsForBackgroundURLSession)(id, SEL, UIApplication *, NSString *, void (^)(void));
static void ts_appDelegate_handleEventsForBackgroundURLSession(id self, SEL _cmd, UIApplication *application, NSString *identifier, void (^completionHandler)(void));
static NSMutableSet *ts_activeInstallWrappers = nil;

@interface TRPlusSessionProxy : NSObject
@property (nonatomic, weak) id<NSURLSessionDownloadDelegate> targetDelegate;
- (instancetype)initWithDelegate:(id<NSURLSessionDownloadDelegate>)delegate;
- (NSURLSessionDownloadTask *)downloadTaskWithURL:(NSURL *)url;
- (void)invalidateAndCancel;
- (void)finishTasksAndInvalidate;
@end

@implementation TRPlusSessionProxy

- (instancetype)initWithDelegate:(id<NSURLSessionDownloadDelegate>)delegate {
    self = [super init];
    if (self) {
        _targetDelegate = delegate;
    }
    return self;
}

- (NSURLSessionDownloadTask *)downloadTaskWithURL:(NSURL *)url {
    return [[TRPlusBackgroundDownloadManager sharedManager] startForwardedDownloadWithURL:url
                                                                                 delegate:self.targetDelegate];
}

- (void)invalidateAndCancel {
}

- (void)finishTasksAndInvalidate {
}

@end

@implementation TRPlusBackgroundDownloadManager

+ (void)load {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        ts_activeInstallWrappers = [NSMutableSet set];

        Class installCls = objc_getClass("TSInstallationController");
        if (installCls) {
            Method remoteMethod = class_getClassMethod(installCls, @selector(handleAppInstallFromRemoteURL:completion:));
            if (remoteMethod) {
                method_setImplementation(remoteMethod, (IMP)ts_hook_handleAppInstallFromRemoteURL);
            }
            Method fileMethod = class_getClassMethod(installCls, @selector(handleAppInstallFromFile:forceInstall:completion:));
            if (fileMethod) {
                ts_orig_handleAppInstallFromFile = (void (*)(id, SEL, NSString *, BOOL, void (^)(BOOL, NSError *)))method_setImplementation(fileMethod, (IMP)ts_hook_handleAppInstallFromFile);
            }
        }

        Class appDelegateCls = objc_getClass("TSAppDelegate");
        if (appDelegateCls) {
            SEL bgSel = @selector(application:handleEventsForBackgroundURLSession:completionHandler:);
            Method existing = class_getInstanceMethod(appDelegateCls, bgSel);
            if (existing) {
                ts_orig_handleEventsForBackgroundURLSession = (void (*)(id, SEL, UIApplication *, NSString *, void (^)(void)))method_setImplementation(existing, (IMP)ts_appDelegate_handleEventsForBackgroundURLSession);
            } else {
                class_addMethod(appDelegateCls, bgSel, (IMP)ts_appDelegate_handleEventsForBackgroundURLSession, "v@:@@@");
            }
        }

        Class detailCls = objc_getClass("TSIPAPackageDetailViewController");
        if (detailCls) {
            Method vdlMethod = class_getInstanceMethod(detailCls, @selector(viewDidLoad));
            if (vdlMethod) {
                ts_orig_ipaDetailViewDidLoad = (void (*)(id, SEL))method_setImplementation(vdlMethod, (IMP)ts_hook_ipaDetailViewDidLoad);
            }
        }
    });
}

+ (instancetype)sharedManager {
    static TRPlusBackgroundDownloadManager *manager = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        manager = [[TRPlusBackgroundDownloadManager alloc] init];
    });
    return manager;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _installContexts = [NSMutableDictionary dictionary];
        _forwardedDelegates = [NSMutableDictionary dictionary];
        _bgCompletionHandlers = [NSMutableDictionary dictionary];
        _pendingForegroundActions = [NSMutableArray array];
        _bgTaskID = UIBackgroundTaskInvalid;

        NSURLSessionConfiguration *config = [NSURLSessionConfiguration backgroundSessionConfigurationWithIdentifier:kTRPlusBackgroundSessionID];
        config.sessionSendsLaunchEvents = YES;
        config.discretionary = NO;
        config.allowsCellularAccess = YES;
        if (@available(iOS 13.0, *)) {
            config.allowsExpensiveNetworkAccess = YES;
            config.allowsConstrainedNetworkAccess = YES;
        }
        config.timeoutIntervalForRequest = 60.0;
        config.timeoutIntervalForResource = 4.0 * 3600.0;

        _bgSession = [NSURLSession sessionWithConfiguration:config delegate:self delegateQueue:nil];

        NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
        [nc addObserver:self selector:@selector(handleWillEnterForeground:) name:UIApplicationWillEnterForegroundNotification object:nil];
        [nc addObserver:self selector:@selector(handleDidBecomeActive:) name:UIApplicationDidBecomeActiveNotification object:nil];
    }
    return self;
}

- (NSNumber *)taskKeyForTask:(NSURLSessionTask *)task inSession:(NSURLSession *)session {
    uint64_t prefix = (session == self.bgSession) ? 0x100000000ULL : 0x200000000ULL;
    return @((unsigned long long)(prefix | (uint64_t)task.taskIdentifier));
}

- (void)refreshBackgroundTaskAssertion {
    BOOL hasActive = NO;
    @synchronized(self) {
        hasActive = (self.installContexts.count > 0 || self.forwardedDelegates.count > 0);
    }

    dispatch_block_t updateBlock = ^{
        UIApplication *app = [UIApplication sharedApplication];
        if (hasActive) {
            if (self.bgTaskID == UIBackgroundTaskInvalid) {
                self.bgTaskID = [app beginBackgroundTaskWithName:@"TRPlusDownload" expirationHandler:^{
                    UIBackgroundTaskIdentifier expired = self.bgTaskID;
                    self.bgTaskID = UIBackgroundTaskInvalid;
                    if (expired != UIBackgroundTaskInvalid) {
                        [app endBackgroundTask:expired];
                    }
                }];
            }
        } else if (self.bgTaskID != UIBackgroundTaskInvalid) {
            UIBackgroundTaskIdentifier ended = self.bgTaskID;
            self.bgTaskID = UIBackgroundTaskInvalid;
            [app endBackgroundTask:ended];
        }
    };

    if ([NSThread isMainThread]) {
        updateBlock();
    } else {
        dispatch_async(dispatch_get_main_queue(), updateBlock);
    }
}

- (void)handleWillEnterForeground:(NSNotification *)note {
    (void)note;
    [self syncActiveTasksProgress];
}

- (void)handleDidBecomeActive:(NSNotification *)note {
    (void)note;
    [self syncActiveTasksProgress];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.15 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self flushPendingForegroundActions];
    });
}

- (void)syncActiveTasksProgress {
    [self.bgSession getTasksWithCompletionHandler:^(NSArray<NSURLSessionDataTask *> *dataTasks,
                                                    NSArray<NSURLSessionUploadTask *> *uploadTasks,
                                                    NSArray<NSURLSessionDownloadTask *> *downloadTasks) {
        (void)dataTasks;
        (void)uploadTasks;
        for (NSURLSessionDownloadTask *task in downloadTasks) {
            NSNumber *key = [self taskKeyForTask:task inSession:self.bgSession];
            TRPlusDownloadTaskContext *ctx = nil;
            @synchronized(self) {
                ctx = self.installContexts[key];
            }
            if (!ctx || ctx.cancelled) continue;

            int64_t received = task.countOfBytesReceived;
            int64_t expected = task.countOfBytesExpectedToReceive;
            double frac = (expected > 0) ? ((double)received / (double)expected) : 0.0;
            dispatch_async(dispatch_get_main_queue(), ^{
                [ctx.contentVC updateProgress:frac received:received expected:expected speed:ctx.smoothedSpeed];
            });
        }
    }];
}

- (void)flushPendingForegroundActions {
    NSArray<dispatch_block_t> *actions = nil;
    @synchronized(self) {
        if (self.pendingForegroundActions.count == 0) return;
        actions = [self.pendingForegroundActions copy];
        [self.pendingForegroundActions removeAllObjects];
    }
    for (dispatch_block_t block in actions) {
        block();
    }
}

- (TRPlusDownloadTaskContext *)startInstallDownloadWithRequest:(NSURLRequest *)request
                                                     contentVC:(TSDownloadProgressContentViewController *)contentVC
                                                    completion:(void (^)(BOOL, NSError *))completion {
    TRPlusDownloadTaskContext *ctx = [[TRPlusDownloadTaskContext alloc] init];
    ctx.originalRequest = request;
    ctx.contentVC = contentVC;
    ctx.completion = completion;

    NSURLSessionDownloadTask *task = [self.bgSession downloadTaskWithRequest:request];
    ctx.task = task;

    NSNumber *key = [self taskKeyForTask:task inSession:self.bgSession];
    @synchronized(self) {
        self.installContexts[key] = ctx;
    }
    [self refreshBackgroundTaskAssertion];
    [task resume];
    return ctx;
}

- (void)cancelInstallContext:(TRPlusDownloadTaskContext *)ctx {
    if (!ctx) return;
    NSURLSessionDownloadTask *taskToCancel = nil;
    NSURLSession *fallbackToCancel = nil;
    @synchronized(self) {
        ctx.cancelled = YES;
        taskToCancel = ctx.task;
        fallbackToCancel = ctx.fallbackSession;
    }
    [taskToCancel cancel];
    [fallbackToCancel invalidateAndCancel];
}

- (NSURLSessionDownloadTask *)startForwardedDownloadWithURL:(NSURL *)url
                                                 delegate:(id<NSURLSessionDownloadDelegate>)delegate {
    if (!url) return nil;
    NSURLSessionDownloadTask *task = [self.bgSession downloadTaskWithURL:url];
    if (delegate) {
        NSNumber *key = [self taskKeyForTask:task inSession:self.bgSession];
        @synchronized(self) {
            self.forwardedDelegates[key] = delegate;
        }
        [self refreshBackgroundTaskAssertion];
    }
    return task;
}

- (void)handleEventsForBackgroundURLSession:(NSString *)identifier
                          completionHandler:(void (^)(void))completionHandler {
    if (!identifier || !completionHandler) return;
    @synchronized(self) {
        self.bgCompletionHandlers[identifier] = [completionHandler copy];
    }
}

- (void)URLSession:(NSURLSession *)session
      downloadTask:(NSURLSessionDownloadTask *)downloadTask
      didWriteData:(int64_t)bytesWritten
 totalBytesWritten:(int64_t)totalBytesWritten
totalBytesExpectedToWrite:(int64_t)totalBytesExpectedToWrite {
    NSNumber *key = [self taskKeyForTask:downloadTask inSession:session];
    id<NSURLSessionDownloadDelegate> forwarded = nil;
    TRPlusDownloadTaskContext *ctx = nil;
    @synchronized(self) {
        forwarded = self.forwardedDelegates[key];
        if (!forwarded) {
            ctx = self.installContexts[key];
        }
    }

    if (forwarded) {
        if ([forwarded respondsToSelector:@selector(URLSession:downloadTask:didWriteData:totalBytesWritten:totalBytesExpectedToWrite:)]) {
            [forwarded URLSession:session
                     downloadTask:downloadTask
                     didWriteData:bytesWritten
                totalBytesWritten:totalBytesWritten
        totalBytesExpectedToWrite:totalBytesExpectedToWrite];
        }
        return;
    }

    if (!ctx || ctx.cancelled) return;

    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    BOOL isFinal = (totalBytesExpectedToWrite > 0 && totalBytesWritten >= totalBytesExpectedToWrite);
    double speedSnapshot = 0.0;

    @synchronized(ctx) {
        if (ctx.lastSpeedTime == 0.0) {
            ctx.lastSpeedTime = now;
            ctx.lastSpeedBytes = totalBytesWritten;
        } else {
            double dt = now - ctx.lastSpeedTime;
            if (dt >= 0.25) {
                double instSpeed = (double)(totalBytesWritten - ctx.lastSpeedBytes) / dt;
                if (instSpeed < 0.0) instSpeed = 0.0;
                ctx.smoothedSpeed = (ctx.smoothedSpeed > 0.0) ? (0.65 * ctx.smoothedSpeed + 0.35 * instSpeed) : instSpeed;
                ctx.lastSpeedTime = now;
                ctx.lastSpeedBytes = totalBytesWritten;
            }
        }

        if (!isFinal && ctx.lastUpdateTime > 0.0 && (now - ctx.lastUpdateTime) < 0.06) {
            return;
        }
        ctx.lastUpdateTime = now;
        speedSnapshot = ctx.smoothedSpeed;
    }

    double frac = (totalBytesExpectedToWrite > 0)
        ? ((double)totalBytesWritten / (double)totalBytesExpectedToWrite)
        : 0.0;

    dispatch_async(dispatch_get_main_queue(), ^{
        [ctx.contentVC updateProgress:frac
                             received:totalBytesWritten
                             expected:totalBytesExpectedToWrite
                                speed:speedSnapshot];
    });
}

- (void)URLSession:(NSURLSession *)session
      downloadTask:(NSURLSessionDownloadTask *)downloadTask
didFinishDownloadingToURL:(NSURL *)location {
    NSNumber *key = [self taskKeyForTask:downloadTask inSession:session];
    id<NSURLSessionDownloadDelegate> forwarded = nil;
    TRPlusDownloadTaskContext *ctx = nil;
    @synchronized(self) {
        forwarded = self.forwardedDelegates[key];
        if (!forwarded) {
            ctx = self.installContexts[key];
        }
    }

    if (forwarded) {
        if ([forwarded respondsToSelector:@selector(URLSession:downloadTask:didFinishDownloadingToURL:)]) {
            [forwarded URLSession:session downloadTask:downloadTask didFinishDownloadingToURL:location];
        }
        return;
    }

    if (!ctx || ctx.cancelled) return;

    NSString *persistentTmp = [NSTemporaryDirectory() stringByAppendingPathComponent:
        [NSString stringWithFormat:@"trplus_dl_%lu.ipa", (unsigned long)downloadTask.taskIdentifier]];
    NSFileManager *fm = [NSFileManager defaultManager];
    [fm removeItemAtPath:persistentTmp error:nil];

    BOOL moved = [fm moveItemAtPath:location.path toPath:persistentTmp error:nil];
    ctx.downloadedFilePath = moved ? persistentTmp : nil;
}

- (void)URLSession:(NSURLSession *)session
              task:(NSURLSessionTask *)task
didCompleteWithError:(NSError *)error {
    NSNumber *key = [self taskKeyForTask:task inSession:session];
    id<NSURLSessionDownloadDelegate> forwarded = nil;
    TRPlusDownloadTaskContext *ctx = nil;
    @synchronized(self) {
        forwarded = self.forwardedDelegates[key];
        if (forwarded) {
            [self.forwardedDelegates removeObjectForKey:key];
        } else {
            ctx = self.installContexts[key];
        }
    }

    if (forwarded) {
        [self refreshBackgroundTaskAssertion];
        if ([forwarded respondsToSelector:@selector(URLSession:task:didCompleteWithError:)]) {
            [forwarded URLSession:session task:task didCompleteWithError:error];
        }
        return;
    }

    if (!ctx) {
        [self refreshBackgroundTaskAssertion];
        return;
    }

    BOOL isCancelled = ctx.cancelled || (error && [error.domain isEqualToString:NSURLErrorDomain] && error.code == NSURLErrorCancelled);

    if (error && !isCancelled) {
        NSData *resumeData = error.userInfo[NSURLSessionDownloadTaskResumeData];
        if (resumeData.length > 0 && ctx.retryCount < 2) {
            ctx.retryCount += 1;
            NSURLSessionDownloadTask *resumedTask = [session downloadTaskWithResumeData:resumeData];
            NSNumber *newKey = [self taskKeyForTask:resumedTask inSession:session];
            @synchronized(self) {
                [self.installContexts removeObjectForKey:key];
                ctx.task = resumedTask;
                self.installContexts[newKey] = ctx;
            }
            [resumedTask resume];
            return;
        }

        if ([error.domain isEqualToString:NSURLErrorDomain] &&
            error.code == NSURLErrorBackgroundSessionWasDisconnected &&
            !ctx.usedFallback &&
            ctx.originalRequest) {
            ctx.usedFallback = YES;
            NSURLSessionConfiguration *fbConfig = [NSURLSessionConfiguration defaultSessionConfiguration];
            NSURLSession *fbSession = [NSURLSession sessionWithConfiguration:fbConfig delegate:self delegateQueue:nil];
            NSURLSessionDownloadTask *fbTask = [fbSession downloadTaskWithRequest:ctx.originalRequest];
            NSNumber *fbKey = [self taskKeyForTask:fbTask inSession:fbSession];
            @synchronized(self) {
                [self.installContexts removeObjectForKey:key];
                ctx.fallbackSession = fbSession;
                ctx.task = fbTask;
                self.installContexts[fbKey] = ctx;
            }
            [fbTask resume];
            return;
        }
    }

    @synchronized(self) {
        [self.installContexts removeObjectForKey:key];
    }
    if (ctx.fallbackSession) {
        [ctx.fallbackSession finishTasksAndInvalidate];
        ctx.fallbackSession = nil;
    }
    [self refreshBackgroundTaskAssertion];

    void (^completion)(BOOL, NSError *) = ctx.completion;
    ctx.completion = nil;
    NSString *downloadedPath = ctx.downloadedFilePath;
    ctx.downloadedFilePath = nil;

    dispatch_async(dispatch_get_main_queue(), ^{
        Class presentationCls = objc_getClass("TSPresentationDelegate");
        Class installCls = objc_getClass("TSInstallationController");

        void (^finishBlock)(void) = ^{
            if (error || isCancelled) {
                if (downloadedPath) {
                    [[NSFileManager defaultManager] removeItemAtPath:downloadedPath error:nil];
                }
                if (isCancelled) {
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

            NSString *tmpPath = [NSTemporaryDirectory() stringByAppendingPathComponent:@"tmp.ipa"];
            NSFileManager *fm = [NSFileManager defaultManager];
            if (downloadedPath && ![downloadedPath isEqualToString:tmpPath]) {
                [fm removeItemAtPath:tmpPath error:nil];
                [fm moveItemAtPath:downloadedPath toPath:tmpPath error:nil];
            }

            [installCls presentInstallationAlertIfEnabledForFile:tmpPath
                                                 isRemoteInstall:YES
                                                      completion:^(BOOL didInstall, NSError *installError) {
                [[NSFileManager defaultManager] removeItemAtPath:tmpPath error:nil];
                if (completion) completion(didInstall, installError);
            }];
        };

        void (^dismissAndFinish)(void) = ^{
            if ([presentationCls activityController]) {
                [presentationCls stopActivityWithCompletion:finishBlock];
            } else {
                finishBlock();
            }
        };

        if (!error && !isCancelled) {
            int64_t expected = task.countOfBytesExpectedToReceive;
            int64_t received = task.countOfBytesReceived;
            if (expected > 0) {
                [ctx.contentVC updateProgress:1.0 received:expected expected:expected speed:0.0];
            } else if (received > 0) {
                [ctx.contentVC updateProgress:1.0 received:received expected:0 speed:0.0];
            }
        }

        if ([UIApplication sharedApplication].applicationState == UIApplicationStateActive) {
            dismissAndFinish();
        } else {
            if (!error && !isCancelled) {
                ctx.contentVC.detailLabel.text = @"下载完成，返回应用继续安装";
            }
            @synchronized(self) {
                [self.pendingForegroundActions addObject:[dismissAndFinish copy]];
            }
        }
    });
}

- (void)URLSessionDidFinishEventsForBackgroundURLSession:(NSURLSession *)session {
    NSString *identifier = session.configuration.identifier;
    if (!identifier) return;
    void (^handler)(void) = nil;
    @synchronized(self) {
        handler = self.bgCompletionHandlers[identifier];
        [self.bgCompletionHandlers removeObjectForKey:identifier];
    }
    if (handler) {
        dispatch_async(dispatch_get_main_queue(), ^{
            handler();
        });
    }
}

@end

static void ts_appDelegate_handleEventsForBackgroundURLSession(id self, SEL _cmd, UIApplication *application, NSString *identifier, void (^completionHandler)(void)) {
    if (ts_orig_handleEventsForBackgroundURLSession) {
        ts_orig_handleEventsForBackgroundURLSession(self, _cmd, application, identifier, completionHandler);
    }
    [[TRPlusBackgroundDownloadManager sharedManager] handleEventsForBackgroundURLSession:identifier
                                                                       completionHandler:completionHandler];
}

static void ts_hook_ipaDetailViewDidLoad(id self, SEL _cmd) {
    if (ts_orig_ipaDetailViewDidLoad) {
        ts_orig_ipaDetailViewDidLoad(self, _cmd);
    }
    TSIPAPackageDetailViewController *vc = (TSIPAPackageDetailViewController *)self;
    if ([vc respondsToSelector:@selector(downloadSession)] && [vc respondsToSelector:@selector(setDownloadSession:)]) {
        NSURLSession *origSession = [vc downloadSession];
        if (origSession && ![origSession isKindOfClass:[TRPlusSessionProxy class]]) {
            [origSession invalidateAndCancel];
        }
        TRPlusSessionProxy *proxy = [[TRPlusSessionProxy alloc] initWithDelegate:(id<NSURLSessionDownloadDelegate>)vc];
        [vc setDownloadSession:(NSURLSession *)proxy];
    }
}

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
        TRPlusDownloadTaskContext *ctx = [[TRPlusBackgroundDownloadManager sharedManager] startInstallDownloadWithRequest:request
                                                                                                                contentVC:contentVC
                                                                                                               completion:completion];

        Class presentationCls = objc_getClass("TSPresentationDelegate");
        NSString *title = TSLoc(@"DOWNLOADING", @"正在下载...");
        NSString *cancelTitle = TSLoc(@"CANCEL_BUTTON", @"取消");

        UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
                                                                       message:nil
                                                                preferredStyle:UIAlertControllerStyleAlert];
        [alert setValue:contentVC forKey:@"contentViewController"];
        [alert addAction:[UIAlertAction actionWithTitle:cancelTitle
                                                  style:UIAlertActionStyleCancel
                                                handler:^(UIAlertAction * _Nonnull action) {
            (void)action;
            [presentationCls setActivityController:nil];
            [[TRPlusBackgroundDownloadManager sharedManager] cancelInstallContext:ctx];
        }]];

        [presentationCls setActivityController:alert];
        [presentationCls presentViewController:alert animated:YES completion:nil];
    });
}
