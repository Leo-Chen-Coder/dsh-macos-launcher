#import <Cocoa/Cocoa.h>
#import <WebKit/WebKit.h>

@interface DSHAppDelegate : NSObject <NSApplicationDelegate>
@property(nonatomic, strong) NSWindow *window;
@property(nonatomic, strong) WKWebView *webView;
@property(nonatomic, strong) NSTextField *statusLabel;
@property(nonatomic, strong) NSProgressIndicator *spinner;
@end

@implementation DSHAppDelegate

- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    (void)notification;
    [NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];
    [self buildWindow];
    [NSApp activateIgnoringOtherApps:YES];
    [self startServer];
}

- (void)buildWindow {
    NSRect frame = NSMakeRect(0, 0, 1180, 780);
    self.window = [[NSWindow alloc]
        initWithContentRect:frame
                  styleMask:(NSWindowStyleMaskTitled |
                             NSWindowStyleMaskClosable |
                             NSWindowStyleMaskMiniaturizable |
                             NSWindowStyleMaskResizable)
                    backing:NSBackingStoreBuffered
                      defer:NO];
    self.window.title = @"DeepSeek Harness";
    self.window.minSize = NSMakeSize(760, 520);
    [self.window center];

    NSView *content = self.window.contentView;
    self.statusLabel = [NSTextField labelWithString:@"正在启动 DSH 服务…"];
    self.statusLabel.font = [NSFont systemFontOfSize:15 weight:NSFontWeightMedium];
    self.statusLabel.alignment = NSTextAlignmentCenter;
    self.statusLabel.translatesAutoresizingMaskIntoConstraints = NO;

    self.spinner = [[NSProgressIndicator alloc] initWithFrame:NSZeroRect];
    self.spinner.style = NSProgressIndicatorStyleSpinning;
    self.spinner.controlSize = NSControlSizeRegular;
    self.spinner.translatesAutoresizingMaskIntoConstraints = NO;
    [self.spinner startAnimation:nil];

    [content addSubview:self.statusLabel];
    [content addSubview:self.spinner];
    [NSLayoutConstraint activateConstraints:@[
        [self.spinner.centerXAnchor constraintEqualToAnchor:content.centerXAnchor],
        [self.spinner.centerYAnchor constraintEqualToAnchor:content.centerYAnchor constant:-18],
        [self.statusLabel.topAnchor constraintEqualToAnchor:self.spinner.bottomAnchor constant:14],
        [self.statusLabel.centerXAnchor constraintEqualToAnchor:content.centerXAnchor]
    ]];
    [self.window makeKeyAndOrderFront:nil];
}

- (void)startServer {
    NSString *script = [[NSBundle mainBundle] pathForResource:@"dsh-app" ofType:@"sh"];
    if (script.length == 0) {
        [self showStartupError:@"App 内缺少 dsh-app.sh。"];
        return;
    }

    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSTask *task = [[NSTask alloc] init];
        task.launchPath = @"/bin/bash";
        task.arguments = @[script];
        @try {
            [task launch];
            [task waitUntilExit];
        } @catch (NSException *exception) {
            dispatch_async(dispatch_get_main_queue(), ^{
                [self showStartupError:exception.reason ?: @"无法启动服务。"];
            });
            return;
        }

        int status = task.terminationStatus;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (status == 0) {
                [self showWebApp];
            } else {
                NSString *message = [NSString stringWithFormat:
                    @"DSH 服务启动失败（退出码 %d）。请查看 ~/.dsh/dsh-web.log。", status];
                [self showStartupError:message];
            }
        });
    });
}

- (void)showWebApp {
    NSDictionary<NSString *, NSString *> *environment = NSProcessInfo.processInfo.environment;
    NSString *stateDirectory = environment[@"DSH_STATE_DIR"];
    if (stateDirectory.length == 0) {
        stateDirectory = [NSHomeDirectory() stringByAppendingPathComponent:@".dsh"];
    }
    NSString *portFile = environment[@"DSH_PORTFILE"];
    if (portFile.length == 0) {
        portFile = [stateDirectory stringByAppendingPathComponent:@"dsh-web.port"];
    }
    NSString *port = [NSString stringWithContentsOfFile:portFile
                                               encoding:NSUTF8StringEncoding
                                                  error:nil];
    port = [port stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSCharacterSet *nonDigits = NSCharacterSet.decimalDigitCharacterSet.invertedSet;
    NSInteger portNumber = port.integerValue;
    if (port.length == 0 || [port rangeOfCharacterFromSet:nonDigits].location != NSNotFound ||
        portNumber < 1 || portNumber > 65535) {
        [self showStartupError:@"无法读取 DSH 服务的实际端口。"];
        return;
    }
    self.window.title = [NSString stringWithFormat:@"DeepSeek Harness · 端口 %@", port];

    WKWebViewConfiguration *configuration = [[WKWebViewConfiguration alloc] init];
    configuration.websiteDataStore = [WKWebsiteDataStore defaultDataStore];

    self.webView = [[WKWebView alloc] initWithFrame:self.window.contentView.bounds
                                      configuration:configuration];
    self.webView.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    [self.spinner removeFromSuperview];
    [self.statusLabel removeFromSuperview];
    [self.window.contentView addSubview:self.webView];

    NSString *address = [NSString stringWithFormat:@"http://127.0.0.1:%@/", port];
    [self.webView loadRequest:[NSURLRequest requestWithURL:[NSURL URLWithString:address]]];
}

- (void)showStartupError:(NSString *)message {
    [self.spinner stopAnimation:nil];
    self.statusLabel.stringValue = @"启动失败";
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = @"DeepSeek Harness 无法启动";
    alert.informativeText = message;
    [alert addButtonWithTitle:@"退出"];
    [alert beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse response) {
        (void)response;
        [NSApp terminate:nil];
    }];
}

- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)sender {
    (void)sender;
    return YES;
}

@end

int main(int argc, const char *argv[]) {
    (void)argc;
    (void)argv;
    @autoreleasepool {
        NSApplication *application = [NSApplication sharedApplication];
        DSHAppDelegate *delegate = [[DSHAppDelegate alloc] init];
        application.delegate = delegate;
        [application run];
    }
    return 0;
}
