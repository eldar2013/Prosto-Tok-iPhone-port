#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

static NSString * const PTLogPrefix = @"[Prosto Tok]";
static NSString * const PTDefaultsSuite = @"com.prostotok.runtime";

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
@property(nonatomic, strong) UIScrollView *scrollView;
@property(nonatomic, strong) UILabel *toastLabel;
@property(nonatomic, assign) BOOL panelVisible;
@end

@implementation PTOverlayController

- (NSUserDefaults *)settings {
    return [[NSUserDefaults alloc] initWithSuiteName:PTDefaultsSuite] ?: NSUserDefaults.standardUserDefaults;
}

- (UIColor *)accent { return [UIColor colorWithRed:1 green:0.84 blue:0 alpha:1]; }
- (UILabel *)makeLabel:(NSString *)text size:(CGFloat)size weight:(UIFontWeight)weight color:(UIColor *)color {
    UILabel *label = [[UILabel alloc] init];
    label.text = text; label.textColor = color;
    label.font = [UIFont systemFontOfSize:size weight:weight];
    label.numberOfLines = 0;
    return label;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view = [[PTOverlayPassthroughView alloc] initWithFrame:CGRectZero];
    self.view.backgroundColor = UIColor.clearColor;

    self.launcher = [UIButton buttonWithType:UIButtonTypeSystem];
    self.launcher.layer.cornerRadius = 29;
    self.launcher.backgroundColor = self.accent;
    [self.launcher setTitle:@"PT" forState:UIControlStateNormal];
    [self.launcher setTitleColor:UIColor.blackColor forState:UIControlStateNormal];
    self.launcher.titleLabel.font = [UIFont boldSystemFontOfSize:18];
    self.launcher.accessibilityLabel = @"Открыть меню Prosto Tok";
    [self.launcher addTarget:self action:@selector(togglePanel) forControlEvents:UIControlEventTouchUpInside];
    UIPanGestureRecognizer *drag = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(dragLauncher:)];
    [self.launcher addGestureRecognizer:drag];
    [self.view addSubview:self.launcher];
    [self buildPanel];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat right = self.view.safeAreaInsets.right;
    CGFloat bottom = self.view.safeAreaInsets.bottom;
    NSUserDefaults *defaults = [self settings];
    BOOL hasSavedPosition = [defaults objectForKey:@"launcher.centerX"] != nil && [defaults objectForKey:@"launcher.centerY"] != nil;
    CGFloat defaultX = CGRectGetWidth(self.view.bounds) - 74 - right;
    CGFloat defaultY = CGRectGetHeight(self.view.bounds) - 84 - bottom;
    CGFloat x = hasSavedPosition ? [defaults doubleForKey:@"launcher.centerX"] - 29 : defaultX;
    CGFloat y = hasSavedPosition ? [defaults doubleForKey:@"launcher.centerY"] - 29 : defaultY;
    x = MIN(MAX(8, x), MAX(8, CGRectGetWidth(self.view.bounds) - 66));
    y = MIN(MAX(self.view.safeAreaInsets.top + 8, y), MAX(self.view.safeAreaInsets.top + 8, CGRectGetHeight(self.view.bounds) - self.view.safeAreaInsets.bottom - 66));
    self.launcher.frame = CGRectMake(x, y, 58, 58);
    self.panel.center = CGPointMake(CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds));
    self.panel.frame = CGRectMake(self.panel.frame.origin.x, self.panel.frame.origin.y,
                                  MIN(350, CGRectGetWidth(self.view.bounds) - 28),
                                  MIN(560, CGRectGetHeight(self.view.bounds) - 50));
}

- (void)showToast:(NSString *)message {
    self.toastLabel.text = message;
    self.toastLabel.hidden = NO;
    self.toastLabel.alpha = 1;
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(hideToast) object:nil];
    [self performSelector:@selector(hideToast) withObject:nil afterDelay:2.2];
}
- (void)hideToast { self.toastLabel.alpha = 0; self.toastLabel.hidden = YES; }

- (void)addSection:(NSString *)title toStack:(UIStackView *)stack {
    UILabel *label = [self makeLabel:title size:13 weight:UIFontWeightBold color:self.accent];
    [stack addArrangedSubview:label];
}

- (void)addToggle:(NSString *)title key:(NSString *)key stack:(UIStackView *)stack {
    UIStackView *row = [[UIStackView alloc] init];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.alignment = UIStackViewAlignmentCenter;
    row.spacing = 12;
    UILabel *label = [self makeLabel:title size:14 weight:UIFontWeightMedium color:UIColor.whiteColor];
    [row addArrangedSubview:label];
    UISwitch *toggle = [[UISwitch alloc] init];
    toggle.onTintColor = self.accent;
    toggle.transform = CGAffineTransformMakeScale(0.82, 0.82);
    toggle.on = NO;
    toggle.enabled = NO;
    toggle.accessibilityLabel = [title stringByAppendingString:@", функция пока не подключена"];
    toggle.accessibilityIdentifier = key;
    [row addArrangedSubview:toggle];
    [stack addArrangedSubview:row];
}

- (void)addAction:(NSString *)title detail:(NSString *)detail stack:(UIStackView *)stack action:(SEL)selector {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    button.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
    button.backgroundColor = [UIColor colorWithWhite:0.14 alpha:1];
    button.layer.cornerRadius = 11;
    button.contentEdgeInsets = UIEdgeInsetsMake(10, 12, 10, 12);
    NSString *caption = detail.length ? [NSString stringWithFormat:@"%@\n%@", title, detail] : title;
    [button setTitle:caption forState:UIControlStateNormal];
    [button setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    button.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
    button.titleLabel.numberOfLines = 0;
    [button addTarget:self action:selector forControlEvents:UIControlEventTouchUpInside];
    [stack addArrangedSubview:button];
}

- (void)buildPanel {
    self.panel = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 340, 540)];
    self.panel.backgroundColor = [UIColor colorWithRed:0.055 green:0.055 blue:0.065 alpha:0.98];
    self.panel.layer.cornerRadius = 22;
    self.panel.layer.borderWidth = 1;
    self.panel.layer.borderColor = [UIColor colorWithWhite:0.28 alpha:1].CGColor;
    self.panel.hidden = YES;
    [self.view addSubview:self.panel];

    UILabel *title = [self makeLabel:@"PROSTO TOK" size:20 weight:UIFontWeightBold color:self.accent];
    title.frame = CGRectMake(18, 14, 220, 28);
    [self.panel addSubview:title];
    UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem];
    close.frame = CGRectMake(286, 9, 40, 40);
    [close setTitle:@"✕" forState:UIControlStateNormal];
    close.tintColor = UIColor.whiteColor;
    [close addTarget:self action:@selector(togglePanel) forControlEvents:UIControlEventTouchUpInside];
    [self.panel addSubview:close];

    UILabel *subtitle = [self makeLabel:@"Настройки мода" size:12 weight:UIFontWeightRegular color:[UIColor colorWithWhite:0.7 alpha:1]];
    subtitle.frame = CGRectMake(19, 42, 250, 20);
    [self.panel addSubview:subtitle];

    self.scrollView = [[UIScrollView alloc] initWithFrame:CGRectMake(14, 70, 312, 420)];
    [self.panel addSubview:self.scrollView];
    UIStackView *stack = [[UIStackView alloc] init];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 13;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [self.scrollView addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.topAnchor constraintEqualToAnchor:self.scrollView.contentLayoutGuide.topAnchor constant:8],
        [stack.bottomAnchor constraintEqualToAnchor:self.scrollView.contentLayoutGuide.bottomAnchor constant:-8],
        [stack.leadingAnchor constraintEqualToAnchor:self.scrollView.contentLayoutGuide.leadingAnchor constant:5],
        [stack.trailingAnchor constraintEqualToAnchor:self.scrollView.contentLayoutGuide.trailingAnchor constant:-5],
        [stack.widthAnchor constraintEqualToAnchor:self.scrollView.frameLayoutGuide.widthAnchor constant:-10]
    ]];

    [self addSection:@"ЛЕНТА" toStack:stack];
    [self addToggle:@"Скрывать рекламу" key:@"feed.hideAds" stack:stack];
    [self addToggle:@"Скрывать LIVE" key:@"feed.hideLive" stack:stack];
    [self addToggle:@"Скрывать фото-публикации" key:@"feed.hidePhotos" stack:stack];
    [self addToggle:@"Скрывать видео" key:@"feed.hideVideos" stack:stack];
    [self addAction:@"Фильтр авторов и карточек" detail:@"Список исключений: будет добавлен" stack:stack action:@selector(showUnavailableFeature)];
    [self addAction:@"Фильтр по возрасту публикации" detail:@"6–168 часов: будет добавлен" stack:stack action:@selector(showUnavailableFeature)];

    [self addSection:@"РЕГИОН" toStack:stack];
    [self addAction:@"Регион TikTok" detail:[NSString stringWithFormat:@"Выбрано: %@ · нажми для выбора", [[self settings] stringForKey:@"region.name"] ?: @"Авто"] stack:stack action:@selector(showRegionPicker)];

    [self addSection:@"ПРОФИЛЬ И ОФОРМЛЕНИЕ" toStack:stack];
    [self addAction:@"Форма аватара" detail:@"Круг, квадрат, клевер, солнце, печенье" stack:stack action:@selector(showUnavailableFeature)];
    [self addToggle:@"Вращать аватары" key:@"profile.rotateAvatars" stack:stack];
    [self addAction:@"Скорость вращения" detail:@"1.00× · 1.25× · 1.75× · 2.00×" stack:stack action:@selector(showUnavailableFeature)];

    [self addSection:@"ДОПОЛНИТЕЛЬНО" toStack:stack];
    [self addAction:@"Дополнительные офлайн-варианты" detail:@"480 · 600 · 800 · 1200 · 1500 · 2400" stack:stack action:@selector(showUnavailableFeature)];
    [self addAction:@"Сохранённые комментарии" detail:@"Локальная библиотека: будет добавлена" stack:stack action:@selector(showUnavailableFeature)];
    [self addAction:@"Резервная копия настроек" detail:@"Экспорт и импорт: будет добавлен" stack:stack action:@selector(showUnavailableFeature)];
    [self addAction:@"Диагностика и журнал" detail:@"Локальная диагностика: будет добавлена" stack:stack action:@selector(showUnavailableFeature)];

    UILabel *statusFooter = [self makeLabel:@"Положение кнопки и переключатели сохраняются на устройстве. Переключатели функций TikTok пока не подключены к ленте." size:11 weight:UIFontWeightRegular color:[UIColor colorWithWhite:0.62 alpha:1]];
    [stack addArrangedSubview:statusFooter];

    [self addSection:@"АВТОРСТВО И ИСТОЧНИКИ" toStack:stack];
    UILabel *credits = [self makeLabel:@"Функциональный ориентир: SkyTok — © @nebeesny (небесный).\nProsto Tok — независимая реализация для iOS; исходный код SkyTok в модуль не включён. Проект не является официальной сборкой SkyTok и не создан его автором." size:11 weight:UIFontWeightRegular color:[UIColor colorWithWhite:0.72 alpha:1]];
    [stack addArrangedSubview:credits];

    self.toastLabel = [self makeLabel:@"" size:12 weight:UIFontWeightSemibold color:UIColor.blackColor];
    self.toastLabel.backgroundColor = self.accent;
    self.toastLabel.textAlignment = NSTextAlignmentCenter;
    self.toastLabel.layer.cornerRadius = 10;
    self.toastLabel.clipsToBounds = YES;
    self.toastLabel.hidden = YES;
    [self.view addSubview:self.toastLabel];
}

- (void)dragLauncher:(UIPanGestureRecognizer *)gesture {
    CGPoint translation = [gesture translationInView:self.view];
    CGPoint center = self.launcher.center;
    center.x += translation.x;
    center.y += translation.y;
    CGFloat half = 29;
    center.x = MIN(MAX(half + 8, center.x), CGRectGetWidth(self.view.bounds) - half - 8);
    center.y = MIN(MAX(self.view.safeAreaInsets.top + half + 8, center.y), CGRectGetHeight(self.view.bounds) - self.view.safeAreaInsets.bottom - half - 8);
    self.launcher.center = center;
    [gesture setTranslation:CGPointZero inView:self.view];
    if (gesture.state == UIGestureRecognizerStateEnded || gesture.state == UIGestureRecognizerStateCancelled) {
        NSUserDefaults *defaults = [self settings];
        [defaults setDouble:center.x forKey:@"launcher.centerX"];
        [defaults setDouble:center.y forKey:@"launcher.centerY"];
        [defaults synchronize];
        [self showToast:@"Положение кнопки сохранено"];
    }
}

- (void)toggleChanged:(UISwitch *)sender {
    [sender setOn:NO animated:YES];
    [self showToast:@"Эта настройка пока отключена"];
}
- (void)showUnavailableFeature { [self showToast:@"Эта функция пока не подключена"]; }
- (void)showRegionPicker {
    NSArray<NSDictionary *> *regions = @[
        @{@"name": @"Авто", @"iso": @"", @"mcc": @"", @"mnc": @""},
        @{@"name": @"США", @"iso": @"us", @"mcc": @"310", @"mnc": @"260"},
        @{@"name": @"Великобритания", @"iso": @"gb", @"mcc": @"234", @"mnc": @"15"},
        @{@"name": @"Германия", @"iso": @"de", @"mcc": @"262", @"mnc": @"01"},
        @{@"name": @"Франция", @"iso": @"fr", @"mcc": @"208", @"mnc": @"01"},
        @{@"name": @"Нидерланды", @"iso": @"nl", @"mcc": @"204", @"mnc": @"04"},
        @{@"name": @"Япония", @"iso": @"jp", @"mcc": @"440", @"mnc": @"10"},
        @{@"name": @"Южная Корея", @"iso": @"kr", @"mcc": @"450", @"mnc": @"05"},
        @{@"name": @"Канада", @"iso": @"ca", @"mcc": @"302", @"mnc": @"720"},
        @{@"name": @"Австралия", @"iso": @"au", @"mcc": @"505", @"mnc": @"01"},
        @{@"name": @"Сингапур", @"iso": @"sg", @"mcc": @"525", @"mnc": @"01"}
    ];
    UIAlertController *picker = [UIAlertController alertControllerWithTitle:@"Регион TikTok"
        message:@"Профиль сохранится локально. Применение к запросам TikTok будет подключено после проверки точек перехвата."
        preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSDictionary *region in regions) {
        [picker addAction:[UIAlertAction actionWithTitle:region[@"name"] style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
            NSUserDefaults *defaults = [self settings];
            [defaults setObject:region[@"name"] forKey:@"region.name"];
            [defaults setObject:region[@"iso"] forKey:@"region.iso"];
            [defaults setObject:region[@"mcc"] forKey:@"region.mcc"];
            [defaults setObject:region[@"mnc"] forKey:@"region.mnc"];
            [defaults synchronize];
            [self showToast:[NSString stringWithFormat:@"Профиль %@ сохранён, но ещё не применяется", region[@"name"]]];
        }]];
    }
    [picker addAction:[UIAlertAction actionWithTitle:@"Отмена" style:UIAlertActionStyleCancel handler:nil]];
    UIPopoverPresentationController *popover = picker.popoverPresentationController;
    popover.sourceView = self.panel;
    popover.sourceRect = CGRectMake(CGRectGetMidX(self.panel.bounds), CGRectGetMidY(self.panel.bounds), 1, 1);
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)togglePanel {
    self.panelVisible = !self.panelVisible;
    self.panel.hidden = !self.panelVisible;
    self.launcher.hidden = self.panelVisible;
    if (self.panelVisible) {
        self.toastLabel.frame = CGRectMake(20, CGRectGetHeight(self.view.bounds) - 64, CGRectGetWidth(self.view.bounds) - 40, 38);
    }
}
@end

static UIWindow *PTOverlayWindow;

static void ProstoTokInstallOverlay(void) {
    UIApplication *application = UIApplication.sharedApplication;
    if (@available(iOS 13.0, *)) {
        UIWindowScene *activeScene = nil;
        for (UIScene *scene in application.connectedScenes) {
            if (scene.activationState == UISceneActivationStateForegroundActive && [scene isKindOfClass:UIWindowScene.class]) {
                activeScene = (UIWindowScene *)scene; break;
            }
        }
        if (!activeScene) { NSLog(@"%@ no foreground UIWindowScene; overlay not installed", PTLogPrefix); return; }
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
