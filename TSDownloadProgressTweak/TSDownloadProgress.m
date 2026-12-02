#import <UIKit/UIKit.h>
#import <objc/runtime.h>

@interface TSLocalizationManager : NSObject
+ (instancetype)sharedInstance;
- (NSString *)localizedStringForKey:(NSString *)key;
@end

@interface TSPresentationDelegate : NSObject
+ (UIAlertController *)activityController;
+ (void)startActivity:(NSString *)activity withCancelHandler:(void (^)(void))cancelHandler;
+ (void)stopActivityWithCompletion:(void (^)(void))completion;
+ (void)presentViewController:(UIViewController *)viewControllerToPresent animated:(BOOL)flag completion:(void (^)(void))completion;
@end

@interface TSInstallationController : NSObject
+ (void)handleAppInstallFromRemoteURL:(NSURL *)remoteURL completion:(void (^)(BOOL, NSError *))completion;
+ (void)presentInstallationAlertIfEnabledForFile:(NSString *)path isRemoteInstall:(BOOL)remoteInstall completion:(void (^)(BOOL, NSError *))completion;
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

static void ts_hook_handleAppInstallFromRemoteURL(id self, SEL _cmd, NSURL *remoteURL, void (^completion)(BOOL, NSError *));

@interface TSRemoteDownloadDelegate : NSObject <NSURLSessionDownloadDelegate>
@property (nonatomic, copy) void (^completion)(BOOL, NSError *);
@property (nonatomic, weak) UIAlertController *alertController;
@property (nonatomic, strong) UIProgressView *progressView;
@property (nonatomic, copy) NSString *downloadedFilePath;
@property (nonatomic, assign) BOOL finishedMovingFile;
@end

@implementation TSRemoteDownloadDelegate

+ (void)load {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        Class cls = objc_getClass("TSInstallationController");
        if (!cls) return;
        Method m = class_getClassMethod(cls, @selector(handleAppInstallFromRemoteURL:completion:));
        if (m) {
            method_setImplementation(m, (IMP)ts_hook_handleAppInstallFromRemoteURL);
        }
    });
}

- (void)attachProgressViewIfNeeded {
    UIAlertController *alert = self.alertController ?: [objc_getClass("TSPresentationDelegate") activityController];
    if (!alert) return;
    self.alertController = alert;

    if (self.progressView) return;

    alert.message = @"0.0%\n\n";

    UIProgressView *pv = [[UIProgressView alloc] initWithProgressViewStyle:UIProgressViewStyleDefault];
    pv.progress = 0.0f;
    pv.translatesAutoresizingMaskIntoConstraints = NO;
    pv.layer.cornerRadius = 2.0;
    pv.clipsToBounds = YES;

    [alert.view addSubview:pv];
    [NSLayoutConstraint activateConstraints:@[
        [pv.leadingAnchor constraintEqualToAnchor:alert.view.leadingAnchor constant:20.0],
        [pv.trailingAnchor constraintEqualToAnchor:alert.view.trailingAnchor constant:-20.0],
        [pv.bottomAnchor constraintEqualToAnchor:alert.view.bottomAnchor constant:-58.0],
        [pv.heightAnchor constraintEqualToConstant:4.0]
    ]];

    self.progressView = pv;
}

- (void)URLSession:(NSURLSession *)session
      downloadTask:(NSURLSessionDownloadTask *)downloadTask
      didWriteData:(int64_t)bytesWritten
 totalBytesWritten:(int64_t)totalBytesWritten
totalBytesExpectedToWrite:(int64_t)totalBytesExpectedToWrite {
    dispatch_async(dispatch_get_main_queue(), ^{
        [self attachProgressViewIfNeeded];
        UIAlertController *alert = self.alertController;
        if (!alert) return;

        double receivedMB = (double)totalBytesWritten / 1048576.0;
        if (totalBytesExpectedToWrite > 0) {
            double frac = (double)totalBytesWritten / (double)totalBytesExpectedToWrite;
            if (frac < 0.0) frac = 0.0;
            if (frac > 1.0) frac = 1.0;
            [self.progressView setProgress:(float)frac animated:YES];
            double totalMB = (double)totalBytesExpectedToWrite / 1048576.0;
            alert.message = [NSString stringWithFormat:@"%.1f%%  (%.2f MB / %.2f MB)\n\n",
                             frac * 100.0, receivedMB, totalMB];
        } else {
            alert.message = [NSString stringWithFormat:@"%.2f MB\n\n", receivedMB];
        }
    });
}

- (void)URLSession:(NSURLSession *)session
      downloadTask:(NSURLSessionDownloadTask *)downloadTask
didFinishDownloadingToURL:(NSURL *)location {
    NSString *tmpPath = [NSTemporaryDirectory() stringByAppendingPathComponent:@"tmp.ipa"];
    NSFileManager *fm = [NSFileManager defaultManager];
    [fm removeItemAtPath:tmpPath error:nil];

    BOOL moved = [fm moveItemAtPath:location.path toPath:tmpPath error:nil];
    self.finishedMovingFile = moved;
    self.downloadedFilePath = moved ? tmpPath : nil;
}

- (void)URLSession:(NSURLSession *)session
              task:(NSURLSessionTask *)task
didCompleteWithError:(NSError *)error {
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
        TSRemoteDownloadDelegate *delegate = [[TSRemoteDownloadDelegate alloc] init];
        delegate.completion = completion;

        NSURLSessionConfiguration *config = [NSURLSessionConfiguration defaultSessionConfiguration];
        NSURLSession *session = [NSURLSession sessionWithConfiguration:config delegate:delegate delegateQueue:nil];
        NSURLSessionDownloadTask *task = [session downloadTaskWithRequest:request];

        Class presentationCls = objc_getClass("TSPresentationDelegate");
        NSString *title = TSLoc(@"DOWNLOADING", @"Downloading...");
        [presentationCls startActivity:title withCancelHandler:^{
            [task cancel];
            [session invalidateAndCancel];
        }];

        [delegate attachProgressViewIfNeeded];
        [task resume];
    });
}
