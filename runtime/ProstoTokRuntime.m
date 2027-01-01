// Prosto Tok for iOS — runtime modification layer for TikTok 48.2.0.
// Independent implementation. Hook class/selector names were verified as
// reference points from the supplied SkyTok source (47.5.0) and must still be
// confirmed at runtime on 48.2.0; every hook is optional and logs a miss.
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <math.h>
#import <stdarg.h>

static NSString * const PTDefaultsSuite = @"com.prostotok.runtime";
static NSString * const PTDidChangeNotification = @"PTDidChangeNotification";
static NSString * const PTTargetVersion = @"48.2.0";
static NSString * const PTTargetBuild = @"482034";

static NSObject *PTLockObject(void) {
    static NSObject *lock;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ lock = [NSObject new]; });
    return lock;
}

static UIColor *PTAccent(void) {
    return [UIColor colorWithRed:1.0 green:0.8392156863 blue:0.0 alpha:1.0]; // #FFD600
}
static UIColor *PTGraphite(void) {
    return [UIColor colorWithRed:0.0549019608 green:0.0549019608 blue:0.0666666667 alpha:1.0];
}
static UIColor *PTCard(void) {
    return [UIColor colorWithRed:0.1098039216 green:0.1098039216 blue:0.1254901961 alpha:1.0];
}
static UIColor *PTMuted(void) {
    return [UIColor colorWithWhite:0.62 alpha:1.0];
}

static NSUserDefaults *PTDefaults(void) {
    return [[NSUserDefaults alloc] initWithSuiteName:PTDefaultsSuite] ?: NSUserDefaults.standardUserDefaults;
}
static BOOL PTBool(NSString *key) { return [PTDefaults() boolForKey:key]; }
static void PTSetBool(NSString *key, BOOL value) {
    NSUserDefaults *d = PTDefaults();
    [d setBool:value forKey:key];
    [d synchronize];
}
static NSInteger PTInteger(NSString *key) { return [PTDefaults() integerForKey:key]; }
static void PTSetInteger(NSString *key, NSInteger value) {
    NSUserDefaults *d = PTDefaults();
    [d setInteger:value forKey:key];
    [d synchronize];
}
static NSString *PTString(NSString *key) {
    id v = [PTDefaults() objectForKey:key];
    return [v isKindOfClass:NSString.class] ? v : @"";
}
static void PTSetString(NSString *key, NSString *value) {
    NSUserDefaults *d = PTDefaults();
    if (value.length) [d setObject:value forKey:key]; else [d removeObjectForKey:key];
    [d synchronize];
}

// ---------------------------------------------------------------------------
// Local diagnostics
// ---------------------------------------------------------------------------

static NSString *PTLogPath(void) {
    NSArray *dirs = NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES);
    NSString *dir = [dirs.firstObject stringByAppendingPathComponent:@"ProstoTok"];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    return [dir stringByAppendingPathComponent:@"diagnostics.log"];
}

static void PTLog(NSString *format, ...) {
    va_list args;
    va_start(args, format);
    NSString *message = [[NSString alloc] initWithFormat:format arguments:args];
    va_end(args);
    NSLog(@"[Prosto Tok] %@", message);
    NSObject *lock = PTLockObject();
    @synchronized (lock) {
        NSString *path = PTLogPath();
        NSFileManager *fm = NSFileManager.defaultManager;
        NSNumber *size = nil;
        if ([fm fileExistsAtPath:path]) {
            NSDictionary *attrs = [fm attributesOfItemAtPath:path error:nil];
            if (attrs) size = attrs[NSFileSize];
        }
        if (size && size.unsignedLongLongValue > 262144) [fm removeItemAtPath:path error:nil];
        NSDateFormatter *df = [NSDateFormatter new];
        df.dateFormat = @"HH:mm:ss";
        NSString *line = [NSString stringWithFormat:@"[%@] %@\n", [df stringFromDate:NSDate.date], message];
        NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:path];
        if (!fh) {
            [line writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:nil];
        } else {
            @try { [fh seekToEndOfFile]; [fh writeData:[line dataUsingEncoding:NSUTF8StringEncoding]]; [fh closeFile]; }
            @catch (__unused NSException *e) {}
        }
    }
}

static NSString *PTLogText(void) {
    NSObject *lock = PTLockObject();
    @synchronized (lock) {
        NSString *text = [NSString stringWithContentsOfFile:PTLogPath() encoding:NSUTF8StringEncoding error:nil];
        if (!text.length) return @"Журнал пуст.";
        if (text.length > 60000) return [text substringFromIndex:text.length - 60000];
        return text;
    }
}
static void PTClearLog(void) {
    NSObject *lock = PTLockObject();
    @synchronized (lock) {
        [@"" writeToFile:PTLogPath() atomically:YES encoding:NSUTF8StringEncoding error:nil];
    }
}

static NSMutableArray<NSString *> *PTHookLines(void) {
    static NSMutableArray *lines;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ lines = [NSMutableArray array]; });
    return lines;
}
static void PTRecordHook(NSString *name, BOOL ok, NSString *detail) {
    NSString *line = [NSString stringWithFormat:@"%@  %@%@", ok ? @"OK  " : @"MISS", name,
                      detail.length ? [NSString stringWithFormat:@" — %@", detail] : @""];
    NSObject *lock = PTLockObject();
    @synchronized (lock) { [PTHookLines() addObject:line]; }
    PTLog(@"[hook] %@", line);
}
static NSString *PTHookStatusText(void) {
    NSObject *lock = PTLockObject();
    @synchronized (lock) {
        NSMutableArray<NSString *> *lines = PTHookLines();
        return lines.count ? [lines componentsJoinedByString:@"\n"] : @"Хуки ещё не устанавливались.";
    }
}

// ---------------------------------------------------------------------------
// Runtime hook helper (no Logos / MobileSubstrate dependency)
// ---------------------------------------------------------------------------

static BOOL PTSwizzle(NSString *className, NSString *selectorName, IMP replacement, IMP *original, BOOL classMethod) {
    NSString *label = [NSString stringWithFormat:@"%@ %@%@", className, classMethod ? @"+" : @"-", selectorName];
    Class cls = NSClassFromString(className);
    if (!cls) { PTRecordHook(label, NO, @"класс не найден"); return NO; }
    Class target = classMethod ? object_getClass(cls) : cls;
    SEL sel = NSSelectorFromString(selectorName);
    Method inherited = class_getInstanceMethod(target, sel);
    if (!inherited) { PTRecordHook(label, NO, @"метод не найден"); return NO; }

    Method own = NULL;
    unsigned int count = 0;
    Method *list = class_copyMethodList(target, &count);
    for (unsigned int i = 0; i < count; i++) {
        if (method_getName(list[i]) == sel) { own = list[i]; break; }
    }
    if (list) free(list);

    if (own) {
        IMP current = method_getImplementation(own);
        if (current == replacement) { PTRecordHook(label, YES, @"уже установлен"); return YES; }
        if (*original && *original != current) { PTRecordHook(label, NO, @"конфликт реализации"); return NO; }
        if (!*original) *original = current;
        method_setImplementation(own, replacement);
    } else {
        IMP old = method_getImplementation(inherited);
        if (*original && *original != old) { PTRecordHook(label, NO, @"конфликт реализации"); return NO; }
        if (!*original) *original = old;
        if (!class_addMethod(target, sel, replacement, method_getTypeEncoding(inherited))) {
            PTRecordHook(label, NO, @"не удалось добавить метод"); return NO;
        }
    }
    PTRecordHook(label, YES, @"");
    return YES;
}

// ---------------------------------------------------------------------------
// Feed filters
// ---------------------------------------------------------------------------

static id PTValue(id obj, NSString *key) {
    if (!obj || !key.length) return nil;
    @try { return [obj valueForKey:key]; } @catch (__unused NSException *e) { return nil; }
}
static BOOL PTBoolValue(id obj, NSString *key) {
    id v = PTValue(obj, key);
    return [v respondsToSelector:@selector(boolValue)] ? [v boolValue] : NO;
}
static NSInteger PTIntValue(id obj, NSString *key) {
    id v = PTValue(obj, key);
    return [v respondsToSelector:@selector(integerValue)] ? [v integerValue] : 0;
}

static NSSet<NSString *> *PTTokenSet(NSString *text, BOOL lowercase) {
    NSMutableSet *set = [NSMutableSet set];
    for (NSString *part in [text componentsSeparatedByCharactersInSet:
                            [NSCharacterSet characterSetWithCharactersInString:@",;\n\r\t "]]) {
        NSString *t = [part stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        while ([t hasPrefix:@"@"]) t = [t substringFromIndex:1];
        if (!t.length) continue;
        [set addObject:lowercase ? t.lowercaseString : t];
    }
    return set;
}

static BOOL PTIsAd(id obj) {
    if (PTBoolValue(obj, @"isAds") || PTBoolValue(obj, @"isAdsOrPseudoAds")) return YES;
    id tag = PTValue(obj, @"promoteTagInfo");
    return tag && PTBoolValue(tag, @"isPromoteAdLabel");
}
static BOOL PTIsLive(id obj) {
    if (PTBoolValue(obj, @"isLive")) return YES;
    if (PTIntValue(obj, @"awemeType") == 101) return YES;
    if (PTIntValue(obj, @"liveId") != 0) return YES;
    return PTValue(obj, @"roomFeedCellStruct") != nil;
}
static BOOL PTIsPhoto(id obj) {
    if (PTValue(obj, @"photoModeImageInfo") != nil) return YES;
    if (PTIntValue(obj, @"awemeType") == 150) return YES;
    id images = PTValue(obj, @"images");
    if ([images isKindOfClass:NSArray.class] && [(NSArray *)images count]) return YES;
    return NO;
}
static BOOL PTIsVideo(id obj) {
    if (PTIsPhoto(obj)) return NO;
    if (PTBoolValue(obj, @"isLive")) return NO;
    if (PTIntValue(obj, @"awemeType") == 0) return YES;
    return PTValue(obj, @"video") != nil && PTIntValue(obj, @"awemeType") != 101;
}
static NSSet<NSString *> *PTAuthorTokens(id obj) {
    NSMutableSet *set = [NSMutableSet set];
    id author = PTValue(obj, @"author");
    if (!author) return set;
    for (NSString *k in @[@"uniqueID", @"customID", @"uniqueId", @"uid", @"shortID", @"secUid"]) {
        id v = PTValue(author, k);
        if ([v isKindOfClass:NSString.class] && [(NSString *)v length]) [set addObject:[(NSString *)v lowercaseString]];
        else if ([v isKindOfClass:NSNumber.class]) [set addObject:[[(NSNumber *)v stringValue] lowercaseString]];
    }
    return set;
}
static BOOL PTIsMine(id obj) {
    NSString *uid = PTString(@"feed.myUID");
    if (!uid.length) return NO;
    return [PTAuthorTokens(obj) containsObject:uid.lowercaseString];
}
static BOOL PTShouldHideFeedItem(id obj) {
    NSString *cn = NSStringFromClass(object_getClass(obj));
    if (![cn isEqualToString:@"AWEAwemeModel"] && ![cn containsString:@"Aweme"]) return NO;
    if (PTBool(@"feed.hideAds") && PTIsAd(obj)) return YES;
    if (PTIsMine(obj)) return NO;
    if (PTBool(@"feed.hideLive") && PTIsLive(obj)) return YES;
    if (PTIsLive(obj)) return NO;
    if (PTBool(@"feed.hidePhotos") && PTIsPhoto(obj)) return YES;
    if (PTBool(@"feed.hideVideos") && PTIsVideo(obj)) return YES;

    NSSet *blockedAuthors = PTTokenSet(PTString(@"feed.authors"), YES);
    if (blockedAuthors.count) {
        for (NSString *t in PTAuthorTokens(obj)) if ([blockedAuthors containsObject:t]) return YES;
    }
    NSSet *blockedCards = PTTokenSet(PTString(@"feed.cards"), NO);
    if (blockedCards.count) {
        for (NSString *k in @[@"recommendCardType", @"cardType", @"componentType"]) {
            id v = PTValue(obj, k);
            if ([v respondsToSelector:@selector(stringValue)] && [blockedCards containsObject:[v stringValue]]) return YES;
        }
    }
    NSInteger maxHours = PTInteger(@"feed.maxAgeHours");
    if (maxHours > 0 && !PTIsLive(obj)) {
        id raw = PTValue(obj, @"createTime") ?: PTValue(obj, @"create_time");
        double created = [raw respondsToSelector:@selector(doubleValue)] ? [raw doubleValue] : 0;
        if (created > 100000000000.0) created /= 1000.0;
        if (created > 0) {
            double age = [[NSDate date] timeIntervalSince1970] - created;
            if (age > maxHours * 3600.0) return YES;
        }
    }
    return NO;
}

static NSArray *PTFilterFeed(NSArray *list) {
    if (![list isKindOfClass:NSArray.class] || list.count == 0) return list;
    NSMutableArray *kept = [NSMutableArray arrayWithCapacity:list.count];
    NSUInteger removed = 0;
    for (id item in list) {
        @try {
            if (PTShouldHideFeedItem(item)) { removed++; continue; }
        } @catch (__unused NSException *e) {}
        [kept addObject:item];
    }
    if (!removed) return list;
    static int logged;
    if (logged < 12) { logged++; PTLog(@"feed: скрыто %lu из %lu", (unsigned long)removed, (unsigned long)list.count); }
    return kept;
}

static IMP gOrigAweResponseSetList, gOrigFeedBaseSetList, gOrigFeedDataSetList;
static void PTAweResponseSetList(id self, SEL _cmd, NSArray *list) {
    if (gOrigAweResponseSetList) ((void (*)(id, SEL, NSArray *))gOrigAweResponseSetList)(self, _cmd, PTFilterFeed(list));
}
static void PTFeedBaseSetList(id self, SEL _cmd, NSArray *list) {
    if (gOrigFeedBaseSetList) ((void (*)(id, SEL, NSArray *))gOrigFeedBaseSetList)(self, _cmd, PTFilterFeed(list));
}
static void PTFeedDataSetList(id self, SEL _cmd, NSArray *list) {
    if (gOrigFeedDataSetList) ((void (*)(id, SEL, NSArray *))gOrigFeedDataSetList)(self, _cmd, PTFilterFeed(list));
}

// ---------------------------------------------------------------------------
// Region profile (client-visible locale / time zone / carrier metadata only)
// ---------------------------------------------------------------------------

static NSArray<NSDictionary *> *PTRegionTable(void) {
    static NSArray *table;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        table = @[
            @{@"name":@"Авто", @"code":@"", @"mcc":@"", @"mnc":@"", @"tz":@""},
            @{@"name":@"США", @"code":@"US", @"mcc":@"310", @"mnc":@"410", @"tz":@"America/New_York"},
            @{@"name":@"Великобритания", @"code":@"GB", @"mcc":@"234", @"mnc":@"30", @"tz":@"Europe/London"},
            @{@"name":@"Германия", @"code":@"DE", @"mcc":@"262", @"mnc":@"01", @"tz":@"Europe/Berlin"},
            @{@"name":@"Франция", @"code":@"FR", @"mcc":@"208", @"mnc":@"01", @"tz":@"Europe/Paris"},
            @{@"name":@"Нидерланды", @"code":@"NL", @"mcc":@"204", @"mnc":@"08", @"tz":@"Europe/Amsterdam"},
            @{@"name":@"Япония", @"code":@"JP", @"mcc":@"440", @"mnc":@"10", @"tz":@"Asia/Tokyo"},
            @{@"name":@"Южная Корея", @"code":@"KR", @"mcc":@"450", @"mnc":@"05", @"tz":@"Asia/Seoul"},
            @{@"name":@"Канада", @"code":@"CA", @"mcc":@"302", @"mnc":@"220", @"tz":@"America/Toronto"},
            @{@"name":@"Австралия", @"code":@"AU", @"mcc":@"505", @"mnc":@"01", @"tz":@"Australia/Sydney"},
            @{@"name":@"Сингапур", @"code":@"SG", @"mcc":@"525", @"mnc":@"01", @"tz":@"Asia/Singapore"},
            @{@"name":@"Казахстан", @"code":@"KZ", @"mcc":@"401", @"mnc":@"01", @"tz":@"Asia/Almaty"}
        ];
    });
    return table;
}
static NSString *PTFlag(NSString *code) {
    if (code.length != 2) return @"";
    NSString *u = code.uppercaseString;
    unichar a = [u characterAtIndex:0], b = [u characterAtIndex:1];
    if (a < 'A' || a > 'Z' || b < 'A' || b > 'Z') return @"";
    unichar chars[4] = {0xD83C, (unichar)(0xDDE6 + (a - 'A')), 0xD83C, (unichar)(0xDDE6 + (b - 'A'))};
    return [NSString stringWithCharacters:chars length:4];
}
static NSInteger PTRegionIndex(void) {
    NSInteger i = PTInteger(@"region.index");
    NSArray *regions = PTRegionTable();
    NSInteger max = (NSInteger)regions.count - 1;
    return i < 0 ? 0 : (i > max ? max : i);
}
static NSDictionary *PTRegionInfo(void) {
    NSArray *regions = PTRegionTable();
    return regions[(NSUInteger)PTRegionIndex()];
}
static BOOL PTRegionActive(void) { return PTBool(@"region.enabled") && PTRegionIndex() > 0; }
static NSString *PTRegionDisplayName(void) {
    NSDictionary *r = PTRegionInfo();
    NSString *code = r[@"code"];
    return code.length ? [NSString stringWithFormat:@"%@ %@", PTFlag(code), r[@"name"]] : @"Авто";
}
static NSLocale *PTRegionLocale(void) {
    NSDictionary *region = PTRegionInfo();
    NSString *code = region[@"code"];
    NSArray *preferred = [NSUserDefaults.standardUserDefaults objectForKey:@"AppleLanguages"];
    NSString *lang = [preferred isKindOfClass:NSArray.class] ? preferred.firstObject : nil;
    if (![lang isKindOfClass:NSString.class] || !lang.length) lang = @"en";
    NSRange cut = [lang rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"-_"]];
    if (cut.location != NSNotFound) lang = [lang substringToIndex:cut.location];
    if (!lang.length) lang = @"en";
    return [[NSLocale alloc] initWithLocaleIdentifier:[NSString stringWithFormat:@"%@_%@", lang, code]];
}

static IMP gOrigLocaleCurrent;
static IMP gOrigLocaleAuto;
static IMP gOrigSystemTZ;
static IMP gOrigLocalTZ;
static IMP gOrigCarrierMCC;
static IMP gOrigCarrierMNC;
static IMP gOrigCarrierISO;
static IMP gOrigCarrierName;

static id PTLocaleCurrent(id self, SEL _cmd) {
    if (PTRegionActive()) return PTRegionLocale();
    return gOrigLocaleCurrent ? ((id (*)(id, SEL))gOrigLocaleCurrent)(self, _cmd) : nil;
}
static id PTLocaleAuto(id self, SEL _cmd) {
    if (PTRegionActive()) return PTRegionLocale();
    return gOrigLocaleAuto ? ((id (*)(id, SEL))gOrigLocaleAuto)(self, _cmd) : nil;
}
static NSTimeZone *PTRegionTimeZone(void) {
    NSDictionary *region = PTRegionInfo();
    return [NSTimeZone timeZoneWithName:region[@"tz"]] ?: [NSTimeZone timeZoneWithName:@"America/New_York"];
}
static NSTimeZone *PTTimeZoneSystem(id self, SEL _cmd) {
    if (PTRegionActive()) return PTRegionTimeZone();
    return gOrigSystemTZ ? ((NSTimeZone *(*)(id, SEL))gOrigSystemTZ)(self, _cmd) : nil;
}
static NSTimeZone *PTTimeZoneLocal(id self, SEL _cmd) {
    if (PTRegionActive()) return PTRegionTimeZone();
    return gOrigLocalTZ ? ((NSTimeZone *(*)(id, SEL))gOrigLocalTZ)(self, _cmd) : nil;
}
static NSString *PTCarrierMCC(id self, SEL _cmd) {
    if (PTRegionActive()) { NSDictionary *region = PTRegionInfo(); return region[@"mcc"]; }
    return gOrigCarrierMCC ? ((NSString *(*)(id, SEL))gOrigCarrierMCC)(self, _cmd) : nil;
}
static NSString *PTCarrierMNC(id self, SEL _cmd) {
    if (PTRegionActive()) { NSDictionary *region = PTRegionInfo(); return region[@"mnc"]; }
    return gOrigCarrierMNC ? ((NSString *(*)(id, SEL))gOrigCarrierMNC)(self, _cmd) : nil;
}
static NSString *PTCarrierISO(id self, SEL _cmd) {
    if (PTRegionActive()) { NSDictionary *region = PTRegionInfo(); return [region[@"code"] lowercaseString]; }
    return gOrigCarrierISO ? ((NSString *(*)(id, SEL))gOrigCarrierISO)(self, _cmd) : nil;
}
static NSString *PTCarrierName(id self, SEL _cmd) {
    if (PTRegionActive()) { NSDictionary *region = PTRegionInfo(); return region[@"name"]; }
    return gOrigCarrierName ? ((NSString *(*)(id, SEL))gOrigCarrierName)(self, _cmd) : nil;
}

// ---------------------------------------------------------------------------
// Avatar shapes and rotation
// ---------------------------------------------------------------------------

static NSArray<NSString *> *PTAvatarShapeNames(void) {
    return @[@"Круг", @"Квадрат", @"Клевер", @"Солнце", @"Печенье"];
}
static NSInteger PTAvatarShapeIndex(void) {
    NSInteger i = PTInteger(@"avatar.shape");
    return i < 0 ? 0 : (i > 4 ? 4 : i);
}
static NSArray<NSNumber *> *PTAvatarSpeeds(void) { return @[@1.0, @1.25, @1.75, @2.0]; }
static NSInteger PTAvatarSpeedIndex(void) {
    NSInteger i = PTInteger(@"avatar.speed");
    return i < 0 ? 0 : (i > 3 ? 3 : i);
}
static CGFloat PTAvatarSpeed(void) {
    NSArray<NSNumber *> *speeds = PTAvatarSpeeds();
    return [speeds[(NSUInteger)PTAvatarSpeedIndex()] doubleValue];
}
static BOOL PTAvatarNeedsWork(void) { return PTAvatarShapeIndex() > 0 || PTBool(@"avatar.rotate"); }

static UIBezierPath *PTScallopedPath(NSUInteger lobes, CGFloat inner, CGRect r) {
    NSUInteger n = lobes * 2;
    CGPoint pts[64];
    if (n > 64) n = 64;
    CGFloat cx = CGRectGetMidX(r), cy = CGRectGetMidY(r), rad = MIN(r.size.width, r.size.height) / 2.0;
    for (NSUInteger i = 0; i < n; i++) {
        double a = M_PI * 2.0 * (double)i / (double)n - M_PI_2;
        CGFloat rr = (i % 2 == 0) ? rad : rad * inner;
        pts[i] = CGPointMake(cx + cos(a) * rr, cy + sin(a) * rr);
    }
    UIBezierPath *p = [UIBezierPath bezierPath];
    CGPoint first = CGPointMake((pts[n - 1].x + pts[0].x) / 2.0, (pts[n - 1].y + pts[0].y) / 2.0);
    [p moveToPoint:first];
    for (NSUInteger i = 0; i < n; i++) {
        CGPoint next = pts[(i + 1) % n];
        CGPoint mid = CGPointMake((pts[i].x + next.x) / 2.0, (pts[i].y + next.y) / 2.0);
        [p addQuadCurveToPoint:mid controlPoint:pts[i]];
    }
    [p closePath];
    return p;
}
static UIBezierPath *PTAvatarPath(NSInteger shape, CGRect r) {
    if (shape == 1) return [UIBezierPath bezierPathWithRect:r];
    if (shape == 2) return PTScallopedPath(4, 0.70, r);
    if (shape == 3) return PTScallopedPath(8, 0.78, r);
    if (shape == 4) {
        UIBezierPath *p = [UIBezierPath bezierPath];
        CGFloat cx = CGRectGetMidX(r), cy = CGRectGetMidY(r), rad = MIN(r.size.width, r.size.height) / 2.0;
        for (int i = 0; i < 9; i++) {
            double a = 2.0 * M_PI * i / 9.0 - M_PI_2;
            CGPoint pt = CGPointMake(cx + cos(a) * rad, cy + sin(a) * rad);
            if (i == 0) [p moveToPoint:pt]; else [p addLineToPoint:pt];
        }
        [p closePath];
        return p;
    }
    return [UIBezierPath bezierPathWithOvalInRect:r];
}

static char kPTAvatarMaskKey, kPTAvatarOrigMaskKey, kPTAvatarOrigRadiusKey, kPTAvatarAppliedKey;

static BOOL PTAvatarIsView(UIView *view) {
    UIView *v = view;
    for (int depth = 0; v && depth < 8; depth++, v = v.superview) {
        NSString *name = NSStringFromClass(v.class).lowercaseString;
        if ([name containsString:@"avatar"] || [name containsString:@"userhead"] ||
            [name containsString:@"headimage"] || [name containsString:@"profileimage"] ||
            [name containsString:@"profile_image"] || [name containsString:@"useravatar"]) return YES;
    }
    return NO;
}

static void PTAvatarApply(UIImageView *iv) {
    if (![iv isKindOfClass:UIImageView.class]) return;
    BOOL needs = PTAvatarNeedsWork();
    BOOL applied = objc_getAssociatedObject(iv, &kPTAvatarAppliedKey) != nil;
    if (!needs && !applied) return;
    if (!PTAvatarIsView(iv)) {
        if (applied) {
            id orig = objc_getAssociatedObject(iv, &kPTAvatarOrigMaskKey);
            if (iv.layer.mask && [iv.layer.mask.name isEqualToString:@"pt.avatar.mask"]) {
                iv.layer.mask = (orig && orig != NSNull.null) ? orig : nil;
            }
            NSNumber *r = objc_getAssociatedObject(iv, &kPTAvatarOrigRadiusKey);
            if (r) iv.layer.cornerRadius = r.doubleValue;
            [iv.layer removeAnimationForKey:@"pt.avatar.spin"];
        }
        return;
    }
    CGRect bounds = iv.bounds;
    if (bounds.size.width < 8 || bounds.size.height < 8 || bounds.size.width > 320 || bounds.size.height > 320) return;
    if (!applied) {
        objc_setAssociatedObject(iv, &kPTAvatarAppliedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(iv, &kPTAvatarOrigMaskKey, iv.layer.mask ?: NSNull.null, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(iv, &kPTAvatarOrigRadiusKey, @(iv.layer.cornerRadius), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    NSInteger shape = PTAvatarShapeIndex();
    if (shape == 0) {
        id orig = objc_getAssociatedObject(iv, &kPTAvatarOrigMaskKey);
        if (iv.layer.mask && iv.layer.mask.name && [iv.layer.mask.name isEqualToString:@"pt.avatar.mask"]) {
            iv.layer.mask = (orig && orig != NSNull.null) ? orig : nil;
        }
        NSNumber *r = objc_getAssociatedObject(iv, &kPTAvatarOrigRadiusKey);
        if (r) iv.layer.cornerRadius = r.doubleValue;
    } else {
        CAShapeLayer *mask = objc_getAssociatedObject(iv, &kPTAvatarMaskKey);
        if (!mask) {
            mask = [CAShapeLayer layer];
            mask.name = @"pt.avatar.mask";
            objc_setAssociatedObject(iv, &kPTAvatarMaskKey, mask, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        mask.frame = bounds;
        mask.path = PTAvatarPath(shape, bounds).CGPath;
        iv.layer.mask = mask;
        iv.layer.cornerRadius = 0;
        [CATransaction commit];
    }
    [iv.layer removeAnimationForKey:@"pt.avatar.spin"];
    if (PTBool(@"avatar.rotate")) {
        CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"transform.rotation.z"];
        a.fromValue = @0;
        a.toValue = @(2.0 * M_PI);
        a.duration = 9.0 / MAX(0.25, PTAvatarSpeed());
        a.repeatCount = HUGE_VALF;
        a.removedOnCompletion = NO;
        a.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionLinear];
        [iv.layer addAnimation:a forKey:@"pt.avatar.spin"];
    }
}

static void PTAvatarWalk(UIView *root) {
    if (!root) return;
    if ([root isKindOfClass:UIImageView.class]) {
        BOOL applied = objc_getAssociatedObject(root, &kPTAvatarAppliedKey) != nil;
        if (PTAvatarNeedsWork() || applied) PTAvatarApply((UIImageView *)root);
    }
    for (UIView *sub in root.subviews) PTAvatarWalk(sub);
}
static void PTAvatarRefresh(void) {
    if (!NSThread.isMainThread) { dispatch_async(dispatch_get_main_queue(), ^{ PTAvatarRefresh(); }); return; }
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *w in ((UIWindowScene *)scene).windows) PTAvatarWalk(w);
    }
    PTLog(@"avatar: обновление применено (shape=%ld rotate=%d speed=%.2f)",
          (long)PTAvatarShapeIndex(), PTBool(@"avatar.rotate"), PTAvatarSpeed());
}

static IMP gOrigImageViewLayout, gOrigImageViewWindow;
static void PTImageViewLayout(UIImageView *self, SEL _cmd) {
    if (gOrigImageViewLayout) ((void (*)(id, SEL))gOrigImageViewLayout)(self, _cmd);
    if (PTAvatarNeedsWork() || objc_getAssociatedObject(self, &kPTAvatarAppliedKey)) PTAvatarApply(self);
}
static void PTImageViewWindow(UIImageView *self, SEL _cmd) {
    if (gOrigImageViewWindow) ((void (*)(id, SEL))gOrigImageViewWindow)(self, _cmd);
    if (PTAvatarNeedsWork() || objc_getAssociatedObject(self, &kPTAvatarAppliedKey)) PTAvatarApply(self);
}

// ---------------------------------------------------------------------------
// Weather overlay ("Приколчик")
// ---------------------------------------------------------------------------

@interface PTWeatherView : UIView
@property (nonatomic, strong) CAEmitterLayer *snowLayer;
@property (nonatomic, strong) CAEmitterLayer *rainLayer;
@property (nonatomic, strong) CAEmitterCell *snowCell;
@property (nonatomic, strong) CAEmitterCell *rainCell;
@end

static UIImage *PTParticleDot(void) {
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
    fmt.scale = 1.0; fmt.opaque = NO;
    return [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(8, 8) format:fmt]
            imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        [[UIColor colorWithWhite:1 alpha:0.88] setFill];
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(0, 0, 8, 8)] fill];
    }];
}
static UIImage *PTParticleDrop(void) {
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
    fmt.scale = 1.0; fmt.opaque = NO;
    return [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(3, 18) format:fmt]
            imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        [[UIColor colorWithWhite:0.85 alpha:0.55] setFill];
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, 3, 18) cornerRadius:1.5] fill];
    }];
}

@implementation PTWeatherView
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.userInteractionEnabled = NO;
        self.backgroundColor = UIColor.clearColor;
        self.hidden = YES;

        self.snowLayer = [CAEmitterLayer layer];
        self.snowLayer.emitterShape = kCAEmitterLayerLine;
        self.snowLayer.emitterMode = kCAEmitterLayerSurface;
        self.snowLayer.renderMode = kCAEmitterLayerAdditive;
        self.snowLayer.birthRate = 1.0;
        self.snowCell = [CAEmitterCell emitterCell];
        UIImage *dot = PTParticleDot();
        self.snowCell.contents = (__bridge id)dot.CGImage;
        self.snowCell.birthRate = 0.0;
        self.snowCell.lifetime = 14.0;
        self.snowCell.lifetimeRange = 4.0;
        self.snowCell.scale = 0.10;
        self.snowCell.scaleRange = 0.08;
        self.snowCell.velocity = 70.0;
        self.snowCell.velocityRange = 40.0;
        self.snowCell.emissionLongitude = M_PI_2;
        self.snowCell.emissionRange = M_PI_4;
        self.snowCell.yAcceleration = 25.0;
        self.snowCell.xAcceleration = 12.0;
        self.snowCell.alphaSpeed = -0.04;
        self.snowLayer.emitterCells = @[self.snowCell];

        self.rainLayer = [CAEmitterLayer layer];
        self.rainLayer.emitterShape = kCAEmitterLayerLine;
        self.rainLayer.emitterMode = kCAEmitterLayerSurface;
        self.rainLayer.birthRate = 1.0;
        self.rainCell = [CAEmitterCell emitterCell];
        UIImage *drop = PTParticleDrop();
        self.rainCell.contents = (__bridge id)drop.CGImage;
        self.rainCell.birthRate = 0.0;
        self.rainCell.lifetime = 2.2;
        self.rainCell.lifetimeRange = 0.7;
        self.rainCell.scale = 0.45;
        self.rainCell.scaleRange = 0.20;
        self.rainCell.velocity = 800.0;
        self.rainCell.velocityRange = 180.0;
        self.rainCell.emissionLongitude = M_PI_2;
        self.rainCell.emissionRange = 0.03;
        self.rainCell.yAcceleration = 250.0;
        self.rainLayer.emitterCells = @[self.rainCell];

        [self.layer addSublayer:self.snowLayer];
        [self.layer addSublayer:self.rainLayer];
    }
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.snowLayer.frame = self.bounds;
    self.rainLayer.frame = self.bounds;
    CGFloat w = CGRectGetWidth(self.bounds);
    self.snowLayer.emitterPosition = CGPointMake(w / 2.0, -24.0);
    self.snowLayer.emitterSize = CGSizeMake(w, 1.0);
    self.rainLayer.emitterPosition = CGPointMake(w / 2.0, -24.0);
    self.rainLayer.emitterSize = CGSizeMake(w, 1.0);
    [CATransaction commit];
}
@end

static PTWeatherView *gWeather;
static UIView *PTWeatherOverlayView(void) {
    if (!NSThread.isMainThread) return nil;
    if (!gWeather) gWeather = [[PTWeatherView alloc] initWithFrame:UIScreen.mainScreen.bounds];
    return gWeather;
}
static void PTWeatherRefresh(void) {
    if (!NSThread.isMainThread) { dispatch_async(dispatch_get_main_queue(), ^{ PTWeatherRefresh(); }); return; }
    if (!gWeather) return;
    BOOL snow = PTBool(@"fun.snow"), blizzard = PTBool(@"fun.blizzard"), rain = PTBool(@"fun.rain");
    NSInteger s = PTInteger(@"fun.snowSpeed"), r = PTInteger(@"fun.rainSpeed");
    if (s < 1 || s > 10) s = 5;
    if (r < 1 || r > 10) r = 5;
    gWeather.snowCell.birthRate = (snow || blizzard) ? (blizzard ? 130.0 : 28.0) : 0.0;
    gWeather.snowCell.velocity = (blizzard ? 190.0 : 75.0) * (0.55 + 0.09 * s);
    gWeather.snowCell.velocityRange = blizzard ? 130.0 : 45.0;
    gWeather.snowCell.emissionRange = blizzard ? M_PI_2 : M_PI_4;
    gWeather.snowCell.xAcceleration = blizzard ? 95.0 : 12.0;
    gWeather.rainCell.birthRate = rain ? 85.0 : 0.0;
    gWeather.rainCell.velocity = 700.0 * (0.55 + 0.09 * r);
    gWeather.hidden = !(snow || blizzard || rain);
    PTLog(@"weather: snow=%d blizzard=%d rain=%d", snow, blizzard, rain);
}

// ---------------------------------------------------------------------------
// Settings backup
// ---------------------------------------------------------------------------

static NSArray<NSString *> *PTBoolKeys(void) {
    return @[@"feed.hideAds", @"feed.hideLive", @"feed.hidePhotos", @"feed.hideVideos",
             @"region.enabled", @"avatar.rotate", @"fun.snow", @"fun.blizzard", @"fun.rain"];
}
static NSArray<NSString *> *PTIntegerKeys(void) {
    return @[@"region.index", @"avatar.shape", @"avatar.speed", @"feed.maxAgeHours",
             @"fun.snowSpeed", @"fun.rainSpeed"];
}
static NSArray<NSString *> *PTStringKeys(void) {
    return @[@"feed.authors", @"feed.cards", @"feed.myUID"];
}
static void PTClampInteger(NSString *key, NSInteger *value) {
    if ([key isEqualToString:@"avatar.shape"]) { if (*value < 0) *value = 0; if (*value > 4) *value = 4; }
    else if ([key isEqualToString:@"avatar.speed"]) { if (*value < 0) *value = 0; if (*value > 3) *value = 3; }
    else if ([key isEqualToString:@"region.index"]) { NSArray *regions = PTRegionTable(); NSInteger max = (NSInteger)regions.count - 1; if (*value < 0) *value = 0; if (*value > max) *value = max; }
    else if ([key isEqualToString:@"feed.maxAgeHours"]) { if (*value < 0) *value = 0; if (*value > 168) *value = 168; }
    else if ([key isEqualToString:@"fun.snowSpeed"] || [key isEqualToString:@"fun.rainSpeed"]) { if (*value < 1) *value = 1; if (*value > 10) *value = 10; }
}
static BOOL PTExportSettings(UIViewController *host, NSError **error) {
    NSMutableDictionary *out = [NSMutableDictionary dictionary];
    out[@"format"] = @"prostotok.settings.v1";
    out[@"tiktok"] = PTTargetVersion;
    NSUserDefaults *d = PTDefaults();
    for (NSString *k in PTBoolKeys()) out[k] = @([d boolForKey:k]);
    for (NSString *k in PTIntegerKeys()) out[k] = @([d integerForKey:k]);
    for (NSString *k in PTStringKeys()) { id v = [d objectForKey:k]; if (v) out[k] = v; }
    NSData *data = [NSJSONSerialization dataWithJSONObject:out options:NSJSONWritingPrettyPrinted error:error];
    if (!data) return NO;
    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:@"ProstoTok-settings.json"];
    if (![data writeToFile:path options:NSDataWritingAtomic error:error]) return NO;
    UIActivityViewController *avc = [[UIActivityViewController alloc] initWithActivityItems:@[[NSURL fileURLWithPath:path]]
                                                                      applicationActivities:nil];
    if (avc.popoverPresentationController) {
        avc.popoverPresentationController.sourceView = host.view;
        avc.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(host.view.bounds), CGRectGetMidY(host.view.bounds), 1, 1);
    }
    [host presentViewController:avc animated:YES completion:nil];
    PTLog(@"backup: экспорт настроек (%lu байт)", (unsigned long)data.length);
    return YES;
}

@interface PTImportCoordinator : NSObject <UIDocumentPickerDelegate>
@property (nonatomic, weak) UIViewController *host;
@end
static PTImportCoordinator *gImport;
@implementation PTImportCoordinator
- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSURL *url = urls.firstObject;
    if (!url) return;
    BOOL scoped = [url startAccessingSecurityScopedResource];
    NSData *data = [NSData dataWithContentsOfURL:url options:0 error:nil];
    if (scoped) [url stopAccessingSecurityScopedResource];
    [controller dismissViewControllerAnimated:YES completion:^{
        if (!data) { [self showResult:@"Не удалось прочитать файл настроек."]; gImport = nil; return; }
        id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        if (![obj isKindOfClass:NSDictionary.class]) { [self showResult:@"Файл не является JSON-объектом настроек."]; gImport = nil; return; }
        NSDictionary *dict = obj;
        if (dict[@"format"] && ![dict[@"format"] isEqualToString:@"prostotok.settings.v1"]) {
            [self showResult:@"Неизвестный формат резервной копии."]; gImport = nil; return;
        }
        NSInteger applied = 0;
        NSUserDefaults *d = PTDefaults();
        for (NSString *k in PTBoolKeys()) {
            id v = dict[k];
            if ([v isKindOfClass:NSNumber.class]) { [d setBool:[v boolValue] forKey:k]; applied++; }
        }
        for (NSString *k in PTIntegerKeys()) {
            id v = dict[k];
            if ([v isKindOfClass:NSNumber.class]) { NSInteger n = [v integerValue]; PTClampInteger(k, &n); [d setInteger:n forKey:k]; applied++; }
        }
        for (NSString *k in PTStringKeys()) {
            id v = dict[k];
            if ([v isKindOfClass:NSString.class]) { [d setObject:v forKey:k]; applied++; }
        }
        [d synchronize];
        [[NSNotificationCenter defaultCenter] postNotificationName:PTDidChangeNotification object:nil];
        PTLog(@"backup: импорт настроек, применено ключей: %ld", (long)applied);
        [self showResult:[NSString stringWithFormat:@"Настройки импортированы: %ld ключей.", (long)applied]];
        gImport = nil;
    }];
}
- (void)documentPickerWasCancelled:(UIDocumentPickerViewController *)controller { gImport = nil; }
- (void)showResult:(NSString *)message {
    UIViewController *host = self.host;
    if (!host) return;
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Prosto Tok" message:message preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [host presentViewController:a animated:YES completion:nil];
}
@end
static void PTImportSettings(UIViewController *host) {
    if (!host) return;
    PTImportCoordinator *coord = [PTImportCoordinator new];
    coord.host = host;
    gImport = coord;
    UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[UTTypeJSON]];
    picker.delegate = coord;
    picker.allowsMultipleSelection = NO;
    [host presentViewController:picker animated:YES completion:nil];
}

static void PTRefreshAll(void) {
    PTWeatherRefresh();
    PTAvatarRefresh();
}

// ---------------------------------------------------------------------------
// Hook installation
// ---------------------------------------------------------------------------

static void PTInstallHooks(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        PTLog(@"runtime init for TikTok %@ (%@)", PTTargetVersion, PTTargetBuild);
        PTSwizzle(@"AWEAwemeResponseModel", @"setAwemeList:", (IMP)PTAweResponseSetList, &gOrigAweResponseSetList, NO);
        PTSwizzle(@"TTKFeedBaseResponseModel", @"setAwemeList:", (IMP)PTFeedBaseSetList, &gOrigFeedBaseSetList, NO);
        PTSwizzle(@"TTKFeedDataResponseResult", @"setAwemeList:", (IMP)PTFeedDataSetList, &gOrigFeedDataSetList, NO);

        PTSwizzle(@"NSLocale", @"currentLocale", (IMP)PTLocaleCurrent, &gOrigLocaleCurrent, YES);
        PTSwizzle(@"NSLocale", @"autoupdatingCurrentLocale", (IMP)PTLocaleAuto, &gOrigLocaleAuto, YES);
        PTSwizzle(@"NSTimeZone", @"systemTimeZone", (IMP)PTTimeZoneSystem, &gOrigSystemTZ, YES);
        PTSwizzle(@"NSTimeZone", @"localTimeZone", (IMP)PTTimeZoneLocal, &gOrigLocalTZ, YES);
        PTSwizzle(@"CTCarrier", @"mobileCountryCode", (IMP)PTCarrierMCC, &gOrigCarrierMCC, NO);
        PTSwizzle(@"CTCarrier", @"mobileNetworkCode", (IMP)PTCarrierMNC, &gOrigCarrierMNC, NO);
        PTSwizzle(@"CTCarrier", @"isoCountryCode", (IMP)PTCarrierISO, &gOrigCarrierISO, NO);
        PTSwizzle(@"CTCarrier", @"carrierName", (IMP)PTCarrierName, &gOrigCarrierName, NO);

        PTSwizzle(@"UIImageView", @"layoutSubviews", (IMP)PTImageViewLayout, &gOrigImageViewLayout, NO);
        PTSwizzle(@"UIImageView", @"didMoveToWindow", (IMP)PTImageViewWindow, &gOrigImageViewWindow, NO);
        PTAvatarRefresh();
        PTWeatherRefresh();
    });
}

// ---------------------------------------------------------------------------
// Floating PT menu
// ---------------------------------------------------------------------------

typedef NS_ENUM(NSInteger, PTPage) {
    PTPageHome = 0, PTPageMain, PTPageAppearance, PTPageFun, PTPageExtra,
    PTPageAbout, PTPageCredits, PTPageAge, PTPageRegion, PTPageFeedLists, PTPageDiagnostics
};

@interface PTPassthroughView : UIView
@end
@implementation PTPassthroughView
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *hit = [super hitTest:point withEvent:event];
    return hit == self ? nil : hit;
}
@end

@interface PTOverlayController : UIViewController
@property (nonatomic, strong) UIButton *launcher;
@property (nonatomic, strong) UIView *panel;
@property (nonatomic, strong) UIScrollView *scrollView;
@property (nonatomic, strong) UIStackView *stack;
@property (nonatomic, assign) BOOL panelVisible;
@property (nonatomic, assign) PTPage page;
@property (nonatomic, strong) PTWeatherView *weatherView;
@property (nonatomic, strong) UILabel *toastLabel;
@end

@implementation PTOverlayController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view = [[PTPassthroughView alloc] initWithFrame:CGRectZero];
    self.view.backgroundColor = UIColor.clearColor;

    self.weatherView = (PTWeatherView *)PTWeatherOverlayView();
    self.weatherView.frame = self.view.bounds;
    self.weatherView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:self.weatherView];
    PTWeatherRefresh();

    self.launcher = [UIButton buttonWithType:UIButtonTypeSystem];
    self.launcher.layer.cornerRadius = 29;
    self.launcher.backgroundColor = PTAccent();
    [self.launcher setTitle:@"PT" forState:UIControlStateNormal];
    [self.launcher setTitleColor:UIColor.blackColor forState:UIControlStateNormal];
    self.launcher.titleLabel.font = [UIFont systemFontOfSize:18 weight:UIFontWeightHeavy];
    self.launcher.accessibilityLabel = @"Открыть меню Prosto Tok";
    [self.launcher addTarget:self action:@selector(togglePanel) forControlEvents:UIControlEventTouchUpInside];
    [self.launcher addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(dragLauncher:)]];
    [self.view addSubview:self.launcher];

    self.panel = [[UIView alloc] initWithFrame:CGRectZero];
    self.panel.backgroundColor = PTGraphite();
    self.panel.layer.cornerRadius = 22;
    self.panel.layer.borderWidth = 1;
    self.panel.layer.borderColor = [UIColor colorWithWhite:0.25 alpha:1].CGColor;
    self.panel.clipsToBounds = YES;
    self.panel.hidden = YES;
    [self.view addSubview:self.panel];

    UILabel *title = [UILabel new];
    title.text = @"PROSTO TOK";
    title.textColor = PTAccent();
    title.font = [UIFont systemFontOfSize:20 weight:UIFontWeightHeavy];
    title.translatesAutoresizingMaskIntoConstraints = NO;
    [self.panel addSubview:title];

    UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem];
    [close setTitle:@"✕" forState:UIControlStateNormal];
    close.tintColor = UIColor.whiteColor;
    close.titleLabel.font = [UIFont systemFontOfSize:18 weight:UIFontWeightSemibold];
    close.translatesAutoresizingMaskIntoConstraints = NO;
    [close addTarget:self action:@selector(togglePanel) forControlEvents:UIControlEventTouchUpInside];
    [self.panel addSubview:close];

    self.scrollView = [[UIScrollView alloc] init];
    self.scrollView.alwaysBounceVertical = YES;
    self.scrollView.translatesAutoresizingMaskIntoConstraints = NO;
    [self.panel addSubview:self.scrollView];

    self.stack = [[UIStackView alloc] init];
    self.stack.axis = UILayoutConstraintAxisVertical;
    self.stack.spacing = 9;
    self.stack.translatesAutoresizingMaskIntoConstraints = NO;
    [self.scrollView addSubview:self.stack];

    [NSLayoutConstraint activateConstraints:@[
        [title.leadingAnchor constraintEqualToAnchor:self.panel.leadingAnchor constant:18],
        [title.topAnchor constraintEqualToAnchor:self.panel.topAnchor constant:12],
        [title.heightAnchor constraintEqualToConstant:28],
        [close.trailingAnchor constraintEqualToAnchor:self.panel.trailingAnchor constant:-8],
        [close.centerYAnchor constraintEqualToAnchor:title.centerYAnchor],
        [close.widthAnchor constraintEqualToConstant:40],
        [close.heightAnchor constraintEqualToConstant:40],
        [self.scrollView.leadingAnchor constraintEqualToAnchor:self.panel.leadingAnchor constant:14],
        [self.scrollView.trailingAnchor constraintEqualToAnchor:self.panel.trailingAnchor constant:-14],
        [self.scrollView.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:4],
        [self.scrollView.bottomAnchor constraintEqualToAnchor:self.panel.bottomAnchor constant:-14],
        [self.stack.topAnchor constraintEqualToAnchor:self.scrollView.contentLayoutGuide.topAnchor constant:6],
        [self.stack.bottomAnchor constraintEqualToAnchor:self.scrollView.contentLayoutGuide.bottomAnchor constant:-6],
        [self.stack.leadingAnchor constraintEqualToAnchor:self.scrollView.contentLayoutGuide.leadingAnchor constant:2],
        [self.stack.trailingAnchor constraintEqualToAnchor:self.scrollView.contentLayoutGuide.trailingAnchor constant:-2],
        [self.stack.widthAnchor constraintEqualToAnchor:self.scrollView.frameLayoutGuide.widthAnchor constant:-4]
    ]];

    [[NSNotificationCenter defaultCenter] addObserverForName:PTDidChangeNotification object:nil queue:NSOperationQueue.mainQueue
                                                  usingBlock:^(__unused NSNotification *n) { [self rebuildPanel]; }];

    self.toastLabel = [[UILabel alloc] init];
    self.toastLabel.textColor = UIColor.blackColor;
    self.toastLabel.backgroundColor = PTAccent();
    self.toastLabel.textAlignment = NSTextAlignmentCenter;
    self.toastLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightSemibold];
    self.toastLabel.layer.cornerRadius = 10;
    self.toastLabel.clipsToBounds = YES;
    self.toastLabel.hidden = YES;
    [self.view addSubview:self.toastLabel];

    [self rebuildPanel];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat right = self.view.safeAreaInsets.right, bottom = self.view.safeAreaInsets.bottom;
    NSUserDefaults *d = PTDefaults();
    BOOL saved = [d objectForKey:@"launcher.centerX"] != nil && [d objectForKey:@"launcher.centerY"] != nil;
    CGFloat x = saved ? [d doubleForKey:@"launcher.centerX"] - 29 : CGRectGetWidth(self.view.bounds) - 74 - right;
    CGFloat y = saved ? [d doubleForKey:@"launcher.centerY"] - 29 : CGRectGetHeight(self.view.bounds) - 84 - bottom;
    x = MIN(MAX(8, x), MAX(8, CGRectGetWidth(self.view.bounds) - 66));
    y = MIN(MAX(self.view.safeAreaInsets.top + 8, y), MAX(self.view.safeAreaInsets.top + 8, CGRectGetHeight(self.view.bounds) - self.view.safeAreaInsets.bottom - 66));
    self.launcher.frame = CGRectMake(x, y, 58, 58);
    CGFloat w = MIN(360, CGRectGetWidth(self.view.bounds) - 24);
    CGFloat h = MIN(640, CGRectGetHeight(self.view.bounds) - 48);
    self.panel.frame = CGRectMake(CGRectGetMidX(self.view.bounds) - w / 2.0, CGRectGetMidY(self.view.bounds) - h / 2.0, w, h);
    self.weatherView.frame = self.view.bounds;
    self.toastLabel.frame = CGRectMake(20, CGRectGetHeight(self.view.bounds) - 64, CGRectGetWidth(self.view.bounds) - 40, 38);
}

- (UILabel *)label:(NSString *)text size:(CGFloat)size weight:(UIFontWeight)weight color:(UIColor *)color {
    UILabel *l = [UILabel new];
    l.text = text; l.textColor = color; l.font = [UIFont systemFontOfSize:size weight:weight];
    l.numberOfLines = 0;
    return l;
}
- (void)showToast:(NSString *)text {
    self.toastLabel.text = text;
    self.toastLabel.hidden = NO;
    self.toastLabel.alpha = 1;
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(hideToast) object:nil];
    [self performSelector:@selector(hideToast) withObject:nil afterDelay:2.0];
}
- (void)hideToast { self.toastLabel.alpha = 0; self.toastLabel.hidden = YES; }
- (void)showAlert:(NSString *)title message:(NSString *)message {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

- (void)clearStack {
    for (UIView *v in self.stack.arrangedSubviews.copy) {
        [self.stack removeArrangedSubview:v];
        [v removeFromSuperview];
    }
}
- (void)addSection:(NSString *)title {
    UIView *wrap = [UIView new];
    UILabel *l = [self label:title size:11.5 weight:UIFontWeightBold color:PTAccent()];
    l.translatesAutoresizingMaskIntoConstraints = NO;
    [wrap addSubview:l];
    [NSLayoutConstraint activateConstraints:@[
        [l.leadingAnchor constraintEqualToAnchor:wrap.leadingAnchor constant:4],
        [l.trailingAnchor constraintEqualToAnchor:wrap.trailingAnchor],
        [l.topAnchor constraintEqualToAnchor:wrap.topAnchor constant:6],
        [l.bottomAnchor constraintEqualToAnchor:wrap.bottomAnchor]
    ]];
    [self.stack addArrangedSubview:wrap];
}
- (void)addInfo:(NSString *)title detail:(NSString *)detail {
    UIStackView *v = [[UIStackView alloc] init];
    v.axis = UILayoutConstraintAxisVertical; v.spacing = 2;
    [v addArrangedSubview:[self label:title size:13.5 weight:UIFontWeightSemibold color:UIColor.whiteColor]];
    if (detail.length) [v addArrangedSubview:[self label:detail size:11.5 weight:UIFontWeightRegular color:PTMuted()]];
    v.layoutMarginsRelativeArrangement = YES; v.layoutMargins = UIEdgeInsetsMake(4, 4, 4, 4);
    [self.stack addArrangedSubview:v];
}
- (void)addToggle:(NSString *)title key:(NSString *)key {
    UIView *row = [UIView new];
    row.backgroundColor = PTCard();
    row.layer.cornerRadius = 11;
    UILabel *l = [self label:title size:14 weight:UIFontWeightMedium color:UIColor.whiteColor];
    l.translatesAutoresizingMaskIntoConstraints = NO;
    UISwitch *sw = [[UISwitch alloc] init];
    sw.translatesAutoresizingMaskIntoConstraints = NO;
    sw.onTintColor = PTAccent();
    sw.on = PTBool(key);
    sw.accessibilityIdentifier = key;
    sw.accessibilityLabel = title;
    [sw addTarget:self action:@selector(switchChanged:) forControlEvents:UIControlEventValueChanged];
    [row addSubview:l]; [row addSubview:sw];
    [NSLayoutConstraint activateConstraints:@[
        [l.leadingAnchor constraintEqualToAnchor:row.leadingAnchor constant:12],
        [l.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
        [l.trailingAnchor constraintLessThanOrEqualToAnchor:sw.leadingAnchor constant:-10],
        [sw.trailingAnchor constraintEqualToAnchor:row.trailingAnchor constant:-10],
        [sw.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
        [row.heightAnchor constraintGreaterThanOrEqualToConstant:46]
    ]];
    [self.stack addArrangedSubview:row];
}
- (void)addAction:(NSString *)title detail:(NSString *)detail selector:(SEL)selector {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    b.backgroundColor = PTCard();
    b.layer.cornerRadius = 11;
    b.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
    b.contentEdgeInsets = UIEdgeInsetsMake(8, 12, 8, 12);
    NSString *caption = detail.length ? [NSString stringWithFormat:@"%@\n%@", title, detail] : title;
    NSMutableParagraphStyle *ps = [NSMutableParagraphStyle new];
    ps.lineSpacing = 2;
    NSMutableAttributedString *att = [[NSMutableAttributedString alloc] initWithString:caption attributes:@{NSParagraphStyleAttributeName: ps}];
    [att addAttribute:NSFontAttributeName value:[UIFont systemFontOfSize:14 weight:UIFontWeightSemibold] range:NSMakeRange(0, title.length)];
    [att addAttribute:NSForegroundColorAttributeName value:UIColor.whiteColor range:NSMakeRange(0, title.length)];
    if (detail.length) {
        NSRange r = NSMakeRange(title.length + 1, caption.length - title.length - 1);
        [att addAttribute:NSFontAttributeName value:[UIFont systemFontOfSize:11.5 weight:UIFontWeightRegular] range:r];
        [att addAttribute:NSForegroundColorAttributeName value:PTMuted() range:r];
    }
    [b setAttributedTitle:att forState:UIControlStateNormal];
    b.titleLabel.numberOfLines = 0;
    [b addTarget:self action:selector forControlEvents:UIControlEventTouchUpInside];
    [b.heightAnchor constraintGreaterThanOrEqualToConstant:54].active = YES;
    [self.stack addArrangedSubview:b];
}
- (void)addChoice:(NSString *)title selected:(BOOL)selected key:(NSString *)key value:(NSInteger)value {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    b.backgroundColor = PTCard();
    b.layer.cornerRadius = 11;
    b.tag = value;
    b.accessibilityIdentifier = key;
    [b addTarget:self action:@selector(choiceTapped:) forControlEvents:UIControlEventTouchUpInside];
    UILabel *l = [self label:title size:14 weight:UIFontWeightMedium color:UIColor.whiteColor];
    l.translatesAutoresizingMaskIntoConstraints = NO;
    UILabel *check = [self label:selected ? @"✓" : @"" size:16 weight:UIFontWeightBold color:PTAccent()];
    check.translatesAutoresizingMaskIntoConstraints = NO;
    [b addSubview:l]; [b addSubview:check];
    [NSLayoutConstraint activateConstraints:@[
        [l.leadingAnchor constraintEqualToAnchor:b.leadingAnchor constant:12],
        [l.centerYAnchor constraintEqualToAnchor:b.centerYAnchor],
        [l.trailingAnchor constraintLessThanOrEqualToAnchor:check.leadingAnchor constant:-8],
        [check.trailingAnchor constraintEqualToAnchor:b.trailingAnchor constant:-12],
        [check.centerYAnchor constraintEqualToAnchor:b.centerYAnchor],
        [b.heightAnchor constraintGreaterThanOrEqualToConstant:44]
    ]];
    [self.stack addArrangedSubview:b];
}
- (void)addHomeButton:(NSString *)title note:(NSString *)note page:(PTPage)page {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    b.backgroundColor = PTCard();
    b.layer.cornerRadius = 16;
    b.tag = page;
    [b addTarget:self action:@selector(homeTapped:) forControlEvents:UIControlEventTouchUpInside];
    UILabel *t = [self label:title size:17 weight:UIFontWeightBold color:UIColor.whiteColor];
    UILabel *n = [self label:note size:11.5 weight:UIFontWeightRegular color:PTMuted()];
    UILabel *arrow = [self label:@"›" size:24 weight:UIFontWeightLight color:PTAccent()];
    for (UILabel *l in @[t, n, arrow]) { l.translatesAutoresizingMaskIntoConstraints = NO; [b addSubview:l]; }
    [NSLayoutConstraint activateConstraints:@[
        [t.leadingAnchor constraintEqualToAnchor:b.leadingAnchor constant:16],
        [t.topAnchor constraintEqualToAnchor:b.topAnchor constant:11],
        [n.leadingAnchor constraintEqualToAnchor:t.leadingAnchor],
        [n.topAnchor constraintEqualToAnchor:t.bottomAnchor constant:2],
        [n.trailingAnchor constraintLessThanOrEqualToAnchor:arrow.leadingAnchor constant:-8],
        [arrow.trailingAnchor constraintEqualToAnchor:b.trailingAnchor constant:-14],
        [arrow.centerYAnchor constraintEqualToAnchor:b.centerYAnchor],
        [b.heightAnchor constraintGreaterThanOrEqualToConstant:64]
    ]];
    [self.stack addArrangedSubview:b];
}

- (void)rebuildPanel {
    [self clearStack];
    if (self.page != PTPageHome) {
        UIButton *back = [UIButton buttonWithType:UIButtonTypeSystem];
        [back setTitle:@"‹ Назад" forState:UIControlStateNormal];
        [back setTitleColor:PTAccent() forState:UIControlStateNormal];
        back.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
        back.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
        [back addTarget:self action:@selector(backTapped) forControlEvents:UIControlEventTouchUpInside];
        [self.stack addArrangedSubview:back];
    }
    switch (self.page) {
        case PTPageHome: {
            [self addInfo:@"Настройки мода" detail:@"Prosto Tok для TikTok 48.2.0 · локальные функции и оформление"];
            [self addHomeButton:@"Основные" note:@"Лента, фильтры, регион" page:PTPageMain];
            [self addHomeButton:@"Оформление" note:@"Форма и вращение аватара" page:PTPageAppearance];
            [self addHomeButton:@"Приколчик" note:@"Снег, метель, дождь" page:PTPageFun];
            [self addHomeButton:@"Дополнительно" note:@"Настройки и диагностика" page:PTPageExtra];
            [self addHomeButton:@"О проекте" note:@"Информация о моде" page:PTPageAbout];
            [self addHomeButton:@"Авторство и исходный проект" note:@"Автор мода и ссылки" page:PTPageCredits];
            [self addInfo:@"Prosto Tok" detail:@"Неофициальная модификация. Не связана с TikTok, Inc."];
            break;
        }
        case PTPageMain: {
            [self addSection:@"ЛЕНТА"];
            [self addToggle:@"Скрывать видео" key:@"feed.hideVideos"];
            [self addToggle:@"Скрывать фото-публикации" key:@"feed.hidePhotos"];
            [self addToggle:@"Скрывать рекламу" key:@"feed.hideAds"];
            [self addToggle:@"Скрывать LIVE" key:@"feed.hideLive"];
            NSString *authors = PTString(@"feed.authors"), *cards = PTString(@"feed.cards");
            [self addAction:@"Фильтр авторов и карточек" detail:[NSString stringWithFormat:@"Авторы: %@ · карточки: %@", authors.length ? authors : @"не выбрано", cards.length ? cards : @"не выбрано"] selector:@selector(openFeedLists)];
            [self addAction:@"Фильтр по возрасту публикации" detail:[self ageSummary] selector:@selector(openAge)];
            [self addSection:@"РЕГИОН"];
            [self addToggle:@"Подмена региона" key:@"region.enabled"];
            [self addAction:@"Регион TikTok" detail:[NSString stringWithFormat:@"Выбрано: %@", PTRegionDisplayName()] selector:@selector(openRegion)];
            [self addInfo:@"Что меняется" detail:@"Локаль: язык остаётся, код страны и часовой пояс меняются. Также подменяются доступные метаданные SIM. Регион аккаунта, IP и серверные рекомендации не гарантируются."];
            break;
        }
        case PTPageAppearance: {
            [self addSection:@"ФОРМА АВАТАРА"];
            NSArray *shapes = PTAvatarShapeNames();
            for (NSUInteger i = 0; i < shapes.count; i++) {
                [self addChoice:(NSString *)shapes[i] selected:(PTAvatarShapeIndex() == (NSInteger)i) key:@"avatar.shape" value:(NSInteger)i];
            }
            [self addSection:@"ВРАЩЕНИЕ"];
            [self addToggle:@"Вращать аватары" key:@"avatar.rotate"];
            NSArray *speeds = PTAvatarSpeeds();
            for (NSUInteger i = 0; i < speeds.count; i++) {
                NSNumber *speed = (NSNumber *)speeds[i];
                [self addChoice:[NSString stringWithFormat:@"%.2f×", speed.doubleValue] selected:(PTAvatarSpeedIndex() == (NSInteger)i) key:@"avatar.speed" value:(NSInteger)i];
            }
            [self addInfo:@"Область применения" detail:@"Только аватары, чей класс или родитель содержит avatar, userhead, headimage или profileimage. Обычные картинки, стикеры и обложки не затрагиваются."];
            break;
        }
        case PTPageFun: {
            [self addSection:@"ПОГОДА"];
            [self addToggle:@"Снег" key:@"fun.snow"];
            [self addToggle:@"Метель" key:@"fun.blizzard"];
            [self addAction:@"Скорость снега" detail:[NSString stringWithFormat:@"%ld / 10 · нажми для выбора", (long)PTInteger(@"fun.snowSpeed")] selector:@selector(openSnowSpeed)];
            [self addToggle:@"Дождь" key:@"fun.rain"];
            [self addAction:@"Скорость дождя" detail:[NSString stringWithFormat:@"%ld / 10 · нажми для выбора", (long)PTInteger(@"fun.rainSpeed")] selector:@selector(openRainSpeed)];
            [self addInfo:@"Погода" detail:@"Прозрачный слой частиц поверх интерфейса. Не влияет на видео и звук; отключается переключателями."];
            [self addSection:@"ФЕЙК ОГОНЁК"];
            [self addInfo:@"Фейк огонёк" detail:@"Не адаптировано: подтверждённая точка интеграции серии в TikTok 48.2.0 не найдена. Неработающий переключатель не добавляется."];
            break;
        }
        case PTPageExtra: {
            [self addSection:@"НАСТРОЙКИ"];
            [self addAction:@"Экспорт настроек" detail:@"JSON-файл через меню «Поделиться»" selector:@selector(exportTapped)];
            [self addAction:@"Импорт настроек" detail:@"Выбрать JSON-файл. Неизвестные ключи игнорируются." selector:@selector(importTapped)];
            [self addSection:@"ДИАГНОСТИКА"];
            [self addAction:@"Диагностика и журнал" detail:@"Статус хуков и локальный журнал ошибок" selector:@selector(openDiagnostics)];
            [self addSection:@"НЕАДАПТИРОВАНО"];
            [self addInfo:@"Офлайн-выбор" detail:@"Не адаптировано: нативный лист офлайн-загрузок TikTok 48.2.0 не проверен."];
            [self addInfo:@"Сохранённые комментарии" detail:@"Не адаптировано: безопасная точка чтения комментариев без обхода авторизации не подтверждена."];
            break;
        }
        case PTPageAbout: {
            [self addSection:@"О ПРОЕКТЕ"];
            [self addInfo:@"Prosto Tok" detail:@"Неофициальная модификация TikTok для iOS. Сохраняет аккаунт и сервисы TikTok; не является отдельной социальной сетью."];
            [self addInfo:@"Версия порта" detail:[NSString stringWithFormat:@"0.2.0 · цель TikTok %@ (%@)", PTTargetVersion, PTTargetBuild]];
            [self addInfo:@"Проверка IPA" detail:@"48.2.0 (482034), arm64, 4257 ZIP-записей, MusicallyCore около 940 МБ, сторонние модифицирующие dylib не найдены. Запуск на устройстве не проверялся."];
            [self addInfo:@"Ограничения" detail:@"Хуки зависят от внутренних классов TikTok. Неподтверждённые на 48.2.0 точки не включают функцию. Серверный регион аккаунта не меняется."];
            break;
        }
        case PTPageCredits: {
            [self addSection:@"АВТОРСТВО И ИСХОДНЫЙ ПРОЕКТ"];
            [self addInfo:@"Автор мода Prosto Tok для iOS" detail:@"eldar2013 (Eldar Nahusev)"];
            [self addAction:@"Исходники iOS-порта" detail:@"Dropbox · папка skytok" selector:@selector(openDropbox)];
            [self addAction:@"Android-версия Prosto Tok" detail:@"github.com/eldar2013/Prosto-Tok · work/prostotok-margyt-adaptation" selector:@selector(openAndroid)];
            [self addSection:@"ИСХОДНЫЕ ПРОЕКТЫ"];
            [self addInfo:@"MargyT" detail:@"Оригинальный Android-проект: автор narezany. GNU GPL-3.0 с дополнительными условиями MargyT. Prosto Tok не является официальной сборкой MargyT."];
            [self addAction:@"MargyT · исходный проект" detail:@"https://git.narez.xyz/narezany/MargyT" selector:@selector(openMargyT)];
            [self addInfo:@"SkyTok" detail:@"© 2025–2026 @nebeesny (небесный). Использован как справочник по точкам интеграции; исходный код SkyTok в модуль не включён. Prosto Tok не является сборкой SkyTok."];
            [self addInfo:@"Prosto Tok" detail:@"Самостоятельная модификация. Не создана, не одобрена и не поддерживается авторами MargyT или SkyTok."];
            break;
        }
        case PTPageAge: {
            [self addSection:@"ВОЗРАСТ ПУБЛИКАЦИИ"];
            NSArray<NSNumber *> *ages = @[@0, @6, @12, @24, @48, @72, @120, @168];
            for (NSNumber *n in ages) {
                NSInteger h = n.integerValue;
                [self addChoice:[self ageLabel:h] selected:(PTInteger(@"feed.maxAgeHours") == h) key:@"feed.maxAgeHours" value:h];
            }
            [self addInfo:@"Как работает" detail:@"Скрывает публикации старше выбранного возраста. LIVE и реклама не отсекаются этим фильтром; ваши публикации сохраняются, если указан ваш ID."];
            break;
        }
        case PTPageRegion: {
            [self addSection:@"РЕГИОН TIKTOK"];
            NSArray *regions = PTRegionTable();
            for (NSUInteger i = 0; i < regions.count; i++) {
                NSDictionary *region = regions[i];
                NSString *name = (i == 0) ? @"Авто" : [NSString stringWithFormat:@"%@ %@", PTFlag(region[@"code"]), region[@"name"]];
                [self addChoice:name selected:(PTRegionIndex() == (NSInteger)i) key:@"region.index" value:(NSInteger)i];
            }
            [self addInfo:@"Важно" detail:@"Это локальный профиль региона: язык интерфейса сохраняется, меняются код страны, часовой пояс и доступные метаданные SIM. Аккаунт, IP и серверный регион TikTok не изменяются."];
            break;
        }
        case PTPageFeedLists: {
            [self addSection:@"АВТОРЫ И КАРТОЧКИ"];
            NSString *authors = PTString(@"feed.authors"), *cards = PTString(@"feed.cards"), *uid = PTString(@"feed.myUID");
            [self addAction:@"Авторы" detail:authors.length ? authors : @"Список пуст · @username, uniqueID или uid через запятую" selector:@selector(editAuthors)];
            [self addAction:@"Типы карточек" detail:cards.length ? cards : @"Список пуст · числовые типы через запятую" selector:@selector(editCards)];
            [self addAction:@"Мой ID" detail:uid.length ? uid : @"Не задан · нужен, чтобы не скрывать свои публикации" selector:@selector(editMyUID)];
            [self addInfo:@"Как работает" detail:@"Авторы сравниваются по уникальному имени, uid и короткому ID. Карточки — по recommendCardType/cardType. Неизвестные элементы ленты не удаляются."];
            break;
        }
        case PTPageDiagnostics: {
            [self addSection:@"СОСТОЯНИЕ ХУКОВ"];
            UITextView *tv = [UITextView new];
            tv.editable = NO; tv.selectable = YES; tv.scrollEnabled = YES;
            tv.backgroundColor = PTCard();
            tv.layer.cornerRadius = 12;
            tv.textColor = [UIColor colorWithWhite:0.86 alpha:1];
            tv.font = [UIFont monospacedSystemFontOfSize:10.5 weight:UIFontWeightRegular];
            tv.textContainerInset = UIEdgeInsetsMake(10, 10, 10, 10);
            tv.text = [NSString stringWithFormat:@"%@\n\n%@", PTHookStatusText(), PTLogText()];
            [tv.heightAnchor constraintEqualToConstant:380].active = YES;
            [self.stack addArrangedSubview:tv];
            [self addAction:@"Скопировать журнал" detail:@"Статус хуков и последние записи" selector:@selector(copyDiagnostics)];
            [self addAction:@"Очистить журнал" detail:@"Удалить локальные записи" selector:@selector(clearLogTapped)];
            break;
        }
    }
}

- (NSString *)ageLabel:(NSInteger)hours {
    if (hours <= 0) return @"Выкл";
    return [NSString stringWithFormat:@"Не старше %ld ч", (long)hours];
}
- (NSString *)ageSummary { return [self ageLabel:PTInteger(@"feed.maxAgeHours")]; }

- (void)homeTapped:(UIButton *)sender {
    self.page = (PTPage)sender.tag;
    [self rebuildPanel];
    [self.scrollView setContentOffset:CGPointZero animated:NO];
}
- (void)backTapped {
    switch (self.page) {
        case PTPageAge: case PTPageRegion: case PTPageFeedLists: self.page = PTPageMain; break;
        case PTPageDiagnostics: self.page = PTPageExtra; break;
        default: self.page = PTPageHome; break;
    }
    [self rebuildPanel];
    [self.scrollView setContentOffset:CGPointZero animated:NO];
}
- (void)switchChanged:(UISwitch *)sender {
    NSString *key = sender.accessibilityIdentifier;
    if (!key.length) return;
    PTSetBool(key, sender.isOn);
    PTRefreshAll();
}
- (void)choiceTapped:(UIButton *)sender {
    NSString *key = sender.accessibilityIdentifier;
    if (!key.length) return;
    NSInteger value = sender.tag;
    PTClampInteger(key, &value);
    PTSetInteger(key, value);
    PTRefreshAll();
    [self rebuildPanel];
}

- (void)openFeedLists { self.page = PTPageFeedLists; [self rebuildPanel]; [self.scrollView setContentOffset:CGPointZero animated:NO]; }
- (void)openAge { self.page = PTPageAge; [self rebuildPanel]; [self.scrollView setContentOffset:CGPointZero animated:NO]; }
- (void)openRegion { self.page = PTPageRegion; [self rebuildPanel]; [self.scrollView setContentOffset:CGPointZero animated:NO]; }
- (void)openDiagnostics { self.page = PTPageDiagnostics; [self rebuildPanel]; [self.scrollView setContentOffset:CGPointZero animated:NO]; }

- (void)editTextForKey:(NSString *)key title:(NSString *)title hint:(NSString *)hint {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:title message:hint preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.text = PTString(key);
        tf.autocorrectionType = UITextAutocorrectionTypeNo;
        tf.autocapitalizationType = UITextAutocapitalizationTypeNone;
    }];
    [a addAction:[UIAlertAction actionWithTitle:@"Отмена" style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:@"Сохранить" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *act) {
        PTSetString(key, a.textFields.firstObject.text ?: @"");
        [self rebuildPanel];
    }]];
    [self presentViewController:a animated:YES completion:nil];
}
- (void)editAuthors { [self editTextForKey:@"feed.authors" title:@"Авторы" hint:@"@username, uniqueID или uid через запятую"]; }
- (void)editCards { [self editTextForKey:@"feed.cards" title:@"Типы карточек" hint:@"Числовые типы через запятую, например 1, 2"]; }
- (void)editMyUID { [self editTextForKey:@"feed.myUID" title:@"Мой ID" hint:@"Ваш uid или @username, чтобы свои публикации не скрывались"]; }

- (void)chooseSpeedForKey:(NSString *)key title:(NSString *)title {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:title message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    for (int i = 1; i <= 10; i++) {
        [a addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:@"%d / 10", i] style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *act) {
            PTSetInteger(key, i);
            PTWeatherRefresh();
            [self rebuildPanel];
        }]];
    }
    [a addAction:[UIAlertAction actionWithTitle:@"Отмена" style:UIAlertActionStyleCancel handler:nil]];
    if (a.popoverPresentationController) {
        a.popoverPresentationController.sourceView = self.panel;
        a.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(self.panel.bounds), CGRectGetMidY(self.panel.bounds), 1, 1);
    }
    [self presentViewController:a animated:YES completion:nil];
}
- (void)openSnowSpeed { [self chooseSpeedForKey:@"fun.snowSpeed" title:@"Скорость снега"]; }
- (void)openRainSpeed { [self chooseSpeedForKey:@"fun.rainSpeed" title:@"Скорость дождя"]; }

- (void)exportTapped {
    NSError *error = nil;
    if (!PTExportSettings(self, &error)) [self showAlert:@"Экспорт не выполнен" message:error.localizedDescription ?: @"Не удалось создать JSON."];
}
- (void)importTapped { PTImportSettings(self); }
- (void)copyDiagnostics {
    UIPasteboard.generalPasteboard.string = [NSString stringWithFormat:@"%@\n\n%@", PTHookStatusText(), PTLogText()];
    [self showToast:@"Журнал скопирован"];
}
- (void)clearLogTapped { PTClearLog(); [self rebuildPanel]; [self showToast:@"Журнал очищен"]; }
- (void)openURL:(NSString *)string {
    NSURL *u = [NSURL URLWithString:string];
    if (!u) return;
    [UIApplication.sharedApplication openURL:u options:@{} completionHandler:nil];
}
- (void)openDropbox { [self openURL:@"https://www.dropbox.com/scl/fo/6jrod5wpcbtl2f9msad7s/ANW9HBifk00lIbNUzJejoCI?rlkey=4s5pmlqkm7ijl5zpz4q76iejo&dl=0"]; }
- (void)openAndroid { [self openURL:@"https://github.com/eldar2013/Prosto-Tok/tree/work/prostotok-margyt-adaptation"]; }
- (void)openMargyT { [self openURL:@"https://git.narez.xyz/narezany/MargyT"]; }

- (void)dragLauncher:(UIPanGestureRecognizer *)g {
    CGPoint t = [g translationInView:self.view];
    CGPoint c = self.launcher.center;
    c.x += t.x; c.y += t.y;
    c.x = MIN(MAX(37, c.x), CGRectGetWidth(self.view.bounds) - 37);
    c.y = MIN(MAX(self.view.safeAreaInsets.top + 37, c.y), CGRectGetHeight(self.view.bounds) - self.view.safeAreaInsets.bottom - 37);
    self.launcher.center = c;
    [g setTranslation:CGPointZero inView:self.view];
    if (g.state == UIGestureRecognizerStateEnded || g.state == UIGestureRecognizerStateCancelled) {
        NSUserDefaults *d = PTDefaults();
        [d setDouble:c.x forKey:@"launcher.centerX"];
        [d setDouble:c.y forKey:@"launcher.centerY"];
        [d synchronize];
        [self showToast:@"Положение кнопки сохранено"];
    }
}
- (void)togglePanel {
    self.panelVisible = !self.panelVisible;
    self.panel.hidden = !self.panelVisible;
    self.launcher.hidden = self.panelVisible;
    if (self.panelVisible) {
        self.page = PTPageHome;
        [self rebuildPanel];
        [self.scrollView setContentOffset:CGPointZero animated:NO];
    }
}
@end

static UIWindow *gOverlayWindow;
static void PTInstallOverlay(void) {
    UIApplication *app = UIApplication.sharedApplication;
    UIWindowScene *scene = nil;
    for (UIScene *s in app.connectedScenes) {
        if ([s isKindOfClass:UIWindowScene.class] && s.activationState == UISceneActivationStateForegroundActive) {
            scene = (UIWindowScene *)s; break;
        }
    }
    if (!scene) {
        for (UIScene *s in app.connectedScenes) if ([s isKindOfClass:UIWindowScene.class]) { scene = (UIWindowScene *)s; break; }
    }
    if (!scene) { PTLog(@"overlay: нет UIWindowScene, меню не установлено"); return; }
    gOverlayWindow = [[UIWindow alloc] initWithWindowScene:scene];
    gOverlayWindow.frame = scene.coordinateSpace.bounds;
    gOverlayWindow.windowLevel = UIWindowLevelAlert - 1.0;
    gOverlayWindow.backgroundColor = UIColor.clearColor;
    gOverlayWindow.rootViewController = [PTOverlayController new];
    gOverlayWindow.hidden = NO;
    PTLog(@"overlay: меню PT установлено");
}

__attribute__((constructor))
static void ProstoTokRuntimeInitialize(void) {
    @autoreleasepool {
        NSBundle *bundle = NSBundle.mainBundle;
        if (![bundle.bundleIdentifier isEqualToString:@"com.zhiliaoapp.musically"]) return;
        NSString *version = [bundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"";
        NSString *build = [bundle objectForInfoDictionaryKey:@"CFBundleVersion"] ?: @"";
        if (![version isEqualToString:PTTargetVersion]) {
            NSLog(@"[Prosto Tok] runtime built for %@, host is %@ (%@), not loading", PTTargetVersion, version, build);
            return;
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            PTInstallHooks();
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.45 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                PTInstallOverlay();
            });
        });
    }
}
