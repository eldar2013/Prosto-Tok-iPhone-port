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
    static NSUserDefaults *defaults;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        defaults = [[NSUserDefaults alloc] initWithSuiteName:PTDefaultsSuite] ?: NSUserDefaults.standardUserDefaults;
    });
    return defaults;
}

// Cached snapshot of settings. Reading NSUserDefaults (or allocating a new
// suite object) inside hot hooks such as feed setters or image-view layout was
// a major source of main-thread stalls. Every mutation refreshes this cache.
typedef struct {
    BOOL hideAds, hideLive, hidePhotos, hideVideos;
    NSInteger maxAgeHours;
    NSString *authors, *cards, *myUID;
    BOOL feedAny;
    BOOL regionEnabled, regionActive;
    NSInteger regionIndex;
    NSInteger avatarShape;
    BOOL avatarRotate;
    NSInteger avatarSpeed;
    BOOL avatarNeedsWork;
    BOOL snow, blizzard, rain;
    NSInteger snowSpeed, rainSpeed;
} PTSettingsSnapshot;

static PTSettingsSnapshot gS;
static NSString *gPTLanguageCode;

static void PTReloadSettings(void) {
    NSUserDefaults *d = PTDefaults();
    gS.hideAds = [d boolForKey:@"feed.hideAds"];
    gS.hideLive = [d boolForKey:@"feed.hideLive"];
    gS.hidePhotos = [d boolForKey:@"feed.hidePhotos"];
    gS.hideVideos = [d boolForKey:@"feed.hideVideos"];
    gS.maxAgeHours = [d integerForKey:@"feed.maxAgeHours"];
    if (gS.maxAgeHours < 0) gS.maxAgeHours = 0;
    if (gS.maxAgeHours > 168) gS.maxAgeHours = 168;
    gS.authors = [d stringForKey:@"feed.authors"] ?: @"";
    gS.cards = [d stringForKey:@"feed.cards"] ?: @"";
    gS.myUID = [d stringForKey:@"feed.myUID"] ?: @"";
    gS.feedAny = gS.hideAds || gS.hideLive || gS.hidePhotos || gS.hideVideos ||
                 gS.maxAgeHours > 0 || gS.authors.length > 0 || gS.cards.length > 0;

    gS.regionEnabled = [d boolForKey:@"region.enabled"];
    NSInteger ri = [d integerForKey:@"region.index"];
    gS.regionIndex = ri < 0 ? 0 : (ri > 11 ? 11 : ri);
    gS.regionActive = gS.regionEnabled && gS.regionIndex > 0;

    NSInteger shape = [d integerForKey:@"avatar.shape"];
    gS.avatarShape = shape < 0 ? 0 : (shape > 4 ? 4 : shape);
    gS.avatarRotate = [d boolForKey:@"avatar.rotate"];
    NSInteger speed = [d integerForKey:@"avatar.speed"];
    gS.avatarSpeed = speed < 0 ? 0 : (speed > 3 ? 3 : speed);
    gS.avatarNeedsWork = gS.avatarShape > 0 || gS.avatarRotate;

    gS.snow = [d boolForKey:@"fun.snow"];
    gS.blizzard = [d boolForKey:@"fun.blizzard"];
    gS.rain = [d boolForKey:@"fun.rain"];
    NSInteger ss = [d integerForKey:@"fun.snowSpeed"];
    NSInteger rs = [d integerForKey:@"fun.rainSpeed"];
    gS.snowSpeed = (ss < 1 || ss > 10) ? 5 : ss;
    gS.rainSpeed = (rs < 1 || rs > 10) ? 5 : rs;
}

static void PTSetBool(NSString *key, BOOL value) {
    [PTDefaults() setBool:value forKey:key];
    PTReloadSettings();
}
static void PTSetInteger(NSString *key, NSInteger value) {
    [PTDefaults() setInteger:value forKey:key];
    PTReloadSettings();
}
static void PTSetString(NSString *key, NSString *value) {
    NSUserDefaults *d = PTDefaults();
    if (value.length) [d setObject:value forKey:key]; else [d removeObjectForKey:key];
    PTReloadSettings();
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
    NSString *uid = gS.myUID;
    if (!uid.length) return NO;
    return [PTAuthorTokens(obj) containsObject:uid.lowercaseString];
}
static BOOL PTShouldHideFeedItem(id obj) {
    if (!gS.feedAny) return NO;
    NSString *cn = NSStringFromClass(object_getClass(obj));
    if (![cn isEqualToString:@"AWEAwemeModel"] && ![cn containsString:@"Aweme"]) return NO;
    if (gS.hideAds && PTIsAd(obj)) return YES;
    if (PTIsMine(obj)) return NO;
    if (gS.hideLive && PTIsLive(obj)) return YES;
    if (PTIsLive(obj)) return NO;
    if (gS.hidePhotos && PTIsPhoto(obj)) return YES;
    if (gS.hideVideos && PTIsVideo(obj)) return YES;

    if (gS.authors.length) {
        NSSet *blockedAuthors = PTTokenSet(gS.authors, YES);
        if (blockedAuthors.count) {
            for (NSString *t in PTAuthorTokens(obj)) if ([blockedAuthors containsObject:t]) return YES;
        }
    }
    if (gS.cards.length) {
        NSSet *blockedCards = PTTokenSet(gS.cards, NO);
        if (blockedCards.count) {
            for (NSString *k in @[@"recommendCardType", @"cardType", @"componentType"]) {
                id v = PTValue(obj, k);
                if ([v respondsToSelector:@selector(stringValue)] && [blockedCards containsObject:[v stringValue]]) return YES;
            }
        }
    }
    NSInteger maxHours = gS.maxAgeHours;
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
    if (!gS.feedAny) return list;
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
    NSInteger i = gS.regionIndex;
    NSArray *regions = PTRegionTable();
    NSInteger max = (NSInteger)regions.count - 1;
    return i < 0 ? 0 : (i > max ? max : i);
}
static NSDictionary *PTRegionInfo(void) {
    NSArray *regions = PTRegionTable();
    return regions[(NSUInteger)PTRegionIndex()];
}
static BOOL PTRegionActive(void) { return gS.regionActive; }
static NSString *PTRegionDisplayName(void) {
    NSDictionary *r = PTRegionInfo();
    NSString *code = r[@"code"];
    return code.length ? [NSString stringWithFormat:@"%@ %@", PTFlag(code), r[@"name"]] : @"Авто";
}
static NSString *PTLanguageCode(void) {
    if (gPTLanguageCode.length) return gPTLanguageCode;
    NSString *lang = nil;
    NSArray *locales = [NSLocale preferredLanguages];
    if ([locales isKindOfClass:NSArray.class]) lang = locales.firstObject;
    if (![lang isKindOfClass:NSString.class] || !lang.length) lang = @"en";
    NSRange cut = [lang rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"-_"]];
    if (cut.location != NSNotFound) lang = [lang substringToIndex:cut.location];
    if (!lang.length) lang = @"en";
    gPTLanguageCode = [lang copy];
    return gPTLanguageCode;
}
static NSLocale *PTRegionLocale(void) {
    static NSLocale *cached;
    static NSInteger cachedIndex = -1;
    NSInteger index = PTRegionIndex();
    if (cached && cachedIndex == index) return cached;
    NSDictionary *region = PTRegionInfo();
    NSString *code = region[@"code"];
    cached = [[NSLocale alloc] initWithLocaleIdentifier:[NSString stringWithFormat:@"%@_%@", PTLanguageCode(), code]];
    cachedIndex = index;
    return cached;
}

static IMP gOrigLocaleCurrent;
static IMP gOrigLocaleAuto;
static IMP gOrigSystemTZ;
static IMP gOrigLocalTZ;
static IMP gOrigCarrierMCC;
static IMP gOrigCarrierMNC;
static IMP gOrigCarrierISO;
static IMP gOrigCarrierName;
static _Thread_local int gPTHookDepth;

static id PTLocaleCurrent(id self, SEL _cmd) {
    if (gPTHookDepth == 0 && PTRegionActive()) {
        gPTHookDepth++;
        id value = PTRegionLocale();
        gPTHookDepth--;
        return value;
    }
    gPTHookDepth++;
    id value = gOrigLocaleCurrent ? ((id (*)(id, SEL))gOrigLocaleCurrent)(self, _cmd) : nil;
    gPTHookDepth--;
    return value;
}
static id PTLocaleAuto(id self, SEL _cmd) {
    if (gPTHookDepth == 0 && PTRegionActive()) {
        gPTHookDepth++;
        id value = PTRegionLocale();
        gPTHookDepth--;
        return value;
    }
    gPTHookDepth++;
    id value = gOrigLocaleAuto ? ((id (*)(id, SEL))gOrigLocaleAuto)(self, _cmd) : nil;
    gPTHookDepth--;
    return value;
}
static NSTimeZone *PTRegionTimeZone(void) {
    static NSTimeZone *cached;
    static NSInteger cachedIndex = -1;
    NSInteger index = PTRegionIndex();
    if (cached && cachedIndex == index) return cached;
    NSDictionary *region = PTRegionInfo();
    cached = [NSTimeZone timeZoneWithName:region[@"tz"]] ?: [NSTimeZone timeZoneWithName:@"America/New_York"];
    cachedIndex = index;
    return cached;
}
static NSTimeZone *PTTimeZoneSystem(id self, SEL _cmd) {
    if (gPTHookDepth == 0 && PTRegionActive()) {
        gPTHookDepth++;
        NSTimeZone *zone = PTRegionTimeZone();
        gPTHookDepth--;
        return zone;
    }
    gPTHookDepth++;
    NSTimeZone *zone = gOrigSystemTZ ? ((NSTimeZone *(*)(id, SEL))gOrigSystemTZ)(self, _cmd) : nil;
    gPTHookDepth--;
    return zone;
}
static NSTimeZone *PTTimeZoneLocal(id self, SEL _cmd) {
    if (gPTHookDepth == 0 && PTRegionActive()) {
        gPTHookDepth++;
        NSTimeZone *zone = PTRegionTimeZone();
        gPTHookDepth--;
        return zone;
    }
    gPTHookDepth++;
    NSTimeZone *zone = gOrigLocalTZ ? ((NSTimeZone *(*)(id, SEL))gOrigLocalTZ)(self, _cmd) : nil;
    gPTHookDepth--;
    return zone;
}
static NSString *PTCarrierMCC(id self, SEL _cmd) {
    if (gPTHookDepth == 0 && PTRegionActive()) {
        gPTHookDepth++;
        NSDictionary *region = PTRegionInfo();
        NSString *value = region[@"mcc"];
        gPTHookDepth--;
        return value;
    }
    gPTHookDepth++;
    NSString *value = gOrigCarrierMCC ? ((NSString *(*)(id, SEL))gOrigCarrierMCC)(self, _cmd) : nil;
    gPTHookDepth--;
    return value;
}
static NSString *PTCarrierMNC(id self, SEL _cmd) {
    if (gPTHookDepth == 0 && PTRegionActive()) {
        gPTHookDepth++;
        NSDictionary *region = PTRegionInfo();
        NSString *value = region[@"mnc"];
        gPTHookDepth--;
        return value;
    }
    gPTHookDepth++;
    NSString *value = gOrigCarrierMNC ? ((NSString *(*)(id, SEL))gOrigCarrierMNC)(self, _cmd) : nil;
    gPTHookDepth--;
    return value;
}
static NSString *PTCarrierISO(id self, SEL _cmd) {
    if (gPTHookDepth == 0 && PTRegionActive()) {
        gPTHookDepth++;
        NSDictionary *region = PTRegionInfo();
        NSString *value = [region[@"code"] lowercaseString];
        gPTHookDepth--;
        return value;
    }
    gPTHookDepth++;
    NSString *value = gOrigCarrierISO ? ((NSString *(*)(id, SEL))gOrigCarrierISO)(self, _cmd) : nil;
    gPTHookDepth--;
    return value;
}
static NSString *PTCarrierName(id self, SEL _cmd) {
    if (gPTHookDepth == 0 && PTRegionActive()) {
        gPTHookDepth++;
        NSDictionary *region = PTRegionInfo();
        NSString *value = region[@"name"];
        gPTHookDepth--;
        return value;
    }
    gPTHookDepth++;
    NSString *value = gOrigCarrierName ? ((NSString *(*)(id, SEL))gOrigCarrierName)(self, _cmd) : nil;
    gPTHookDepth--;
    return value;
}

// ---------------------------------------------------------------------------
// Avatar shapes and rotation
// ---------------------------------------------------------------------------

static NSArray<NSString *> *PTAvatarShapeNames(void) {
    return @[@"Круг", @"Квадрат", @"Клевер", @"Солнце", @"Печенье"];
}
static NSInteger PTAvatarShapeIndex(void) { return gS.avatarShape; }
static NSArray<NSNumber *> *PTAvatarSpeeds(void) { return @[@1.0, @1.25, @1.75, @2.0]; }
static NSInteger PTAvatarSpeedIndex(void) { return gS.avatarSpeed; }
static CGFloat PTAvatarSpeed(void) {
    NSArray<NSNumber *> *speeds = PTAvatarSpeeds();
    return [speeds[(NSUInteger)PTAvatarSpeedIndex()] doubleValue];
}
static BOOL PTAvatarNeedsWork(void) { return gS.avatarNeedsWork; }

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

static char kPTAvatarMaskKey, kPTAvatarOrigMaskKey, kPTAvatarOrigRadiusKey, kPTAvatarAppliedKey,
            kPTAvatarCandidateKey, kPTAvatarMaskShapeKey, kPTAvatarMaskBoundsKey;

static NSHashTable<UIImageView *> *PTAvatarTracked(void) {
    static NSHashTable *table;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ table = [NSHashTable weakObjectsHashTable]; });
    return table;
}
static NSTimer *gAvatarTimer;

static BOOL PTAvatarIsView(UIView *view) {
    NSNumber *cached = objc_getAssociatedObject(view, &kPTAvatarCandidateKey);
    if (cached.boolValue) return YES;
    BOOL found = NO;
    UIView *v = view;
    for (int depth = 0; v && depth < 8; depth++, v = v.superview) {
        NSString *name = NSStringFromClass(v.class).lowercaseString;
        if ([name containsString:@"avatar"] || [name containsString:@"userhead"] ||
            [name containsString:@"headimage"] || [name containsString:@"profileimage"] ||
            [name containsString:@"profile_image"] || [name containsString:@"useravatar"]) {
            found = YES;
            break;
        }
    }
    if (found) objc_setAssociatedObject(view, &kPTAvatarCandidateKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return found;
}

static void PTAvatarRestore(UIImageView *iv) {
    id orig = objc_getAssociatedObject(iv, &kPTAvatarOrigMaskKey);
    if (iv.layer.mask && [iv.layer.mask.name isEqualToString:@"pt.avatar.mask"]) {
        iv.layer.mask = (orig && orig != NSNull.null) ? orig : nil;
    }
    NSNumber *r = objc_getAssociatedObject(iv, &kPTAvatarOrigRadiusKey);
    if (r) iv.layer.cornerRadius = r.doubleValue;
    [iv.layer removeAnimationForKey:@"pt.avatar.spin"];
    objc_setAssociatedObject(iv, &kPTAvatarAppliedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(iv, &kPTAvatarMaskShapeKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(iv, &kPTAvatarMaskBoundsKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [PTAvatarTracked() removeObject:iv];
}

static void PTAvatarApply(UIImageView *iv) {
    if (![iv isKindOfClass:UIImageView.class]) return;
    BOOL needs = PTAvatarNeedsWork();
    BOOL applied = objc_getAssociatedObject(iv, &kPTAvatarAppliedKey) != nil;
    if (!needs && !applied) return;
    if (!PTAvatarIsView(iv)) {
        if (applied) PTAvatarRestore(iv);
        return;
    }
    CGRect bounds = iv.bounds;
    if (bounds.size.width < 8 || bounds.size.height < 8 || bounds.size.width > 320 || bounds.size.height > 320) return;
    if (!applied) {
        objc_setAssociatedObject(iv, &kPTAvatarMaskKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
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
        NSNumber *storedShape = objc_getAssociatedObject(iv, &kPTAvatarMaskShapeKey);
        NSValue *storedBounds = objc_getAssociatedObject(iv, &kPTAvatarMaskBoundsKey);
        BOOL same = storedShape && storedShape.integerValue == shape && storedBounds &&
                    CGRectEqualToRect(storedBounds.CGRectValue, bounds);
        if (!same) {
            [CATransaction begin];
            [CATransaction setDisableActions:YES];
            mask.frame = bounds;
            mask.path = PTAvatarPath(shape, bounds).CGPath;
            if (iv.layer.mask != mask) iv.layer.mask = mask;
            iv.layer.cornerRadius = 0;
            [CATransaction commit];
            objc_setAssociatedObject(iv, &kPTAvatarMaskShapeKey, @(shape), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            objc_setAssociatedObject(iv, &kPTAvatarMaskBoundsKey, [NSValue valueWithCGRect:bounds], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        } else if (iv.layer.mask != mask) {
            iv.layer.mask = mask;
        }
    }
    BOOL rotate = gS.avatarRotate;
    if (rotate) {
        CGFloat duration = 9.0 / MAX(0.25, PTAvatarSpeed());
        CABasicAnimation *existing = (CABasicAnimation *)[iv.layer animationForKey:@"pt.avatar.spin"];
        if (!existing || fabs(existing.duration - duration) > 0.02) {
            [iv.layer removeAnimationForKey:@"pt.avatar.spin"];
            CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"transform.rotation.z"];
            a.fromValue = @0;
            a.toValue = @(2.0 * M_PI);
            a.duration = duration;
            a.repeatCount = HUGE_VALF;
            a.removedOnCompletion = NO;
            a.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionLinear];
            [iv.layer addAnimation:a forKey:@"pt.avatar.spin"];
        }
    } else {
        [iv.layer removeAnimationForKey:@"pt.avatar.spin"];
    }
    if (shape == 0 && !rotate) PTAvatarRestore(iv);
    else [PTAvatarTracked() addObject:iv];
}

static void PTAvatarWalkView(UIView *root, NSUInteger *budget) {
    if (!root || *budget == 0) return;
    (*budget)--;
    if (root.hidden || root.alpha < 0.01) return;
    if ([root isKindOfClass:UIImageView.class]) {
        BOOL applied = objc_getAssociatedObject(root, &kPTAvatarAppliedKey) != nil;
        if (gS.avatarNeedsWork || applied) PTAvatarApply((UIImageView *)root);
    }
    for (UIView *sub in root.subviews) {
        PTAvatarWalkView(sub, budget);
        if (*budget == 0) return;
    }
}
static void PTAvatarWalkAll(void) {
    if (!NSThread.isMainThread) return;
    NSUInteger budget = 8000;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *w in ((UIWindowScene *)scene).windows) {
            PTAvatarWalkView(w, &budget);
            if (budget == 0) return;
        }
    }
}
static void PTAvatarRefresh(void) {
    if (!NSThread.isMainThread) { dispatch_async(dispatch_get_main_queue(), ^{ PTAvatarRefresh(); }); return; }
    if (!PTAvatarNeedsWork()) {
        NSArray<UIImageView *> *tracked = PTAvatarTracked().allObjects;
        for (UIImageView *iv in tracked) PTAvatarRestore(iv);
        [gAvatarTimer invalidate];
        gAvatarTimer = nil;
        PTLog(@"avatar: оформление выключено, исходный вид восстановлен");
        return;
    }
    PTAvatarWalkAll();
    if (!gAvatarTimer) {
        NSTimer *timer = [NSTimer timerWithTimeInterval:0.8 repeats:YES block:^(__unused NSTimer *t) {
            if (!gS.avatarNeedsWork || !NSThread.isMainThread) return;
            PTAvatarWalkAll();
        }];
        timer.tolerance = 0.25;
        [[NSRunLoop mainRunLoop] addTimer:timer forMode:NSRunLoopCommonModes];
        gAvatarTimer = timer;
    }
    PTLog(@"avatar: обновление применено (shape=%ld rotate=%d speed=%.2f), отслеживается %lu",
          (long)PTAvatarShapeIndex(), gS.avatarRotate, PTAvatarSpeed(),
          (unsigned long)PTAvatarTracked().count);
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
static BOOL PTWeatherActive(void) { return gS.snow || gS.blizzard || gS.rain; }
static UIWindow *PTKeyWindowForOverlay(void) {
    UIWindow *first = nil;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *w in ((UIWindowScene *)scene).windows) {
            if (w.hidden) continue;
            if (!first) first = w;
            if (w.isKeyWindow) return w;
        }
    }
    return first;
}
static void PTWeatherAttach(void) {
    if (!gWeather) gWeather = [[PTWeatherView alloc] initWithFrame:CGRectZero];
    UIWindow *win = PTKeyWindowForOverlay();
    if (!win) return;
    if (gWeather.superview != win) {
        [gWeather removeFromSuperview];
        gWeather.frame = win.bounds;
        gWeather.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [win addSubview:gWeather];
    } else if (!CGRectEqualToRect(gWeather.frame, win.bounds)) {
        gWeather.frame = win.bounds;
    }
}
static void PTWeatherRefresh(void) {
    if (!NSThread.isMainThread) { dispatch_async(dispatch_get_main_queue(), ^{ PTWeatherRefresh(); }); return; }
    BOOL snow = gS.snow, blizzard = gS.blizzard, rain = gS.rain;
    if (!(snow || blizzard || rain)) {
        if (gWeather) {
            gWeather.hidden = YES;
            gWeather.snowCell.birthRate = 0.0;
            gWeather.rainCell.birthRate = 0.0;
        }
        return;
    }
    PTWeatherAttach();
    if (!gWeather) return;
    NSInteger s = gS.snowSpeed, r = gS.rainSpeed;
    if (s < 1 || s > 10) s = 5;
    if (r < 1 || r > 10) r = 5;
    gWeather.snowCell.birthRate = (snow || blizzard) ? (blizzard ? 130.0 : 28.0) : 0.0;
    gWeather.snowCell.velocity = (blizzard ? 190.0 : 75.0) * (0.55 + 0.09 * s);
    gWeather.snowCell.velocityRange = blizzard ? 130.0 : 45.0;
    gWeather.snowCell.emissionRange = blizzard ? M_PI_2 : M_PI_4;
    gWeather.snowCell.xAcceleration = blizzard ? 95.0 : 12.0;
    gWeather.rainCell.birthRate = rain ? 85.0 : 0.0;
    gWeather.rainCell.velocity = 700.0 * (0.55 + 0.09 * r);
    gWeather.hidden = NO;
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
        PTReloadSettings();
        PTWeatherRefresh();
        PTAvatarRefresh();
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

static IMP gOrigSettingsViewDidAppear, gOrigSettingsViewDidLayout;
static void PTSettingsViewDidAppear(id self, SEL _cmd);
static void PTSettingsViewDidLayout(id self, SEL _cmd);

static void PTInstallHooks(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        PTReloadSettings();
        PTLanguageCode();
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

        PTSwizzle(@"TTKSettingsViewController", @"viewDidAppear:", (IMP)PTSettingsViewDidAppear, &gOrigSettingsViewDidAppear, NO);
        PTSwizzle(@"TTKSettingsViewController", @"viewDidLayoutSubviews", (IMP)PTSettingsViewDidLayout, &gOrigSettingsViewDidLayout, NO);

        [[NSNotificationCenter defaultCenter] addObserverForName:UIWindowDidBecomeKeyNotification
                                                          object:nil
                                                           queue:NSOperationQueue.mainQueue
                                                      usingBlock:^(__unused NSNotification *n) {
            if (PTWeatherActive()) PTWeatherRefresh();
        }];
        PTWeatherRefresh();
        PTAvatarRefresh();
    });
}

#if 0 // Legacy floating PT overlay — replaced by the in-Settings entry point below.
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

#endif

// ---------------------------------------------------------------------------
// In-app settings UI, opened from TikTok: Settings → Prosto Tok
// ---------------------------------------------------------------------------

typedef NS_ENUM(NSInteger, PTPage) {
    PTPageHome = 0, PTPageMain, PTPageAppearance, PTPageFun, PTPageAbout, PTPageCredits,
    PTPageAge, PTPageRegion, PTPageFeedLists, PTPageDiagnostics
};

@interface PTShapeIconView : UIView
@property (nonatomic, assign) NSInteger shapeIndex;
@property (nonatomic, strong) UIColor *fillColor;
@end
@implementation PTShapeIconView
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = UIColor.clearColor;
        self.opaque = NO;
        self.contentMode = UIViewContentModeRedraw;
    }
    return self;
}
- (void)setShapeIndex:(NSInteger)shapeIndex { _shapeIndex = shapeIndex; [self setNeedsDisplay]; }
- (void)setFillColor:(UIColor *)fillColor { _fillColor = fillColor; [self setNeedsDisplay]; }
- (void)drawRect:(CGRect)rect {
    [(_fillColor ?: UIColor.whiteColor) setFill];
    [PTAvatarPath(_shapeIndex, CGRectInset(self.bounds, 3, 3)) fill];
}
@end

@interface PTEntryRowView : UIView
@property (nonatomic, copy) void (^onTap)(void);
@end
@implementation PTEntryRowView {
    UIView *_card;
    UIImageView *_icon;
    UILabel *_title;
    UILabel *_chevron;
}
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = UIColor.clearColor;
        _card = [UIView new];
        _card.backgroundColor = UIColor.secondarySystemGroupedBackgroundColor;
        _card.layer.cornerRadius = 12;
        if (@available(iOS 13.0, *)) _card.layer.cornerCurve = kCALayerCornerCurveContinuous;
        [self addSubview:_card];
        _icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"music.note"]];
        _icon.tintColor = PTAccent();
        _icon.contentMode = UIViewContentModeScaleAspectFit;
        [self addSubview:_icon];
        _title = [UILabel new];
        _title.text = @"Настройки Prosto Tok";
        _title.font = [UIFont systemFontOfSize:17 weight:UIFontWeightRegular];
        _title.textColor = UIColor.labelColor;
        [self addSubview:_title];
        _chevron = [UILabel new];
        _chevron.text = @"›";
        _chevron.font = [UIFont systemFontOfSize:22 weight:UIFontWeightMedium];
        _chevron.textColor = UIColor.tertiaryLabelColor;
        [self addSubview:_chevron];
        [self addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapped)]];
        self.isAccessibilityElement = YES;
        self.accessibilityLabel = @"Настройки Prosto Tok";
        self.accessibilityTraits = UIAccessibilityTraitButton;
    }
    return self;
}
- (void)tapped { if (self.onTap) self.onTap(); }
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width, h = self.bounds.size.height;
    _card.frame = CGRectMake(16, 8, MAX(0, w - 32), MAX(0, h - 16));
    CGFloat ch = _card.bounds.size.height;
    _icon.frame = CGRectMake(12, (ch - 22) / 2.0, 22, 22);
    _title.frame = CGRectMake(44, (ch - 22) / 2.0, MAX(0, _card.bounds.size.width - 44 - 34), 22);
    _chevron.frame = CGRectMake(_card.bounds.size.width - 28, (ch - 26) / 2.0, 20, 26);
}
@end

@interface PTSettingsPageController : UIViewController
@property (nonatomic, assign) PTPage page;
@property (nonatomic, strong) UIScrollView *scroll;
@property (nonatomic, strong) UIStackView *stack;
@property (nonatomic, strong) NSMutableDictionary<NSString *, UILabel *> *sliderLabels;
- (instancetype)initWithPage:(PTPage)page;
- (void)rebuildPage;
- (void)addAvatarSpeedControl;
- (void)handleSettingsChanged:(NSNotification *)notification;
- (void)dismissSettings;
- (void)homeTapped:(UIButton *)sender;
- (void)shapeTapped:(UIButton *)sender;
- (void)avatarSpeedChanged:(UISegmentedControl *)sender;
- (void)sliderChanged:(UISlider *)sender;
- (void)switchChanged:(UISwitch *)sender;
- (void)choiceTapped:(UIButton *)sender;
- (void)openFeedLists;
- (void)openAge;
- (void)openRegion;
- (void)openDiagnostics;
- (void)editAuthors;
- (void)editCards;
- (void)editMyUID;
- (void)exportTapped;
- (void)importTapped;
- (void)copyDiagnostics;
- (void)clearLogTapped;
- (void)openDropbox;
- (void)openAndroid;
- (void)openMargyT;
- (NSString *)ageLabel:(NSInteger)hours;
@end

@implementation PTSettingsPageController

- (instancetype)initWithPage:(PTPage)page {
    if ((self = [super initWithNibName:nil bundle:nil])) {
        _page = page;
        _sliderLabels = [NSMutableDictionary dictionary];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = PTGraphite();
    self.title = @"Prosto Tok";
    if (@available(iOS 14.0, *)) self.navigationItem.backButtonDisplayMode = UINavigationItemBackButtonDisplayModeMinimal;
    if (self.page == PTPageHome) {
        UIBarButtonItem *back = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"chevron.backward"]
                                                                 style:UIBarButtonItemStylePlain
                                                                target:self
                                                                action:@selector(dismissSettings)];
        self.navigationItem.leftBarButtonItem = back;
    }

    self.scroll = [[UIScrollView alloc] init];
    self.scroll.alwaysBounceVertical = YES;
    self.scroll.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.scroll];

    self.stack = [[UIStackView alloc] init];
    self.stack.axis = UILayoutConstraintAxisVertical;
    self.stack.spacing = 10;
    self.stack.translatesAutoresizingMaskIntoConstraints = NO;
    [self.scroll addSubview:self.stack];

    [NSLayoutConstraint activateConstraints:@[
        [self.scroll.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
        [self.scroll.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.scroll.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.scroll.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [self.stack.topAnchor constraintEqualToAnchor:self.scroll.contentLayoutGuide.topAnchor constant:16],
        [self.stack.bottomAnchor constraintEqualToAnchor:self.scroll.contentLayoutGuide.bottomAnchor constant:-24],
        [self.stack.leadingAnchor constraintEqualToAnchor:self.scroll.contentLayoutGuide.leadingAnchor constant:18],
        [self.stack.trailingAnchor constraintEqualToAnchor:self.scroll.contentLayoutGuide.trailingAnchor constant:-18],
        [self.stack.widthAnchor constraintEqualToAnchor:self.scroll.frameLayoutGuide.widthAnchor constant:-36]
    ]];

    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(handleSettingsChanged:) name:PTDidChangeNotification object:nil];
    [self rebuildPage];
}

- (void)handleSettingsChanged:(__unused NSNotification *)notification {
    dispatch_async(dispatch_get_main_queue(), ^{ [self rebuildPage]; });
}

- (void)dismissSettings { [self dismissViewControllerAnimated:YES completion:nil]; }

- (void)pushPage:(PTPage)page {
    PTSettingsPageController *vc = [[PTSettingsPageController alloc] initWithPage:page];
    [self.navigationController pushViewController:vc animated:YES];
}

- (UILabel *)label:(NSString *)text size:(CGFloat)size weight:(UIFontWeight)weight color:(UIColor *)color {
    UILabel *l = [UILabel new];
    l.text = text;
    l.textColor = color;
    l.font = [UIFont systemFontOfSize:size weight:weight];
    l.numberOfLines = 0;
    return l;
}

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
    [self.sliderLabels removeAllObjects];
}

- (void)addSection:(NSString *)title {
    UIView *wrap = [UIView new];
    UILabel *l = [self label:title size:12 weight:UIFontWeightBold color:PTAccent()];
    l.translatesAutoresizingMaskIntoConstraints = NO;
    [wrap addSubview:l];
    [NSLayoutConstraint activateConstraints:@[
        [l.leadingAnchor constraintEqualToAnchor:wrap.leadingAnchor constant:4],
        [l.trailingAnchor constraintEqualToAnchor:wrap.trailingAnchor],
        [l.topAnchor constraintEqualToAnchor:wrap.topAnchor constant:8],
        [l.bottomAnchor constraintEqualToAnchor:wrap.bottomAnchor]
    ]];
    [self.stack addArrangedSubview:wrap];
}

- (void)addFootNote:(NSString *)text {
    UILabel *l = [self label:text size:11.5 weight:UIFontWeightRegular color:PTMuted()];
    l.textAlignment = NSTextAlignmentCenter;
    [self.stack addArrangedSubview:l];
}

- (void)addInfo:(NSString *)title detail:(NSString *)detail {
    UIStackView *v = [[UIStackView alloc] init];
    v.axis = UILayoutConstraintAxisVertical;
    v.spacing = 3;
    if (title.length) [v addArrangedSubview:[self label:title size:14 weight:UIFontWeightSemibold color:UIColor.whiteColor]];
    if (detail.length) [v addArrangedSubview:[self label:detail size:12 weight:UIFontWeightRegular color:PTMuted()]];
    v.layoutMarginsRelativeArrangement = YES;
    v.layoutMargins = UIEdgeInsetsMake(6, 4, 6, 4);
    [self.stack addArrangedSubview:v];
}

- (void)addToggle:(NSString *)title key:(NSString *)key {
    UIView *row = [UIView new];
    row.backgroundColor = PTCard();
    row.layer.cornerRadius = 12;
    UILabel *l = [self label:title size:15 weight:UIFontWeightRegular color:UIColor.whiteColor];
    l.translatesAutoresizingMaskIntoConstraints = NO;
    UISwitch *sw = [[UISwitch alloc] init];
    sw.translatesAutoresizingMaskIntoConstraints = NO;
    sw.onTintColor = PTAccent();
    sw.on = [PTDefaults() boolForKey:key];
    sw.accessibilityIdentifier = key;
    sw.accessibilityLabel = title;
    [sw addTarget:self action:@selector(switchChanged:) forControlEvents:UIControlEventValueChanged];
    [row addSubview:l];
    [row addSubview:sw];
    [NSLayoutConstraint activateConstraints:@[
        [l.leadingAnchor constraintEqualToAnchor:row.leadingAnchor constant:14],
        [l.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
        [l.trailingAnchor constraintLessThanOrEqualToAnchor:sw.leadingAnchor constant:-10],
        [sw.trailingAnchor constraintEqualToAnchor:row.trailingAnchor constant:-12],
        [sw.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
        [row.heightAnchor constraintGreaterThanOrEqualToConstant:50]
    ]];
    [self.stack addArrangedSubview:row];
}

- (void)addAction:(NSString *)title detail:(NSString *)detail selector:(SEL)selector {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    b.backgroundColor = PTCard();
    b.layer.cornerRadius = 12;
    b.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
    b.contentEdgeInsets = UIEdgeInsetsMake(10, 14, 10, 14);
    NSString *caption = detail.length ? [NSString stringWithFormat:@"%@\n%@", title, detail] : title;
    NSMutableParagraphStyle *ps = [NSMutableParagraphStyle new];
    ps.lineSpacing = 2;
    NSMutableAttributedString *att = [[NSMutableAttributedString alloc] initWithString:caption attributes:@{NSParagraphStyleAttributeName: ps}];
    [att addAttribute:NSFontAttributeName value:[UIFont systemFontOfSize:15 weight:UIFontWeightRegular] range:NSMakeRange(0, title.length)];
    [att addAttribute:NSForegroundColorAttributeName value:UIColor.whiteColor range:NSMakeRange(0, title.length)];
    if (detail.length) {
        NSRange r = NSMakeRange(title.length + 1, caption.length - title.length - 1);
        [att addAttribute:NSFontAttributeName value:[UIFont systemFontOfSize:12 weight:UIFontWeightRegular] range:r];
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
    b.layer.cornerRadius = 12;
    b.tag = value;
    b.accessibilityIdentifier = key;
    [b addTarget:self action:@selector(choiceTapped:) forControlEvents:UIControlEventTouchUpInside];
    UILabel *l = [self label:title size:15 weight:UIFontWeightRegular color:UIColor.whiteColor];
    l.translatesAutoresizingMaskIntoConstraints = NO;
    UILabel *check = [self label:selected ? @"✓" : @"" size:16 weight:UIFontWeightBold color:PTAccent()];
    check.translatesAutoresizingMaskIntoConstraints = NO;
    [b addSubview:l];
    [b addSubview:check];
    [NSLayoutConstraint activateConstraints:@[
        [l.leadingAnchor constraintEqualToAnchor:b.leadingAnchor constant:14],
        [l.centerYAnchor constraintEqualToAnchor:b.centerYAnchor],
        [l.trailingAnchor constraintLessThanOrEqualToAnchor:check.leadingAnchor constant:-8],
        [check.trailingAnchor constraintEqualToAnchor:b.trailingAnchor constant:-14],
        [check.centerYAnchor constraintEqualToAnchor:b.centerYAnchor],
        [b.heightAnchor constraintGreaterThanOrEqualToConstant:48]
    ]];
    [self.stack addArrangedSubview:b];
}

- (void)addHomeButton:(NSString *)title note:(NSString *)note icon:(NSString *)icon page:(PTPage)page {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    b.backgroundColor = PTCard();
    b.layer.cornerRadius = 16;
    b.tag = page;
    [b addTarget:self action:@selector(homeTapped:) forControlEvents:UIControlEventTouchUpInside];

    UIImageView *iconView = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:icon]];
    iconView.tintColor = PTAccent();
    iconView.contentMode = UIViewContentModeScaleAspectFit;
    iconView.backgroundColor = [PTAccent() colorWithAlphaComponent:0.16];
    iconView.layer.cornerRadius = 17;
    iconView.translatesAutoresizingMaskIntoConstraints = NO;
    [b addSubview:iconView];

    UILabel *t = [self label:title size:17 weight:UIFontWeightSemibold color:UIColor.whiteColor];
    UILabel *n = [self label:note size:11.5 weight:UIFontWeightRegular color:PTMuted()];
    UILabel *arrow = [self label:@"›" size:26 weight:UIFontWeightLight color:PTAccent()];
    for (UILabel *l in @[t, n, arrow]) { l.translatesAutoresizingMaskIntoConstraints = NO; [b addSubview:l]; }
    [NSLayoutConstraint activateConstraints:@[
        [iconView.leadingAnchor constraintEqualToAnchor:b.leadingAnchor constant:14],
        [iconView.centerYAnchor constraintEqualToAnchor:b.centerYAnchor],
        [iconView.widthAnchor constraintEqualToConstant:34],
        [iconView.heightAnchor constraintEqualToConstant:34],
        [t.leadingAnchor constraintEqualToAnchor:iconView.trailingAnchor constant:14],
        [t.topAnchor constraintEqualToAnchor:b.topAnchor constant:12],
        [t.trailingAnchor constraintLessThanOrEqualToAnchor:arrow.leadingAnchor constant:-8],
        [n.leadingAnchor constraintEqualToAnchor:t.leadingAnchor],
        [n.topAnchor constraintEqualToAnchor:t.bottomAnchor constant:2],
        [n.trailingAnchor constraintLessThanOrEqualToAnchor:arrow.leadingAnchor constant:-8],
        [arrow.trailingAnchor constraintEqualToAnchor:b.trailingAnchor constant:-14],
        [arrow.centerYAnchor constraintEqualToAnchor:b.centerYAnchor],
        [b.heightAnchor constraintGreaterThanOrEqualToConstant:66]
    ]];
    [self.stack addArrangedSubview:b];
}

- (UIButton *)shapeButton:(NSString *)title index:(NSInteger)index {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    b.tag = index;
    BOOL selected = (gS.avatarShape == index);
    b.backgroundColor = selected ? [PTAccent() colorWithAlphaComponent:0.18] : UIColor.clearColor;
    b.layer.cornerRadius = 14;
    b.layer.borderWidth = selected ? 1.5 : 0.0;
    b.layer.borderColor = selected ? PTAccent().CGColor : UIColor.clearColor.CGColor;
    [b addTarget:self action:@selector(shapeTapped:) forControlEvents:UIControlEventTouchUpInside];

    PTShapeIconView *icon = [[PTShapeIconView alloc] initWithFrame:CGRectZero];
    icon.translatesAutoresizingMaskIntoConstraints = NO;
    icon.shapeIndex = index;
    icon.fillColor = selected ? PTAccent() : [UIColor colorWithWhite:0.86 alpha:1];
    UILabel *label = [self label:title size:12.5 weight:UIFontWeightMedium color:(selected ? PTAccent() : PTMuted())];
    label.textAlignment = NSTextAlignmentCenter;
    label.translatesAutoresizingMaskIntoConstraints = NO;
    [b addSubview:icon];
    [b addSubview:label];
    [NSLayoutConstraint activateConstraints:@[
        [b.heightAnchor constraintGreaterThanOrEqualToConstant:88],
        [icon.topAnchor constraintEqualToAnchor:b.topAnchor constant:12],
        [icon.centerXAnchor constraintEqualToAnchor:b.centerXAnchor],
        [icon.widthAnchor constraintEqualToConstant:38],
        [icon.heightAnchor constraintEqualToConstant:38],
        [label.topAnchor constraintEqualToAnchor:icon.bottomAnchor constant:6],
        [label.leadingAnchor constraintEqualToAnchor:b.leadingAnchor constant:4],
        [label.trailingAnchor constraintEqualToAnchor:b.trailingAnchor constant:-4],
        [label.bottomAnchor constraintLessThanOrEqualToAnchor:b.bottomAnchor constant:-8]
    ]];
    return b;
}

- (void)addAvatarShapeGrid {
    NSArray<NSString *> *names = PTAvatarShapeNames();
    UIStackView *row1 = [[UIStackView alloc] init];
    row1.axis = UILayoutConstraintAxisHorizontal; row1.distribution = UIStackViewDistributionFillEqually; row1.spacing = 8;
    UIStackView *row2 = [[UIStackView alloc] init];
    row2.axis = UILayoutConstraintAxisHorizontal; row2.distribution = UIStackViewDistributionFillEqually; row2.spacing = 8;
    for (NSUInteger i = 0; i < names.count; i++) {
        UIButton *b = [self shapeButton:names[i] index:(NSInteger)i];
        if (i < 3) [row1 addArrangedSubview:b]; else [row2 addArrangedSubview:b];
    }
    [row2 addArrangedSubview:[UIView new]];
    UIStackView *grid = [[UIStackView alloc] init];
    grid.axis = UILayoutConstraintAxisVertical; grid.spacing = 8;
    [grid addArrangedSubview:row1];
    [grid addArrangedSubview:row2];
    [self.stack addArrangedSubview:grid];
}

- (void)addSpeedSlider:(NSString *)title key:(NSString *)key {
    UIView *row = [UIView new];
    row.backgroundColor = PTCard();
    row.layer.cornerRadius = 12;

    UILabel *titleLabel = [self label:title size:15 weight:UIFontWeightRegular color:UIColor.whiteColor];
    NSInteger value = [key isEqualToString:@"fun.snowSpeed"] ? gS.snowSpeed : gS.rainSpeed;
    UILabel *valueLabel = [self label:[NSString stringWithFormat:@"%ld / 10", (long)value] size:14 weight:UIFontWeightMedium color:PTMuted()];
    valueLabel.textAlignment = NSTextAlignmentRight;
    self.sliderLabels[key] = valueLabel;

    UISlider *slider = [[UISlider alloc] init];
    slider.minimumValue = 1.0; slider.maximumValue = 10.0; slider.value = (float)value;
    slider.minimumTrackTintColor = PTAccent();
    slider.maximumTrackTintColor = [UIColor colorWithWhite:0.30 alpha:1];
    slider.thumbTintColor = PTAccent();
    slider.accessibilityIdentifier = key;
    slider.accessibilityLabel = title;
    [slider addTarget:self action:@selector(sliderChanged:) forControlEvents:UIControlEventValueChanged];

    for (UIView *v in @[titleLabel, valueLabel, slider]) { v.translatesAutoresizingMaskIntoConstraints = NO; [row addSubview:v]; }
    [NSLayoutConstraint activateConstraints:@[
        [titleLabel.leadingAnchor constraintEqualToAnchor:row.leadingAnchor constant:14],
        [titleLabel.topAnchor constraintEqualToAnchor:row.topAnchor constant:12],
        [valueLabel.trailingAnchor constraintEqualToAnchor:row.trailingAnchor constant:-14],
        [valueLabel.centerYAnchor constraintEqualToAnchor:titleLabel.centerYAnchor],
        [valueLabel.leadingAnchor constraintGreaterThanOrEqualToAnchor:titleLabel.trailingAnchor constant:8],
        [slider.leadingAnchor constraintEqualToAnchor:row.leadingAnchor constant:12],
        [slider.trailingAnchor constraintEqualToAnchor:row.trailingAnchor constant:-12],
        [slider.topAnchor constraintEqualToAnchor:titleLabel.bottomAnchor constant:4],
        [slider.bottomAnchor constraintEqualToAnchor:row.bottomAnchor constant:-12],
        [row.heightAnchor constraintGreaterThanOrEqualToConstant:76]
    ]];
    [self.stack addArrangedSubview:row];
}

- (void)rebuildPage {
    if (!self.stack) return;
    [self clearStack];
    switch (self.page) {
        case PTPageHome: {
            [self addHomeButton:@"Основные" note:@"Лента, фильтры, регион" icon:@"house.fill" page:PTPageMain];
            [self addHomeButton:@"Оформление" note:@"Форма и вращение аватара" icon:@"paintbrush.fill" page:PTPageAppearance];
            [self addHomeButton:@"Приколчик" note:@"Снег, метель, дождь" icon:@"wand.and.stars" page:PTPageFun];
            [self addHomeButton:@"О проекте" note:@"Информация, настройки и диагностика" icon:@"info.circle.fill" page:PTPageAbout];
            [self addHomeButton:@"Авторство и исходный проект" note:@"Автор мода и ссылки" icon:@"c.circle.fill" page:PTPageCredits];
            [self addFootNote:@"Независимая модификация Prosto Tok. Не связана с TikTok, Inc."];
            break;
        }
        case PTPageMain: {
            [self addSection:@"ОСНОВНЫЕ"];
            [self addToggle:@"Менять регион" key:@"region.enabled"];
            [self addToggle:@"Убирать видео" key:@"feed.hideVideos"];
            [self addToggle:@"Скрыть фото-посты" key:@"feed.hidePhotos"];
            [self addToggle:@"Убирать рекламу" key:@"feed.hideAds"];
            [self addToggle:@"Скрыть трансляции" key:@"feed.hideLive"];
            [self addSection:@"ФИЛЬТРЫ"];
            [self addAction:@"Регион TikTok" detail:[NSString stringWithFormat:@"Выбрано: %@", PTRegionDisplayName()] selector:@selector(openRegion)];
            NSString *authors = gS.authors, *cards = gS.cards;
            [self addAction:@"Фильтр авторов и карточек"
                     detail:[NSString stringWithFormat:@"Авторы: %@ · карточки: %@", authors.length ? authors : @"не выбрано", cards.length ? cards : @"не выбрано"]
                   selector:@selector(openFeedLists)];
            [self addAction:@"Фильтр по возрасту публикации" detail:[self ageLabel:gS.maxAgeHours] selector:@selector(openAge)];
            [self addFootNote:@"Регион меняет только локальные параметры: код страны, часовой пояс и доступные метаданные SIM. Аккаунт, IP и серверный регион TikTok не изменяются."];
            break;
        }
        case PTPageAppearance: {
            [self addSection:@"ФОРМА АВАТАРА"];
            [self addAvatarShapeGrid];
            [self addSection:@"ВРАЩЕНИЕ"];
            [self addToggle:@"Вращать аватары" key:@"avatar.rotate"];
            [self addAvatarSpeedControl];
            [self addFootNote:@"Только аватары: view, чей класс или родитель содержит avatar, userhead, headimage или profileimage. Обычные картинки не затрагиваются."];
            break;
        }
        case PTPageFun: {
            [self addSection:@"ПОГОДА"];
            [self addToggle:@"Снег" key:@"fun.snow"];
            [self addToggle:@"Метель" key:@"fun.blizzard"];
            [self addSpeedSlider:@"Скорость снега" key:@"fun.snowSpeed"];
            [self addToggle:@"Дождь" key:@"fun.rain"];
            [self addSpeedSlider:@"Скорость дождя" key:@"fun.rainSpeed"];
            [self addFootNote:@"Прозрачный слой частиц поверх интерфейса TikTok. Не влияет на видео и звук."];
            [self addSection:@"ФЕЙК ОГОНЁК"];
            [self addInfo:@"" detail:@"Не адаптировано для TikTok 48.2.0: подтверждённая точка отображения серии не найдена. Неработающий переключатель не добавляется."];
            break;
        }
        case PTPageAbout: {
            [self addSection:@"О ПРОЕКТЕ"];
            [self addInfo:@"Prosto Tok" detail:@"Неофициальная модификация TikTok для iOS. Сохраняет аккаунт и сервисы TikTok; не является отдельной социальной сетью."];
            [self addInfo:@"Версия порта" detail:[NSString stringWithFormat:@"0.3.0 · цель TikTok %@ (%@)", PTTargetVersion, PTTargetBuild]];
            [self addInfo:@"Проверка IPA" detail:@"48.2.0 (482034), arm64, 4257 ZIP-записей, MusicallyCore около 940 МБ, сторонние модифицирующие dylib не найдены. Запуск на устройстве не проверялся."];
            [self addInfo:@"Ограничения" detail:@"Хуки зависят от внутренних классов TikTok. Неподтверждённые на 48.2.0 точки не включают функцию. Серверный регион аккаунта не меняется."];
            [self addSection:@"НАСТРОЙКИ И ЖУРНАЛ"];
            [self addAction:@"Экспорт настроек" detail:@"JSON-файл через меню «Поделиться»" selector:@selector(exportTapped)];
            [self addAction:@"Импорт настроек" detail:@"Выбрать JSON-файл. Неизвестные ключи игнорируются." selector:@selector(importTapped)];
            [self addAction:@"Диагностика и журнал" detail:@"Статус хуков и локальный журнал ошибок" selector:@selector(openDiagnostics)];
            [self addSection:@"НЕАДАПТИРОВАНО"];
            [self addInfo:@"" detail:@"Офлайн-выбор: нативный лист офлайн-загрузок TikTok 48.2.0 не проверен."];
            [self addInfo:@"" detail:@"Сохранённые комментарии: безопасная точка чтения комментариев без обхода авторизации не подтверждена."];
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
                [self addChoice:[self ageLabel:h] selected:(gS.maxAgeHours == h) key:@"feed.maxAgeHours" value:h];
            }
            [self addFootNote:@"Скрывает публикации старше выбранного возраста. LIVE не отсекается; свои публикации сохраняются, если указан ваш ID."];
            break;
        }
        case PTPageRegion: {
            [self addSection:@"РЕГИОН TIKTOK"];
            NSArray *regions = PTRegionTable();
            for (NSUInteger i = 0; i < regions.count; i++) {
                NSDictionary *region = regions[i];
                NSString *name = (i == 0) ? @"Авто" : [NSString stringWithFormat:@"%@ %@", PTFlag(region[@"code"]), region[@"name"]];
                [self addChoice:name selected:(gS.regionIndex == (NSInteger)i) key:@"region.index" value:(NSInteger)i];
            }
            [self addFootNote:@"Локальный профиль региона: язык интерфейса сохраняется, меняются код страны, часовой пояс и доступные метаданные SIM. Аккаунт, IP и серверный регион TikTok не изменяются."];
            break;
        }
        case PTPageFeedLists: {
            [self addSection:@"АВТОРЫ И КАРТОЧКИ"];
            NSString *authors = gS.authors, *cards = gS.cards, *uid = gS.myUID;
            [self addAction:@"Авторы" detail:authors.length ? authors : @"Список пуст · @username, uniqueID или uid через запятую" selector:@selector(editAuthors)];
            [self addAction:@"Типы карточек" detail:cards.length ? cards : @"Список пуст · числовые типы через запятую" selector:@selector(editCards)];
            [self addAction:@"Мой ID" detail:uid.length ? uid : @"Не задан · нужен, чтобы не скрывать свои публикации" selector:@selector(editMyUID)];
            [self addFootNote:@"Авторы сравниваются по уникальному имени, uid и короткому ID. Карточки — по recommendCardType/cardType. Неизвестные элементы ленты не удаляются."];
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

- (void)addAvatarSpeedControl {
    UISegmentedControl *seg = [[UISegmentedControl alloc] initWithItems:@[@"1.00×", @"1.25×", @"1.75×", @"2.00×"]];
    seg.selectedSegmentIndex = gS.avatarSpeed;
    seg.selectedSegmentTintColor = PTAccent();
    UIFont *font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    [seg setTitleTextAttributes:@{NSForegroundColorAttributeName: UIColor.blackColor, NSFontAttributeName: font} forState:UIControlStateSelected];
    [seg setTitleTextAttributes:@{NSForegroundColorAttributeName: UIColor.whiteColor, NSFontAttributeName: font} forState:UIControlStateNormal];
    seg.translatesAutoresizingMaskIntoConstraints = NO;
    [seg.heightAnchor constraintGreaterThanOrEqualToConstant:38].active = YES;
    [seg addTarget:self action:@selector(avatarSpeedChanged:) forControlEvents:UIControlEventValueChanged];
    [self.stack addArrangedSubview:seg];
}

- (NSString *)ageLabel:(NSInteger)hours {
    if (hours <= 0) return @"Выкл";
    return [NSString stringWithFormat:@"Не старше %ld ч", (long)hours];
}

- (void)homeTapped:(UIButton *)sender { [self pushPage:(PTPage)sender.tag]; }
- (void)openFeedLists { [self pushPage:PTPageFeedLists]; }
- (void)openAge { [self pushPage:PTPageAge]; }
- (void)openRegion { [self pushPage:PTPageRegion]; }
- (void)openDiagnostics { [self pushPage:PTPageDiagnostics]; }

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
    if ([key isEqualToString:@"region.index"]) PTSetBool(@"region.enabled", value > 0);
    PTRefreshAll();
    [self rebuildPage];
}

- (void)shapeTapped:(UIButton *)sender {
    NSInteger value = sender.tag;
    PTClampInteger(@"avatar.shape", &value);
    PTSetInteger(@"avatar.shape", value);
    PTRefreshAll();
    [self rebuildPage];
}

- (void)avatarSpeedChanged:(UISegmentedControl *)sender {
    NSInteger value = sender.selectedSegmentIndex;
    PTClampInteger(@"avatar.speed", &value);
    PTSetInteger(@"avatar.speed", value);
    PTRefreshAll();
}

- (void)sliderChanged:(UISlider *)sender {
    NSString *key = sender.accessibilityIdentifier;
    if (!key.length) return;
    NSInteger value = (NSInteger)lroundf(sender.value);
    PTClampInteger(key, &value);
    sender.value = (float)value;
    PTSetInteger(key, value);
    PTWeatherRefresh();
    UILabel *label = self.sliderLabels[key];
    label.text = [NSString stringWithFormat:@"%ld / 10", (long)value];
}

- (void)editTextForKey:(NSString *)key title:(NSString *)title hint:(NSString *)hint {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:title message:hint preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.text = [PTDefaults() stringForKey:key] ?: @"";
        tf.autocorrectionType = UITextAutocorrectionTypeNo;
        tf.autocapitalizationType = UITextAutocapitalizationTypeNone;
    }];
    [a addAction:[UIAlertAction actionWithTitle:@"Отмена" style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:@"Сохранить" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *act) {
        PTSetString(key, a.textFields.firstObject.text ?: @"");
        [self rebuildPage];
    }]];
    [self presentViewController:a animated:YES completion:nil];
}
- (void)editAuthors { [self editTextForKey:@"feed.authors" title:@"Авторы" hint:@"@username, uniqueID или uid через запятую"]; }
- (void)editCards { [self editTextForKey:@"feed.cards" title:@"Типы карточек" hint:@"Числовые типы через запятую, например 1, 2"]; }
- (void)editMyUID { [self editTextForKey:@"feed.myUID" title:@"Мой ID" hint:@"Ваш uid или @username, чтобы свои публикации не скрывались"]; }

- (void)exportTapped {
    NSError *error = nil;
    if (!PTExportSettings(self, &error)) {
        [self showAlert:@"Экспорт не выполнен" message:error.localizedDescription ?: @"Не удалось создать JSON."];
    }
}
- (void)importTapped { PTImportSettings(self); }
- (void)copyDiagnostics {
    UIPasteboard.generalPasteboard.string = [NSString stringWithFormat:@"%@\n\n%@", PTHookStatusText(), PTLogText()];
    [self showAlert:@"Журнал скопирован" message:@"Статус хуков и журнал находятся в буфере обмена."];
}
- (void)clearLogTapped {
    PTClearLog();
    [self rebuildPage];
    [self showAlert:@"Журнал очищен" message:@"Локальные записи удалены."];
}
- (void)openURL:(NSString *)string {
    NSURL *u = [NSURL URLWithString:string];
    if (!u) return;
    [UIApplication.sharedApplication openURL:u options:@{} completionHandler:nil];
}
- (void)openDropbox { [self openURL:@"https://www.dropbox.com/scl/fo/6jrod5wpcbtl2f9msad7s/ANW9HBifk00lIbNUzJejoCI?rlkey=4s5pmlqkm7ijl5zpz4q76iejo&dl=0"]; }
- (void)openAndroid { [self openURL:@"https://github.com/eldar2013/Prosto-Tok/tree/work/prostotok-margyt-adaptation"]; }
- (void)openMargyT { [self openURL:@"https://git.narez.xyz/narezany/MargyT"]; }

- (UIStatusBarStyle)preferredStatusBarStyle { return UIStatusBarStyleLightContent; }
@end

static void PTPresentSettingsFrom(UIViewController *host) {
    if (!host) return;
    PTSettingsPageController *home = [[PTSettingsPageController alloc] initWithPage:PTPageHome];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:home];
    nav.modalPresentationStyle = UIModalPresentationFullScreen;
    UINavigationBarAppearance *ap = [UINavigationBarAppearance new];
    [ap configureWithOpaqueBackground];
    ap.backgroundColor = PTGraphite();
    ap.shadowColor = UIColor.clearColor;
    ap.titleTextAttributes = @{NSForegroundColorAttributeName: UIColor.whiteColor,
                               NSFontAttributeName: [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold]};
    nav.navigationBar.standardAppearance = ap;
    nav.navigationBar.scrollEdgeAppearance = ap;
    nav.navigationBar.compactAppearance = ap;
    nav.navigationBar.tintColor = PTAccent();
    nav.navigationBar.barStyle = UIBarStyleBlack;
    UIViewController *presenter = host;
    while (presenter.presentedViewController) presenter = presenter.presentedViewController;
    [presenter presentViewController:nav animated:YES completion:nil];
}

static const CGFloat PTEntryRowHeight = 60.0;
static char kPTEntryRowKey, kPTEntryScrollKey, kPTEntryOrigInsetKey, kPTEntryOrigAdjustedKey;

static UIScrollView *PTFindSettingsScrollView(UIView *root) {
    UIScrollView *best = nil;
    CGFloat bestArea = 0;
    NSMutableArray<UIView *> *queue = [NSMutableArray arrayWithObject:root];
    while (queue.count) {
        UIView *v = queue.lastObject;
        [queue removeLastObject];
        if (!v || v.hidden) continue;
        if ([v isKindOfClass:UICollectionView.class] || [v isKindOfClass:UITableView.class]) {
            CGFloat area = v.bounds.size.width * v.bounds.size.height;
            if (area > bestArea) { bestArea = area; best = (UIScrollView *)v; }
        }
        for (UIView *sub in v.subviews) [queue addObject:sub];
    }
    return best;
}

static void PTLayoutSettingsEntry(UIViewController *vc) {
    UIScrollView *scroll = objc_getAssociatedObject(vc, &kPTEntryScrollKey);
    PTEntryRowView *row = objc_getAssociatedObject(vc, &kPTEntryRowKey);
    if (!scroll || !row || !scroll.window) return;
    if (row.superview != scroll) [scroll addSubview:row];
    NSNumber *savedTop = objc_getAssociatedObject(scroll, &kPTEntryOrigAdjustedKey);
    if (!savedTop) return;
    CGFloat originalTop = savedTop.doubleValue;
    CGFloat currentTop = scroll.adjustedContentInset.top;
    CGFloat needed = originalTop + PTEntryRowHeight;
    if (currentTop < needed - 0.5) {
        UIEdgeInsets inset = scroll.contentInset;
        inset.top += (needed - currentTop);
        scroll.contentInset = inset;
        if (scroll.contentOffset.y <= -currentTop + 1) {
            scroll.contentOffset = CGPointMake(scroll.contentOffset.x, -scroll.adjustedContentInset.top);
        }
        currentTop = scroll.adjustedContentInset.top;
    }
    row.frame = CGRectMake(0, originalTop - currentTop, scroll.bounds.size.width, PTEntryRowHeight);
}

static void PTInstallSettingsEntry(UIViewController *vc) {
    if (!vc) return;
    UIScrollView *scroll = objc_getAssociatedObject(vc, &kPTEntryScrollKey);
    if (!scroll) {
        scroll = PTFindSettingsScrollView(vc.view);
        if (!scroll) { PTLog(@"settings entry: collection view not found in %@", NSStringFromClass(vc.class)); return; }
        objc_setAssociatedObject(vc, &kPTEntryScrollKey, scroll, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        UIEdgeInsets orig = scroll.contentInset;
        objc_setAssociatedObject(scroll, &kPTEntryOrigInsetKey, [NSValue valueWithUIEdgeInsets:orig], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        CGFloat originalTop = scroll.adjustedContentInset.top;
        objc_setAssociatedObject(scroll, &kPTEntryOrigAdjustedKey, @(originalTop), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        BOOL atTop = scroll.contentOffset.y <= -originalTop + 1;
        PTEntryRowView *row = [[PTEntryRowView alloc] initWithFrame:CGRectZero];
        __weak UIViewController *weakVC = vc;
        row.onTap = ^{
            UIViewController *host = weakVC;
            if (host) PTPresentSettingsFrom(host);
        };
        objc_setAssociatedObject(vc, &kPTEntryRowKey, row, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(scroll, &kPTEntryRowKey, row, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        scroll.contentInset = UIEdgeInsetsMake(orig.top + PTEntryRowHeight, orig.left, orig.bottom, orig.right);
        [scroll addSubview:row];
        if (atTop) scroll.contentOffset = CGPointMake(scroll.contentOffset.x, -scroll.adjustedContentInset.top);
        PTLog(@"settings entry: added to %@", NSStringFromClass(scroll.class));
    }
    PTLayoutSettingsEntry(vc);
}

static void PTSettingsViewDidAppear(id self, SEL _cmd) {
    if (gOrigSettingsViewDidAppear) ((void (*)(id, SEL))gOrigSettingsViewDidAppear)(self, _cmd);
    if (![self isKindOfClass:UIViewController.class]) return;
    UIViewController *vc = (UIViewController *)self;
    PTInstallSettingsEntry(vc);
    dispatch_async(dispatch_get_main_queue(), ^{ PTLayoutSettingsEntry(vc); });
}

static void PTSettingsViewDidLayout(id self, SEL _cmd) {
    if (gOrigSettingsViewDidLayout) ((void (*)(id, SEL))gOrigSettingsViewDidLayout)(self, _cmd);
    if (![self isKindOfClass:UIViewController.class]) return;
    UIViewController *vc = (UIViewController *)self;
    if (!objc_getAssociatedObject(vc, &kPTEntryScrollKey)) PTInstallSettingsEntry(vc);
    else PTLayoutSettingsEntry(vc);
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
        dispatch_async(dispatch_get_main_queue(), ^{ PTInstallHooks(); });
    }
}
