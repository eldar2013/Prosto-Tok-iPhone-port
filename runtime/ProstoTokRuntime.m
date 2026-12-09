#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

static NSString * const PTLogPrefix = @"[Prosto Tok]";

@interface PTOverlayPassthroughView : UIView
@end
@implementation PTOverlayPassthroughView
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *hit = [super hitTest:point withEvent:event];
    return hit == self ? nil : hit;
}
@end

@interface PTOverlayController : UIViewController
@property(nonatomic, strong) UIButton *launcher;
@property(nonatomic, strong) UIView *panel;
@property(nonatomic, assign) BOOL panelVisible;
@end

@implementation PTOverlayController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view = [[PTOverlayPassthroughView alloc] initWithFrame:CGRectZero];
    self.view.backgroundColor = UIColor.clearColor;

    self.launcher = [UIButton buttonWithType:UIButtonTypeSystem];
    self.launcher.frame = CGRectMake(0, 0, 58, 58);
    self.launcher.layer.cornerRadius = 29;
    self.launcher.backgroundColor = [UIColor colorWithRed:1 green:0.84 blue:0 alpha:1];
    [self.launcher setTitle:@"PT" forState:UIControlStateNormal];
    [self.launcher setTitleColor:UIColor.blackColor forState:UIControlStateNormal];
    self.launcher.titleLabel.font = [UIFont boldSystemFontOfSize:18];
    self.launcher.accessibilityLabel = @"Открыть меню Prosto Tok";
    [self.launcher addTarget:self action:@selector(togglePanel) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.launcher];
    [self buildPanel];
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat bottom = self.view.safeAreaInsets.bottom;
    CGFloat right = self.view.safeAreaInsets.right;
    self.launcher.frame = CGRectMake(CGRectGetWidth(self.view.bounds) - 74 - right,
                                     CGRectGetHeight(self.view.bounds) - 84 - bottom, 58, 58);
    self.panel.center = CGPointMake(CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds));
}
- (UILabel *)makeLabel:(NSString *)text size:(CGFloat)size weight:(UIFontWeight)weight color:(UIColor *)color {
    UILabel *label = [[UILabel alloc] init];
    label.text = text;
    label.textColor = color;
    label.font = [UIFont systemFontOfSize:size weight:weight];
    label.numberOfLines = 0;
    return label;
}
- (void)buildPanel {
    self.panel = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, 390)];
    self.panel.backgroundColor = [UIColor colorWithRed:0.075 green:0.075 blue:0.085 alpha:0.98];
    self.panel.layer.cornerRadius = 22;
    self.panel.layer.borderWidth = 1;
    self.panel.layer.borderColor = [UIColor colorWithWhite:0.28 alpha:1].CGColor;
    self.panel.hidden = YES;
    [self.view addSubview:self.panel];

    UILabel *title = [self makeLabel:@"PROSTO TOK" size:20 weight:UIFontWeightBold
                               color:[UIColor colorWithRed:1 green:0.84 blue:0 alpha:1]];
    title.frame = CGRectMake(20, 18, 220, 28);
    [self.panel addSubview:title];

    UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem];
    close.frame = CGRectMake(270, 14, 34, 34);
    [close setTitle:@"✕" forState:UIControlStateNormal];
    close.tintColor = UIColor.whiteColor;
    [close addTarget:self action:@selector(togglePanel) forControlEvents:UIControlEventTouchUpInside];
    [self.panel addSubview:close];

    UILabel *subtitle = [self makeLabel:@"Меню мода" size:13 weight:UIFontWeightRegular
                                  color:[UIColor colorWithWhite:0.72 alpha:1]];
    subtitle.frame = CGRectMake(20, 49, 260, 20);
    [self.panel addSubview:subtitle];

    UIView *line = [[UIView alloc] initWithFrame:CGRectMake(20, 80, 280, 1)];
    line.backgroundColor = [UIColor colorWithWhite:0.25 alpha:1];
    [self.panel addSubview:line];

    NSArray<NSString *> *features = @[@"Подмена региона", @"Фильтр рекламы",
                                      @"Загрузка видео", @"Настройки приватности"];
    CGFloat y = 98;
    for (NSString *feature in features) {
        UILabel *name = [self makeLabel:feature size:15 weight:UIFontWeightMedium color:UIColor.whiteColor];
        name.frame = CGRectMake(20, y, 190, 24);
        [self.panel addSubview:name];
        UILabel *status = [self makeLabel:@"В разработке" size:11 weight:UIFontWeightMedium
                                    color:[UIColor colorWithWhite:0.58 alpha:1]];
        status.textAlignment = NSTextAlignmentRight;
        status.frame = CGRectMake(205, y, 95, 24);
        [self.panel addSubview:status];
        y += 48;
    }

    UIView *separator = [[UIView alloc] initWithFrame:CGRectMake(20, 300, 280, 1)];
    separator.backgroundColor = [UIColor colorWithWhite:0.25 alpha:1];
    [self.panel addSubview:separator];
    UILabel *notice = [self makeLabel:@"Runtime загружен. Функции появятся после реализации и проверки на совместимой версии TikTok."
                                 size:12 weight:UIFontWeightRegular color:[UIColor colorWithWhite:0.72 alpha:1]];
    notice.frame = CGRectMake(20, 314, 280, 58);
    [self.panel addSubview:notice];
}
- (void)togglePanel {
    self.panelVisible = !self.panelVisible;
    self.panel.hidden = !self.panelVisible;
    self.launcher.hidden = self.panelVisible;
}
@end

static UIWindow *PTOverlayWindow;

static void ProstoTokInstallOverlay(void) {
    UIApplication *application = UIApplication.sharedApplication;
    if (@available(iOS 13.0, *)) {
        UIWindowScene *activeScene = nil;
        for (UIScene *scene in application.connectedScenes) {
            if (scene.activationState == UISceneActivationStateForegroundActive &&
                [scene isKindOfClass:UIWindowScene.class]) {
                activeScene = (UIWindowScene *)scene;
                break;
            }
        }
        if (!activeScene) {
            NSLog(@"%@ no foreground UIWindowScene; overlay not installed", PTLogPrefix);
            return;
        }
        PTOverlayWindow = [[UIWindow alloc] initWithWindowScene:activeScene];
        PTOverlayWindow.frame = activeScene.coordinateSpace.bounds;
        PTOverlayWindow.windowLevel = UIWindowLevelAlert - 1;
        PTOverlayWindow.backgroundColor = UIColor.clearColor;
        PTOverlayWindow.rootViewController = [[PTOverlayController alloc] init];
        PTOverlayWindow.hidden = NO;
        NSLog(@"%@ runtime menu overlay installed", PTLogPrefix);
    }
}

__attribute__((constructor))
static void ProstoTokRuntimeInitialize(void) {
    @autoreleasepool {
        if (![NSBundle.mainBundle.bundleIdentifier isEqualToString:@"com.zhiliaoapp.musically"]) return;
        dispatch_async(dispatch_get_main_queue(), ^{ ProstoTokInstallOverlay(); });
    }
}
