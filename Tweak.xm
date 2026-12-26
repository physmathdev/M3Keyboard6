//
//  M3Keyboard6 — Material 3 Expressive keyboard for iOS 6
//
//  Re-skins every iOS 6 system keyboard (all languages, all layouts) and the
//  iOS 6 Emoji keyboard without replacing UIKit's input handling.  Keys are
//  drawn by UIKBKeyView itself using Material 3 tonal colour roles, rounded
//  expressive shapes, bold typography and a springy press animation.  The
//  keyboard background, candidate strip and Emoji keyboard are themed too.
//
//  Accent colour switching:
//    * Settings → Material 3 Keyboard 6 → Accent Color
//      (Violet/Blue/Teal/Green/Orange/Rose)
//    * Custom Color Wheel for any HSL colour.
//

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <CoreFoundation/CoreFoundation.h>
#import <ImageIO/ImageIO.h>
#import <objc/runtime.h>
#import <objc/message.h>
#include <substrate.h>

#pragma mark - Private iOS 6 UIKit interfaces

@class UIKBTree;

@interface UIKBTree : NSObject
- (NSString *)name;
- (NSString *)displayString;
- (NSString *)overrideDisplayString;
- (NSString *)representedString;
- (NSDictionary *)properties;
- (int)displayType;
- (BOOL)disabled;
- (BOOL)visible;
- (BOOL)ghost;
- (CGRect)frame;
- (NSArray *)keys;
@end

@interface UIKBKeyView : UIView
- (UIKBTree *)key;
- (int)state;
@end

@interface UIKBKeyplaneView : UIView
- (UIKBTree *)keyplane;
- (UIView *)viewForKey:(UIKBTree *)key;
- (int)stateForKey:(UIKBTree *)key;
- (void)setState:(int)state forKey:(UIKBTree *)key;
@end

@interface UIKeyboardLayoutStar : UIView
- (void)showKeyboardType:(int)type appearance:(int)appearance orientation:(int)orientation withShift:(BOOL)shift;
- (void)setKeyboardAppearance:(int)appearance;
- (void)setShift:(BOOL)shift;
- (void)setAutoShift:(BOOL)autoShift;
@end

@interface UIKeyboardImpl : NSObject
+ (instancetype)sharedInstance;
- (UIView *)_layout;
@end

#pragma mark - Constants & configuration

static NSString *const kM3PrefsDomain = @"com.physmath.m3keyboard6";
static NSString *const kM3PrefsPlistPath = @"/var/mobile/Library/Preferences/com.physmath.m3keyboard6.plist";
static NSString *const kM3DefaultBackgroundImagePath = @"/var/mobile/Library/M3Keyboard6/background.png";
static NSString *const kM3PrefsChangedNotification = @"com.physmath.m3keyboard6/preferences.changed";

static BOOL gM3ConfigLoaded = NO;
static BOOL gM3Enabled = YES;
static BOOL gM3Expressive = YES;
static int gM3AppearanceMode = 0; // 0 auto, 1 light, 2 dark
static int gM3AccentIndex = 0;
static int gM3KeyboardAppearance = 0;
static BOOL gM3ShiftActive = NO;
static BOOL gM3AutoShiftActive = NO;
static BOOL gM3CustomEnabled = NO;
static CGFloat gM3CustomHue = 258.0f;       // 0...360
static CGFloat gM3CustomSaturation = 0.42f; // 0...1
static CGFloat gM3CustomLightness = 0.48f;  // 0...1
static BOOL gM3CustomBackgroundEnabled = NO;
static BOOL gM3SnowEnabled = NO;
static BOOL gM3CatsEnabled = NO;
static NSString *gM3BackgroundImagePath = nil;
static NSData *gM3BackgroundImageData = nil;
static UIImage *gM3BackgroundImage = nil;
static NSString *gM3LoadedBackgroundPath = nil;

static NSString *const kM3AccentValues[6] = { @"violet", @"blue", @"teal", @"green", @"orange", @"rose" };
static NSString *const kM3AccentTitles[6] = { @"Violet", @"Blue", @"Teal", @"Green", @"Orange", @"Rose" };
static const CGFloat kM3AccentHues[6] = { 258.0, 215.0, 180.0, 142.0, 25.0, 335.0 };
static const CGFloat kM3AccentSats[6] = { 0.42, 0.65, 0.52, 0.48, 0.78, 0.62 };

#pragma mark - Colour helpers

typedef struct {
    CGFloat h, s, l, a;
} M3HSL;

static CGFloat M3Clamp(CGFloat v, CGFloat lo, CGFloat hi) {
    if (v < lo) return lo;
    if (v > hi) return hi;
    return v;
}

static Ivar M3InstanceIvar(id object, const char *name) {
    Class cls = object ? [object class] : Nil;
    while (cls) {
        Ivar ivar = class_getInstanceVariable(cls, name);
        if (ivar) return ivar;
        cls = class_getSuperclass(cls);
    }
    return NULL;
}

static id M3IvarObject(id object, const char *name) {
    Ivar ivar = M3InstanceIvar(object, name);
    if (!ivar) return nil;
    return object_getIvar(object, ivar);
}

static int M3IvarInt(id object, const char *name, int fallback) {
    Ivar ivar = M3InstanceIvar(object, name);
    if (!ivar) return fallback;
    ptrdiff_t offset = ivar_getOffset(ivar);
    return *(int *)((uint8_t *)(__bridge void *)object + offset);
}

static CGFloat M3WrapHue(CGFloat h) {
    h = fmodf(h, 360.0f);
    if (h < 0.0f) h += 360.0f;
    return h;
}

static UIColor *M3ColorFromHSL(CGFloat h, CGFloat s, CGFloat l, CGFloat a) {
    h = M3WrapHue(h);
    s = M3Clamp(s, 0.0f, 1.0f);
    l = M3Clamp(l, 0.0f, 1.0f);
    a = M3Clamp(a, 0.0f, 1.0f);
    CGFloat c = (1.0f - fabsf(2.0f * l - 1.0f)) * s;
    CGFloat hp = h / 60.0f;
    CGFloat x = c * (1.0f - fabsf(fmodf(hp, 2.0f) - 1.0f));
    CGFloat r = 0.0f, g = 0.0f, b = 0.0f;
    if (hp < 1.0f) { r = c; g = x; }
    else if (hp < 2.0f) { r = x; g = c; }
    else if (hp < 3.0f) { g = c; b = x; }
    else if (hp < 4.0f) { g = x; b = c; }
    else if (hp < 5.0f) { r = x; b = c; }
    else { r = c; b = x; }
    CGFloat m = l - c * 0.5f;
    return [UIColor colorWithRed:M3Clamp(r + m, 0.0f, 1.0f)
                           green:M3Clamp(g + m, 0.0f, 1.0f)
                            blue:M3Clamp(b + m, 0.0f, 1.0f)
                           alpha:a];
}

static M3HSL M3HSLFromColor(UIColor *color) {
    CGFloat r = 0.0f, g = 0.0f, b = 0.0f, a = 1.0f;
    [color getRed:&r green:&g blue:&b alpha:&a];
    CGFloat maxv = MAX(r, MAX(g, b));
    CGFloat minv = MIN(r, MIN(g, b));
    CGFloat d = maxv - minv;
    CGFloat l = (maxv + minv) * 0.5f;
    CGFloat h = 0.0f, s = 0.0f;
    if (d > 0.00001f) {
        s = d / (1.0f - fabsf(2.0f * l - 1.0f));
        if (s > 1.0f) s = 1.0f;
        if (maxv == r) h = 60.0f * fmodf((g - b) / d, 6.0f);
        else if (maxv == g) h = 60.0f * (((b - r) / d) + 2.0f);
        else h = 60.0f * (((r - g) / d) + 4.0f);
        h = M3WrapHue(h);
    }
    M3HSL hsl = { h, s, l, a };
    return hsl;
}

static UIColor *M3AdjustLightness(UIColor *color, CGFloat delta) {
    M3HSL hsl = M3HSLFromColor(color);
    return M3ColorFromHSL(hsl.h, hsl.s, M3Clamp(hsl.l + delta, 0.0f, 1.0f), hsl.a);
}

static UIColor *M3Alpha(UIColor *color, CGFloat alpha) {
    M3HSL hsl = M3HSLFromColor(color);
    return M3ColorFromHSL(hsl.h, hsl.s, hsl.l, alpha);
}

static CGFloat M3LinearComponent(CGFloat c) {
    return (c <= 0.03928f) ? (c / 12.92f) : powf((c + 0.055f) / 1.055f, 2.4f);
}

static CGFloat M3RelativeLuminance(UIColor *color) {
    CGFloat r = 0.0f, g = 0.0f, b = 0.0f, a = 1.0f;
    [color getRed:&r green:&g blue:&b alpha:&a];
    return 0.2126f * M3LinearComponent(r) +
           0.7152f * M3LinearComponent(g) +
           0.0722f * M3LinearComponent(b);
}

static UIColor *M3ContrastTextColor(UIColor *background) {
    if (M3RelativeLuminance(background) > 0.46f) {
        return [UIColor colorWithRed:0.07f green:0.05f blue:0.09f alpha:1.0f];
    }
    return [UIColor colorWithRed:1.0f green:1.0f blue:1.0f alpha:1.0f];
}

#pragma mark - Palette

@interface M3Palette : NSObject
@property (nonatomic, strong) UIColor *surface;
@property (nonatomic, strong) UIColor *surfaceDeep;
@property (nonatomic, strong) UIColor *keyNormal;
@property (nonatomic, strong) UIColor *keySpecial;
@property (nonatomic, strong) UIColor *keySpace;
@property (nonatomic, strong) UIColor *primary;
@property (nonatomic, strong) UIColor *onPrimary;
@property (nonatomic, strong) UIColor *onSurface;
@property (nonatomic, strong) UIColor *onSurfaceVariant;
@property (nonatomic, strong) UIColor *primaryContainer;
@property (nonatomic, strong) UIColor *outline;
@property (nonatomic, strong) UIColor *shadow;
@property (nonatomic, strong) UIColor *emojiTile;
@property (nonatomic, strong) UIColor *candidateBar;
@property (nonatomic, strong) UIColor *categoryBar;
@property (nonatomic, strong) UIColor *blob1;
@property (nonatomic, strong) UIColor *blob2;
@property (nonatomic) CGFloat strokeAlpha;
@property (nonatomic) CGFloat shadowBlur;
@property (nonatomic) CGFloat shadowOffset;
@end

@implementation M3Palette
@end

static M3Palette *gM3Palette = nil;
static int gM3PaletteAccent = -1;
static int gM3PaletteDark = -1;

static M3Palette *M3BuildPalette(int accent, BOOL dark) {
    int ai = ((accent % 6) + 6) % 6;
    int c = 0;
    CGFloat h = kM3AccentHues[ai];
    CGFloat s = kM3AccentSats[ai];
    UIColor *customPrimary = nil;
    if (gM3CustomEnabled) {
        h = M3WrapHue(gM3CustomHue);
        s = M3Clamp(gM3CustomSaturation, 0.0f, 1.0f);
        customPrimary = M3ColorFromHSL(h, s, M3Clamp(gM3CustomLightness, 0.0f, 1.0f), 1.0f);
    }
    CGFloat th = M3WrapHue(h + 140.0f);
    CGFloat sh = M3WrapHue(h + 45.0f);

    M3Palette *p = [[M3Palette alloc] init];

    if (!dark) {
        p.surface = M3ColorFromHSL(h, MIN(0.25f, s * 0.30f), c == 0 ? 0.972f : (c == 1 ? 0.982f : 0.993f), 1.0f);
        p.surfaceDeep = M3ColorFromHSL(h, MIN(0.28f, s * 0.35f), (c == 0 ? 0.972f : (c == 1 ? 0.982f : 0.993f)) - 0.028f, 1.0f);
        p.keyNormal = M3ColorFromHSL(h, MIN(0.30f, s * 0.38f), c == 0 ? 0.902f : (c == 1 ? 0.862f : 0.800f), 1.0f);
        p.keySpecial = M3ColorFromHSL(h, MIN(0.38f, s * 0.50f), c == 0 ? 0.845f : (c == 1 ? 0.785f : 0.705f), 1.0f);
        p.keySpace = M3ColorFromHSL(th, MIN(0.38f, s * 0.50f), c == 0 ? 0.865f : (c == 1 ? 0.800f : 0.720f), 1.0f);
        p.primary = customPrimary ? customPrimary : M3ColorFromHSL(h, s, c == 0 ? 0.420f : (c == 1 ? 0.350f : 0.270f), 1.0f);
        p.onPrimary = customPrimary ? M3ContrastTextColor(customPrimary) : [UIColor colorWithRed:1.0f green:1.0f blue:1.0f alpha:1.0f];
        p.onSurface = M3ColorFromHSL(h, MIN(0.22f, s * 0.30f), c == 0 ? 0.120f : (c == 1 ? 0.075f : 0.025f), 1.0f);
        p.onSurfaceVariant = M3ColorFromHSL(h, MIN(0.22f, s * 0.30f), c == 0 ? 0.360f : (c == 1 ? 0.290f : 0.180f), 1.0f);
        p.primaryContainer = M3ColorFromHSL(h, MIN(0.50f, s * 0.60f), c == 0 ? 0.880f : (c == 1 ? 0.810f : 0.730f), 1.0f);
        p.outline = M3ColorFromHSL(h, MIN(0.25f, s * 0.35f), c == 0 ? 0.560f : (c == 1 ? 0.440f : 0.250f), 1.0f);
        p.shadow = [UIColor colorWithRed:0.0f green:0.0f blue:0.0f alpha:(c == 0 ? 0.14f : (c == 1 ? 0.20f : 0.30f))];
        p.emojiTile = M3ColorFromHSL(sh, MIN(0.28f, s * 0.35f), c == 0 ? 0.930f : (c == 1 ? 0.895f : 0.840f), 1.0f);
        p.candidateBar = M3ColorFromHSL(h, MIN(0.28f, s * 0.35f), c == 0 ? 0.935f : (c == 1 ? 0.900f : 0.850f), 1.0f);
        p.categoryBar = M3ColorFromHSL(h, MIN(0.32f, s * 0.40f), c == 0 ? 0.880f : (c == 1 ? 0.830f : 0.760f), 1.0f);
        p.blob1 = M3ColorFromHSL(h, MIN(0.45f, s * 0.55f), 0.820f, 0.55f);
        p.blob2 = M3ColorFromHSL(th, MIN(0.45f, s * 0.55f), 0.840f, 0.50f);
        p.strokeAlpha = c == 0 ? 0.10f : (c == 1 ? 0.22f : 0.45f);
        p.shadowBlur = 1.2f;
        p.shadowOffset = 1.0f;
    } else {
        p.surface = M3ColorFromHSL(h, MIN(0.25f, s * 0.30f), c == 0 ? 0.085f : (c == 1 ? 0.055f : 0.020f), 1.0f);
        p.surfaceDeep = M3ColorFromHSL(h, MIN(0.28f, s * 0.35f), (c == 0 ? 0.085f : (c == 1 ? 0.055f : 0.020f)) - 0.015f, 1.0f);
        p.keyNormal = M3ColorFromHSL(h, MIN(0.30f, s * 0.35f), c == 0 ? 0.170f : (c == 1 ? 0.220f : 0.290f), 1.0f);
        p.keySpecial = M3ColorFromHSL(h, MIN(0.38f, s * 0.45f), c == 0 ? 0.250f : (c == 1 ? 0.320f : 0.420f), 1.0f);
        p.keySpace = M3ColorFromHSL(th, MIN(0.38f, s * 0.45f), c == 0 ? 0.260f : (c == 1 ? 0.330f : 0.430f), 1.0f);
        p.primary = customPrimary ? customPrimary : M3ColorFromHSL(h, s, c == 0 ? 0.800f : (c == 1 ? 0.860f : 0.930f), 1.0f);
        p.onPrimary = customPrimary ? M3ContrastTextColor(customPrimary) : M3ColorFromHSL(h, MIN(0.60f, s * 0.70f), c == 0 ? 0.160f : (c == 1 ? 0.100f : 0.035f), 1.0f);
        p.onSurface = M3ColorFromHSL(h, MIN(0.18f, s * 0.22f), c == 0 ? 0.900f : (c == 1 ? 0.950f : 1.000f), 1.0f);
        p.onSurfaceVariant = M3ColorFromHSL(h, MIN(0.20f, s * 0.25f), c == 0 ? 0.760f : (c == 1 ? 0.850f : 0.950f), 1.0f);
        p.primaryContainer = M3ColorFromHSL(h, MIN(0.50f, s * 0.55f), c == 0 ? 0.310f : (c == 1 ? 0.240f : 0.160f), 1.0f);
        p.outline = M3ColorFromHSL(h, MIN(0.25f, s * 0.35f), c == 0 ? 0.600f : (c == 1 ? 0.720f : 0.880f), 1.0f);
        p.shadow = [UIColor colorWithRed:0.0f green:0.0f blue:0.0f alpha:(c == 0 ? 0.50f : (c == 1 ? 0.62f : 0.78f))];
        p.emojiTile = M3ColorFromHSL(sh, MIN(0.28f, s * 0.32f), c == 0 ? 0.205f : (c == 1 ? 0.255f : 0.325f), 1.0f);
        p.candidateBar = M3ColorFromHSL(h, MIN(0.28f, s * 0.32f), c == 0 ? 0.135f : (c == 1 ? 0.180f : 0.245f), 1.0f);
        p.categoryBar = M3ColorFromHSL(h, MIN(0.32f, s * 0.38f), c == 0 ? 0.230f : (c == 1 ? 0.300f : 0.395f), 1.0f);
        p.blob1 = M3ColorFromHSL(h, MIN(0.45f, s * 0.55f), 0.260f, 0.65f);
        p.blob2 = M3ColorFromHSL(th, MIN(0.45f, s * 0.55f), 0.240f, 0.60f);
        p.strokeAlpha = c == 0 ? 0.12f : (c == 1 ? 0.24f : 0.48f);
        p.shadowBlur = 1.6f;
        p.shadowOffset = 1.0f;
    }
    return p;
}

static BOOL M3CurrentIsDark(void) {
    if (gM3AppearanceMode == 2) return YES;
    if (gM3AppearanceMode == 1) return NO;
    return gM3KeyboardAppearance != 0;
}

static void M3InvalidatePalette(void) {
    gM3Palette = nil;
    gM3PaletteAccent = -1;
    gM3PaletteDark = -1;
}

static M3Palette *M3CurrentPalette(void) {
    if (!gM3ConfigLoaded) {
        // Reload lazily if the constructor has not run yet.
        CFPreferencesAppSynchronize((__bridge CFStringRef)kM3PrefsDomain);
        gM3Enabled = YES;
        gM3ConfigLoaded = YES;
    }
    BOOL dark = M3CurrentIsDark();
    int darkInt = dark ? 1 : 0;
    if (!gM3Palette || gM3PaletteAccent != gM3AccentIndex || gM3PaletteDark != darkInt) {
        gM3Palette = M3BuildPalette(gM3AccentIndex, dark);
        gM3PaletteAccent = gM3AccentIndex;
        gM3PaletteDark = darkInt;
    }
    return gM3Palette;
}

#pragma mark - Preferences

static id M3CopyPref(CFStringRef key) {
    CFPropertyListRef value = CFPreferencesCopyAppValue(key, CFSTR("com.physmath.m3keyboard6"));
    if (!value) return nil;
    return (__bridge_transfer id)value;
}

static id M3PrefValue(NSDictionary *prefs, NSString *key) {
    if (prefs) {
        id value = [prefs objectForKey:key];
        if (value) return value;
    }
    return M3CopyPref((__bridge CFStringRef)key);
}

static void M3ReloadConfig(void) {
    // Read the on-disk plist as well as CFPreferences.  CFPreferences keeps a
    // per-process cache on iOS 6, which meant a colour changed in Settings did
    // not reach already-running keyboard processes until a respring.
    CFPreferencesAppSynchronize(CFSTR("com.physmath.m3keyboard6"));
    NSDictionary *prefs = [NSDictionary dictionaryWithContentsOfFile:kM3PrefsPlistPath];
    if (![prefs isKindOfClass:[NSDictionary class]]) prefs = nil;

    @autoreleasepool {
        id value = M3PrefValue(prefs, @"enabled");
        gM3Enabled = value ? [value boolValue] : YES;

        value = M3PrefValue(prefs, @"expressive");
        gM3Expressive = value ? [value boolValue] : YES;

        value = M3PrefValue(prefs, @"appearance");
        if ([value isKindOfClass:[NSString class]]) {
            if ([value isEqualToString:@"light"]) gM3AppearanceMode = 1;
            else if ([value isEqualToString:@"dark"]) gM3AppearanceMode = 2;
            else gM3AppearanceMode = 0;
        } else if ([value respondsToSelector:@selector(intValue)]) {
            gM3AppearanceMode = (int)M3Clamp([value intValue], 0, 2);
        } else {
            gM3AppearanceMode = 0;
        }

        value = M3PrefValue(prefs, @"accent");
        gM3AccentIndex = 0;
        if ([value isKindOfClass:[NSString class]]) {
            for (int i = 0; i < 6; i++) {
                if ([value isEqualToString:kM3AccentValues[i]]) { gM3AccentIndex = i; break; }
            }
        } else if ([value respondsToSelector:@selector(intValue)]) {
            gM3AccentIndex = (int)M3Clamp([value intValue], 0, 5);
        }

        value = M3PrefValue(prefs, @"customEnabled");
        gM3CustomEnabled = value ? [value boolValue] : NO;

        value = M3PrefValue(prefs, @"customHue");
        gM3CustomHue = M3WrapHue(value ? [value doubleValue] : 258.0f);

        value = M3PrefValue(prefs, @"customSaturation");
        gM3CustomSaturation = M3Clamp((value ? [value doubleValue] : 42.0f) / 100.0f, 0.0f, 1.0f);

        value = M3PrefValue(prefs, @"customLightness");
        gM3CustomLightness = M3Clamp((value ? [value doubleValue] : 48.0f) / 100.0f, 0.0f, 1.0f);

        value = M3PrefValue(prefs, @"customBackgroundEnabled");
        gM3CustomBackgroundEnabled = value ? [value boolValue] : NO;

        value = M3PrefValue(prefs, @"backgroundImagePath");
        NSString *backgroundPath = nil;
        if ([value isKindOfClass:[NSString class]] && [value length] > 0) backgroundPath = value;
        else backgroundPath = kM3DefaultBackgroundImagePath;
        gM3BackgroundImagePath = [backgroundPath copy];

        value = M3PrefValue(prefs, @"backgroundImageData");
        if ([value isKindOfClass:[NSData class]] && [value length] > 0) {
            gM3BackgroundImageData = value;
        } else {
            gM3BackgroundImageData = nil;
        }

        value = M3PrefValue(prefs, @"snowEnabled");
        gM3SnowEnabled = value ? [value boolValue] : NO;

        value = M3PrefValue(prefs, @"catsEnabled");
        gM3CatsEnabled = value ? [value boolValue] : NO;

        gM3BackgroundImage = nil;
        gM3LoadedBackgroundPath = nil;
    }

    gM3ConfigLoaded = YES;
    M3InvalidatePalette();
}

static UIImage *M3CurrentBackgroundImage(void) {
    if (!gM3CustomBackgroundEnabled) return nil;
    if (gM3BackgroundImage) return gM3BackgroundImage;

    if (gM3BackgroundImageData) {
        gM3BackgroundImage = [UIImage imageWithData:gM3BackgroundImageData];
        gM3LoadedBackgroundPath = @"<preferences>";
        if (gM3BackgroundImage) return gM3BackgroundImage;
    }

    NSString *path = ([gM3BackgroundImagePath isKindOfClass:[NSString class]] && gM3BackgroundImagePath.length > 0)
        ? gM3BackgroundImagePath
        : kM3DefaultBackgroundImagePath;
    if (gM3LoadedBackgroundPath && [gM3LoadedBackgroundPath isEqualToString:path]) {
        return gM3BackgroundImage;
    }
    gM3BackgroundImage = [UIImage imageWithContentsOfFile:path];
    gM3LoadedBackgroundPath = [path copy];
    return gM3BackgroundImage;
}

static BOOL M3CustomBackgroundActive(void) {
    return M3CurrentBackgroundImage() != nil;
}

static void M3DrawImageAspectFill(CGContextRef ctx, UIImage *image, CGRect bounds) {
    if (!ctx || !image || bounds.size.width <= 0.0f || bounds.size.height <= 0.0f) return;
    CGSize imageSize = image.size;
    if (imageSize.width <= 0.0f || imageSize.height <= 0.0f) return;
    CGFloat scale = MAX(bounds.size.width / imageSize.width, bounds.size.height / imageSize.height);
    CGFloat drawW = imageSize.width * scale;
    CGFloat drawH = imageSize.height * scale;
    CGRect drawRect = CGRectMake(bounds.origin.x + (bounds.size.width - drawW) * 0.5f,
                                 bounds.origin.y + (bounds.size.height - drawH) * 0.5f,
                                 drawW, drawH);
    CGContextSaveGState(ctx);
    CGContextClipToRect(ctx, bounds);
    [image drawInRect:drawRect];
    CGContextRestoreGState(ctx);
}

static void M3RefreshViewTree(UIView *view);
static void M3StyleEmojiScrollView(UIView *scrollView);
static void M3StyleEmojiCategoryBar(UIView *bar);
static void M3UpdateFallingOverlay(UIView *layout);

static void M3RefreshAllKeyboardsOnMain(void) {
    NSArray *windows = [[UIApplication sharedApplication] windows];
    for (UIWindow *window in windows) {
        M3RefreshViewTree(window);
    }
    // The keyboard lives in its own window on iOS 6 and is not always listed
    // in -[UIApplication windows], so ask UIKeyboardImpl for its layout too.
    Class implClass = NSClassFromString(@"UIKeyboardImpl");
    if (implClass) {
        UIView *layout = [[UIKeyboardImpl sharedInstance] _layout];
        if (layout) M3RefreshViewTree(layout);
    }
}

static void M3RefreshAllKeyboards(void) {
    if ([NSThread isMainThread]) {
        M3RefreshAllKeyboardsOnMain();
    } else {
        dispatch_async(dispatch_get_main_queue(), ^{
            M3RefreshAllKeyboardsOnMain();
        });
    }
}

#pragma mark - Rendering primitives

static UIFont *M3Font(CGFloat size, BOOL medium) {
    if (size < 5.0f) size = 5.0f;
    UIFont *font = nil;
    if (medium) {
        font = [UIFont fontWithName:@"AvenirNext-DemiBold" size:size];
        if (!font) font = [UIFont fontWithName:@"HelveticaNeue-Medium" size:size];
    } else {
        font = [UIFont fontWithName:@"AvenirNext-Medium" size:size];
        if (!font) font = [UIFont fontWithName:@"HelveticaNeue" size:size];
    }
    if (!font) font = medium ? [UIFont boldSystemFontOfSize:size] : [UIFont systemFontOfSize:size];
    return font;
}

static void M3FillRectGradient(CGContextRef ctx, CGRect rect, UIColor *top, UIColor *bottom) {
    if (!ctx) return;
    CGFloat tc[4] = {0, 0, 0, 1}, bc[4] = {0, 0, 0, 1};
    [top getRed:&tc[0] green:&tc[1] blue:&tc[2] alpha:&tc[3]];
    [bottom getRed:&bc[0] green:&bc[1] blue:&bc[2] alpha:&bc[3]];
    CGFloat comps[8] = { tc[0], tc[1], tc[2], tc[3], bc[0], bc[1], bc[2], bc[3] };
    CGFloat locs[2] = { 0.0f, 1.0f };
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGGradientRef grad = CGGradientCreateWithColorComponents(space, comps, locs, 2);
    CGContextSaveGState(ctx);
    CGContextClipToRect(ctx, rect);
    CGContextDrawLinearGradient(ctx, grad,
                                CGPointMake(CGRectGetMidX(rect), CGRectGetMinY(rect)),
                                CGPointMake(CGRectGetMidX(rect), CGRectGetMaxY(rect)),
                                0);
    CGContextRestoreGState(ctx);
    CGGradientRelease(grad);
    CGColorSpaceRelease(space);
}

static void M3FillPathGradient(CGContextRef ctx, CGPathRef path, CGRect rect, UIColor *top, UIColor *bottom) {
    if (!ctx || !path) return;
    CGFloat tc[4] = {0, 0, 0, 1}, bc[4] = {0, 0, 0, 1};
    [top getRed:&tc[0] green:&tc[1] blue:&tc[2] alpha:&tc[3]];
    [bottom getRed:&bc[0] green:&bc[1] blue:&bc[2] alpha:&bc[3]];
    CGFloat comps[8] = { tc[0], tc[1], tc[2], tc[3], bc[0], bc[1], bc[2], bc[3] };
    CGFloat locs[2] = { 0.0f, 1.0f };
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGGradientRef grad = CGGradientCreateWithColorComponents(space, comps, locs, 2);
    CGContextSaveGState(ctx);
    CGContextAddPath(ctx, path);
    CGContextClip(ctx);
    CGContextDrawLinearGradient(ctx, grad,
                                CGPointMake(CGRectGetMidX(rect), CGRectGetMinY(rect)),
                                CGPointMake(CGRectGetMidX(rect), CGRectGetMaxY(rect)),
                                kCGGradientDrawsAfterEndLocation);
    CGContextRestoreGState(ctx);
    CGGradientRelease(grad);
    CGColorSpaceRelease(space);
}

static void M3FillRoundedRect(CGContextRef ctx,
                              CGRect rect,
                              CGFloat radius,
                              UIColor *topColor,
                              UIColor *bottomColor,
                              UIColor *strokeColor,
                              CGFloat strokeWidth,
                              UIColor *shadowColor,
                              CGSize shadowOffset,
                              CGFloat shadowBlur) {
    if (!ctx || rect.size.width <= 0.0f || rect.size.height <= 0.0f) return;
    UIBezierPath *path = [UIBezierPath bezierPathWithRoundedRect:rect cornerRadius:radius];
    if (shadowColor) {
        CGContextSaveGState(ctx);
        CGContextSetShadowWithColor(ctx, shadowOffset, shadowBlur, shadowColor.CGColor);
        [bottomColor setFill];
        [path fill];
        CGContextRestoreGState(ctx);
    }
    M3FillPathGradient(ctx, path.CGPath, rect, topColor, bottomColor);
    if (strokeColor && strokeWidth > 0.0f) {
        CGContextSaveGState(ctx);
        CGContextSetShadowWithColor(ctx, CGSizeZero, 0.0f, NULL);
        [strokeColor setStroke];
        path.lineWidth = strokeWidth;
        [path stroke];
        CGContextRestoreGState(ctx);
    }
}

static void M3DrawTextInRect(CGContextRef ctx, NSString *text, CGRect rect, UIFont *baseFont, UIColor *color) {
    if (!text || text.length == 0 || !baseFont || !color) return;
    NSArray *lines = [text componentsSeparatedByString:@"\n"];
    NSMutableArray *measured = [NSMutableArray arrayWithCapacity:lines.count];
    CGFloat maxWidth = 0.0f;
    CGFloat totalHeight = 0.0f;
    for (NSString *line in lines) {
        CGSize sz = [line sizeWithFont:baseFont];
        [measured addObject:[NSValue valueWithCGSize:sz]];
        if (sz.width > maxWidth) maxWidth = sz.width;
        totalHeight += sz.height;
    }
    if (maxWidth <= 0.01f || totalHeight <= 0.01f) return;

    CGFloat availW = rect.size.width - 3.0f;
    CGFloat availH = rect.size.height - 2.0f;
    if (availW <= 1.0f) availW = rect.size.width;
    if (availH <= 1.0f) availH = rect.size.height;
    CGFloat scale = MIN(1.0f, MIN(availW / maxWidth, availH / totalHeight));
    CGFloat fontSize = baseFont.pointSize * scale;
    if (fontSize < 5.0f) fontSize = 5.0f;

    UIFont *font = [UIFont fontWithName:baseFont.fontName size:fontSize];
    if (!font) font = [UIFont boldSystemFontOfSize:fontSize];

    CGFloat finalHeight = 0.0f;
    NSMutableArray *finalSizes = [NSMutableArray arrayWithCapacity:lines.count];
    for (NSString *line in lines) {
        CGSize sz = [line sizeWithFont:font];
        [finalSizes addObject:[NSValue valueWithCGSize:sz]];
        finalHeight += sz.height;
    }
    CGFloat y = rect.origin.y + (rect.size.height - finalHeight) * 0.5f;
    CGContextSaveGState(ctx);
    CGContextSetShadowWithColor(ctx, CGSizeZero, 0.0f, NULL);
    [color set];
    NSUInteger idx = 0;
    for (NSString *line in lines) {
        CGSize sz = [[finalSizes objectAtIndex:idx] CGSizeValue];
        CGFloat x = rect.origin.x + (rect.size.width - sz.width) * 0.5f;
        [line drawAtPoint:CGPointMake(x, y) withFont:font];
        y += sz.height;
        idx++;
    }
    CGContextRestoreGState(ctx);
}

#pragma mark - Emoji keyboard chrome

static NSString *M3EmojiCategoryGlyph(int index) {
    switch (((index % 6) + 6) % 6) {
        case 0: return @"🕘";
        case 1: return @"😀";
        case 2: return @"🌸";
        case 3: return @"🔔";
        case 4: return @"🚗";
        default: return @"!?#";
    }
}

@interface M3EmojiCategoryOverlayView : UIView {
    __unsafe_unretained UIView *_bar;
}
- (void)setBar:(UIView *)bar;
@end

@implementation M3EmojiCategoryOverlayView

- (void)setBar:(UIView *)bar {
    _bar = bar;
    [self setNeedsDisplay];
}

- (void)drawRect:(CGRect)rect {
    if (!_bar) return;
    M3Palette *p = M3CurrentPalette();
    CGRect r = CGRectInset(self.bounds, 2.0f, 2.0f);
    if (r.size.width <= 4.0f || r.size.height <= 4.0f) return;
    CGFloat radius = MIN(r.size.height * 0.30f, 12.0f);
    UIColor *fill = M3CustomBackgroundActive() ? M3Alpha(p.surface, 0.66f) : p.categoryBar;
    M3FillRoundedRect(UIGraphicsGetCurrentContext(), r, radius,
                      M3AdjustLightness(fill, 0.03f), fill,
                      M3Alpha(p.outline, p.strokeAlpha), 0.75f,
                      nil, CGSizeZero, 0.0f);

    int total = M3IvarInt(_bar, "_total", 6);
    if (total < 1) total = 6;
    int selected = M3IvarInt(_bar, "_selected", 0);
    if (selected < 0) selected = 0;
    if (selected >= total) selected = total - 1;
    CGFloat segW = r.size.width / (CGFloat)total;

    for (int i = 0; i < total; i++) {
        CGRect seg = CGRectMake(r.origin.x + segW * i, r.origin.y, segW, r.size.height);
        if (i == selected) {
            CGRect pill = CGRectInset(seg, 3.0f, 5.0f);
            CGFloat pillRadius = MIN(pill.size.height * 0.5f, pill.size.width * 0.5f);
            UIBezierPath *path = [UIBezierPath bezierPathWithRoundedRect:pill cornerRadius:pillRadius];
            [M3Alpha(p.primary, 0.30f) setFill];
            [path fill];
        }
        NSString *glyph = M3EmojiCategoryGlyph(i);
        UIFont *font = nil;
        if ([glyph isEqualToString:@"!?#"]) {
            font = M3Font(MIN(r.size.height * 0.40f, 15.0f), YES);
        } else {
            font = [UIFont fontWithName:@"AppleColorEmoji" size:MIN(r.size.height * 0.48f, 20.0f)];
            if (!font) font = [UIFont systemFontOfSize:MIN(r.size.height * 0.46f, 20.0f)];
        }
        CGSize sz = [glyph sizeWithFont:font];
        CGPoint pt = CGPointMake(seg.origin.x + (seg.size.width - sz.width) * 0.5f,
                                 seg.origin.y + (seg.size.height - sz.height) * 0.5f);
        [p.onSurface set];
        [glyph drawAtPoint:pt withFont:font];
    }
}

@end

static char kM3EmojiCategoryOverlayKey;

static void M3StyleEmojiCategoryBar(UIView *bar) {
    if (!bar) return;

    // Hide the old iOS 6 segment/divider artwork; the overlay below draws a
    // themed bar with the same category order.  Hit testing stays on the
    // original category bar, so selection continues to work.
    NSArray *segments = M3IvarObject(bar, "_segmentViews");
    if ([segments isKindOfClass:[NSArray class]]) {
        for (id segment in segments) {
            if ([segment isKindOfClass:[UIView class]]) ((UIView *)segment).alpha = 0.02f;
        }
    }
    NSArray *dividers = M3IvarObject(bar, "_dividerViews");
    if ([dividers isKindOfClass:[NSArray class]]) {
        for (id divider in dividers) {
            if ([divider isKindOfClass:[UIView class]]) ((UIView *)divider).alpha = 0.02f;
        }
    }

    M3EmojiCategoryOverlayView *overlay = objc_getAssociatedObject(bar, &kM3EmojiCategoryOverlayKey);
    if (!overlay) {
        overlay = [[M3EmojiCategoryOverlayView alloc] initWithFrame:bar.bounds];
        overlay.userInteractionEnabled = NO;
        overlay.backgroundColor = [UIColor clearColor];
        overlay.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [overlay setBar:bar];
        objc_setAssociatedObject(bar, &kM3EmojiCategoryOverlayKey, overlay, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [bar addSubview:overlay];
    }
    overlay.frame = bar.bounds;
    [overlay setBar:bar];
    [overlay setNeedsDisplay];
    [bar bringSubviewToFront:overlay];
}

static void M3StyleEmojiScrollView(UIView *scrollView) {
    if (!scrollView) return;
    M3Palette *p = M3CurrentPalette();

    scrollView.backgroundColor = [UIColor clearColor];
    scrollView.opaque = NO;
    scrollView.layer.backgroundColor = NULL;
    scrollView.layer.borderWidth = 0.0f;

    UIView *innerScroll = M3IvarObject(scrollView, "_scrollView");
    if (innerScroll) {
        innerScroll.backgroundColor = [UIColor clearColor];
        innerScroll.opaque = NO;
        innerScroll.layer.borderWidth = 0.0f;
        innerScroll.layer.cornerRadius = 0.0f;
    }

    UILabel *description = M3IvarObject(scrollView, "_optionalDescription");
    if (description) {
        description.backgroundColor = [UIColor clearColor];
        description.textColor = p.onSurfaceVariant;
    }

    UILabel *categoryLabel = M3IvarObject(scrollView, "_categoryLabel");
    if (categoryLabel) {
        categoryLabel.backgroundColor = [UIColor clearColor];
        categoryLabel.textColor = p.onSurface;
    }

    UIPageControl *pageControl = M3IvarObject(scrollView, "_pageControl");
    if (pageControl) {
        if ([pageControl respondsToSelector:@selector(setPageIndicatorTintColor:)]) {
            pageControl.pageIndicatorTintColor = M3Alpha(p.onSurfaceVariant, 0.45f);
        }
        if ([pageControl respondsToSelector:@selector(setCurrentPageIndicatorTintColor:)]) {
            pageControl.currentPageIndicatorTintColor = p.primary;
        }
    }
}

#pragma mark - Vector key glyphs

static void M3DrawShiftGlyph(CGContextRef ctx, CGRect box, UIColor *color, BOOL filled) {
    CGFloat w = MIN(box.size.width, box.size.height) * 0.48f;
    if (w < 5.0f) return;
    CGFloat cx = CGRectGetMidX(box);
    CGFloat cy = CGRectGetMidY(box);
    CGFloat top = cy - w * 0.56f;
    CGFloat mid = cy - w * 0.02f;
    CGFloat bot = cy + w * 0.50f;
    CGFloat half = w * 0.50f;
    UIBezierPath *p = [UIBezierPath bezierPath];
    [p moveToPoint:CGPointMake(cx, top)];
    [p addLineToPoint:CGPointMake(cx + half, mid)];
    [p addLineToPoint:CGPointMake(cx + half * 0.46f, mid)];
    [p addLineToPoint:CGPointMake(cx + half * 0.46f, bot)];
    [p addLineToPoint:CGPointMake(cx - half * 0.46f, bot)];
    [p addLineToPoint:CGPointMake(cx - half * 0.46f, mid)];
    [p addLineToPoint:CGPointMake(cx - half, mid)];
    [p closePath];
    CGContextSaveGState(ctx);
    CGContextSetShadowWithColor(ctx, CGSizeZero, 0.0f, NULL);
    [color set];
    p.lineJoinStyle = kCGLineJoinRound;
    p.lineCapStyle = kCGLineCapRound;
    if (filled) {
        [p fill];
    } else {
        p.lineWidth = MAX(1.6f, w * 0.105f);
        [p stroke];
    }
    CGContextRestoreGState(ctx);
}

static void M3DrawDeleteGlyph(CGContextRef ctx, CGRect box, UIColor *color) {
    CGFloat w = MIN(box.size.width * 0.60f, box.size.height * 0.62f);
    if (w < 6.0f) return;
    CGFloat h = w * 0.70f;
    CGFloat cx = CGRectGetMidX(box);
    CGFloat cy = CGRectGetMidY(box);
    CGFloat left = cx - w * 0.50f;
    CGFloat right = cx + w * 0.50f;
    CGFloat top = cy - h * 0.50f;
    CGFloat bot = cy + h * 0.50f;
    CGFloat notch = cx - w * 0.18f;

    UIBezierPath *p = [UIBezierPath bezierPath];
    [p moveToPoint:CGPointMake(left, cy)];
    [p addLineToPoint:CGPointMake(notch, top)];
    [p addLineToPoint:CGPointMake(right, top)];
    [p addLineToPoint:CGPointMake(right, bot)];
    [p addLineToPoint:CGPointMake(notch, bot)];
    [p closePath];

    UIBezierPath *x = [UIBezierPath bezierPath];
    CGFloat xw = w * 0.20f;
    CGFloat xh = h * 0.22f;
    CGFloat xc = cx + w * 0.06f;
    [x moveToPoint:CGPointMake(xc - xw, cy - xh)];
    [x addLineToPoint:CGPointMake(xc + xw, cy + xh)];
    [x moveToPoint:CGPointMake(xc + xw, cy - xh)];
    [x addLineToPoint:CGPointMake(xc - xw, cy + xh)];

    CGContextSaveGState(ctx);
    CGContextSetShadowWithColor(ctx, CGSizeZero, 0.0f, NULL);
    [color set];
    p.lineWidth = MAX(1.6f, w * 0.095f);
    p.lineJoinStyle = kCGLineJoinRound;
    p.lineCapStyle = kCGLineCapRound;
    [p stroke];
    x.lineWidth = p.lineWidth;
    x.lineCapStyle = kCGLineCapRound;
    [x stroke];
    CGContextRestoreGState(ctx);
}

static void M3DrawGlobeGlyph(CGContextRef ctx, CGRect box, UIColor *color) {
    CGFloat r = MIN(box.size.width, box.size.height) * 0.245f;
    if (r < 5.0f) return;
    CGFloat cx = CGRectGetMidX(box);
    CGFloat cy = CGRectGetMidY(box);
    CGContextSaveGState(ctx);
    CGContextSetShadowWithColor(ctx, CGSizeZero, 0.0f, NULL);
    [color set];

    UIBezierPath *outer = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(cx - r, cy - r, 2.0f * r, 2.0f * r)];
    outer.lineWidth = MAX(1.5f, r * 0.14f);
    [outer stroke];

    UIBezierPath *meridian = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(cx - r * 0.46f, cy - r, r * 0.92f, 2.0f * r)];
    meridian.lineWidth = MAX(1.2f, r * 0.11f);
    [meridian stroke];

    UIBezierPath *lines = [UIBezierPath bezierPath];
    [lines moveToPoint:CGPointMake(cx - r, cy)];
    [lines addLineToPoint:CGPointMake(cx + r, cy)];
    CGFloat dy = r * 0.48f;
    CGFloat dx = sqrtf(MAX(0.0f, r * r - dy * dy));
    [lines moveToPoint:CGPointMake(cx - dx, cy - dy)];
    [lines addLineToPoint:CGPointMake(cx + dx, cy - dy)];
    [lines moveToPoint:CGPointMake(cx - dx, cy + dy)];
    [lines addLineToPoint:CGPointMake(cx + dx, cy + dy)];
    lines.lineWidth = MAX(1.2f, r * 0.11f);
    [lines stroke];

    CGContextRestoreGState(ctx);
}

static void M3DrawSmileyGlyph(CGContextRef ctx, CGRect box, UIColor *color) {
    CGFloat r = MIN(box.size.width, box.size.height) * 0.25f;
    if (r < 5.0f) return;
    CGFloat cx = CGRectGetMidX(box);
    CGFloat cy = CGRectGetMidY(box);
    CGContextSaveGState(ctx);
    CGContextSetShadowWithColor(ctx, CGSizeZero, 0.0f, NULL);
    [color set];
    UIBezierPath *outer = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(cx - r, cy - r, 2.0f * r, 2.0f * r)];
    outer.lineWidth = MAX(1.5f, r * 0.14f);
    [outer stroke];

    CGFloat er = r * 0.12f;
    [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(cx - r * 0.36f - er, cy - r * 0.28f - er, 2.0f * er, 2.0f * er)] fill];
    [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(cx + r * 0.36f - er, cy - r * 0.28f - er, 2.0f * er, 2.0f * er)] fill];

    UIBezierPath *smile = [UIBezierPath bezierPath];
    [smile addArcWithCenter:CGPointMake(cx, cy + r * 0.02f)
                      radius:r * 0.52f
                  startAngle:M_PI * 0.16f
                    endAngle:M_PI * 0.84f
                   clockwise:YES];
    smile.lineWidth = MAX(1.4f, r * 0.13f);
    smile.lineCapStyle = kCGLineCapRound;
    [smile stroke];
    CGContextRestoreGState(ctx);
}

static void M3DrawMicGlyph(CGContextRef ctx, CGRect box, UIColor *color) {
    CGFloat w = MIN(box.size.width, box.size.height) * 0.42f;
    if (w < 6.0f) return;
    CGFloat cx = CGRectGetMidX(box);
    CGFloat cy = CGRectGetMidY(box);
    CGFloat capW = w * 0.36f;
    CGFloat capH = w * 0.62f;
    UIBezierPath *cap = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(cx - capW * 0.5f, cy - w * 0.50f, capW, capH)
                                                       cornerRadius:capW * 0.5f];
    UIBezierPath *arc = [UIBezierPath bezierPath];
    CGFloat ar = w * 0.34f;
    [arc addArcWithCenter:CGPointMake(cx, cy - w * 0.04f)
                    radius:ar
                startAngle:0.0f
                  endAngle:M_PI
                 clockwise:YES];
    UIBezierPath *stem = [UIBezierPath bezierPath];
    [stem moveToPoint:CGPointMake(cx, cy - w * 0.04f + ar)];
    [stem addLineToPoint:CGPointMake(cx, cy + w * 0.34f)];
    [stem moveToPoint:CGPointMake(cx - w * 0.24f, cy + w * 0.34f)];
    [stem addLineToPoint:CGPointMake(cx + w * 0.24f, cy + w * 0.34f)];

    CGContextSaveGState(ctx);
    CGContextSetShadowWithColor(ctx, CGSizeZero, 0.0f, NULL);
    [color set];
    cap.lineWidth = MAX(1.5f, w * 0.11f);
    [cap stroke];
    arc.lineWidth = cap.lineWidth;
    arc.lineCapStyle = kCGLineCapRound;
    [arc stroke];
    stem.lineWidth = cap.lineWidth;
    stem.lineCapStyle = kCGLineCapRound;
    [stem stroke];
    CGContextRestoreGState(ctx);
}

static void M3DrawDismissGlyph(CGContextRef ctx, CGRect box, UIColor *color) {
    CGFloat w = MIN(box.size.width * 0.56f, box.size.height * 0.52f);
    if (w < 6.0f) return;
    CGFloat cx = CGRectGetMidX(box);
    CGFloat cy = CGRectGetMidY(box);
    UIBezierPath *bar = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(cx - w * 0.42f, cy - w * 0.42f, w * 0.84f, w * 0.30f)
                                                       cornerRadius:w * 0.10f];
    UIBezierPath *chev = [UIBezierPath bezierPath];
    [chev moveToPoint:CGPointMake(cx - w * 0.28f, cy - w * 0.01f)];
    [chev addLineToPoint:CGPointMake(cx, cy + w * 0.22f)];
    [chev addLineToPoint:CGPointMake(cx + w * 0.28f, cy - w * 0.01f)];

    CGContextSaveGState(ctx);
    CGContextSetShadowWithColor(ctx, CGSizeZero, 0.0f, NULL);
    [color set];
    bar.lineWidth = MAX(1.5f, w * 0.11f);
    bar.lineJoinStyle = kCGLineJoinRound;
    [bar stroke];
    chev.lineWidth = bar.lineWidth;
    chev.lineCapStyle = kCGLineCapRound;
    chev.lineJoinStyle = kCGLineJoinRound;
    [chev stroke];
    CGContextRestoreGState(ctx);
}

#pragma mark - Keyboard background & surfaces

static void M3DrawKeyboardBackground(CGContextRef ctx, CGRect bounds) {
    if (!ctx || bounds.size.width <= 0.0f || bounds.size.height <= 0.0f) return;
    M3Palette *p = M3CurrentPalette();

    UIImage *backgroundImage = M3CurrentBackgroundImage();
    if (backgroundImage) {
        M3DrawImageAspectFill(ctx, backgroundImage, bounds);
        // A very light scrim keeps key labels readable without hiding the
        // user's picture.  Keys themselves are drawn as translucent glass.
        [M3Alpha(p.surface, 0.10f) setFill];
        CGContextFillRect(ctx, bounds);
    } else {
        M3FillRectGradient(ctx, bounds, p.surface, p.surfaceDeep);

        CGContextSaveGState(ctx);
        CGContextClipToRect(ctx, bounds);
        CGFloat w = bounds.size.width;
        CGFloat h = bounds.size.height;
        [p.blob1 setFill];
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(bounds.origin.x - w * 0.20f,
                                                           bounds.origin.y - h * 0.55f,
                                                           w * 0.66f, h * 1.35f)] fill];
        [p.blob2 setFill];
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(bounds.origin.x + w * 0.62f,
                                                           bounds.origin.y + h * 0.26f,
                                                           w * 0.64f, h * 1.20f)] fill];
        CGContextRestoreGState(ctx);
    }

    CGFloat scale = [UIScreen mainScreen].scale;
    if (scale <= 0.0f) scale = 1.0f;
    [[p.outline colorWithAlphaComponent:p.strokeAlpha * 0.65f] setFill];
    CGContextFillRect(ctx, CGRectMake(bounds.origin.x, bounds.origin.y, bounds.size.width, 1.0f / scale));
}

@interface M3KeyboardBackdropView : UIView
@end

@implementation M3KeyboardBackdropView

- (void)drawRect:(CGRect)rect {
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (ctx) M3DrawKeyboardBackground(ctx, self.bounds);
}

@end

static void M3DrawCandidateBarBackground(CGContextRef ctx, CGRect bounds) {
    if (!ctx || bounds.size.width <= 0.0f || bounds.size.height <= 0.0f) return;
    M3Palette *p = M3CurrentPalette();
    CGRect r = CGRectInset(bounds, 2.0f, 2.0f);
    if (r.size.width <= 2.0f || r.size.height <= 2.0f) return;
    CGFloat radius = MIN(r.size.height * 0.38f, 14.0f);
    UIColor *fill = M3CustomBackgroundActive() ? M3Alpha(p.surface, 0.58f) : p.candidateBar;
    M3FillRoundedRect(ctx, r, radius,
                      M3AdjustLightness(fill, 0.025f),
                      fill,
                      M3Alpha(p.outline, p.strokeAlpha),
                      0.75f,
                      nil, CGSizeZero, 0.0f);
}

static void M3DrawEmojiCategoryBarBackground(CGContextRef ctx, CGRect bounds) {
    if (!ctx || bounds.size.width <= 0.0f || bounds.size.height <= 0.0f) return;
    M3Palette *p = M3CurrentPalette();
    CGRect r = CGRectInset(bounds, 2.0f, 2.0f);
    if (r.size.width <= 2.0f || r.size.height <= 2.0f) return;
    CGFloat radius = MIN(r.size.height * 0.30f, 12.0f);
    UIColor *fill = M3CustomBackgroundActive() ? M3Alpha(p.surface, 0.62f) : p.categoryBar;
    M3FillRoundedRect(ctx, r, radius,
                      M3AdjustLightness(fill, 0.03f),
                      fill,
                      M3Alpha(p.outline, p.strokeAlpha),
                      0.75f,
                      nil, CGSizeZero, 0.0f);
}

static void M3DrawCandidateGap(CGContextRef ctx, CGRect bounds) {
    if (!ctx) return;
    M3Palette *p = M3CurrentPalette();
    [p.surface setFill];
    CGContextFillRect(ctx, bounds);
}

static void M3DrawKeyTree(UIKBTree *key, int state, CGContextRef ctx, CGRect bounds);

static void M3CollectKeyViews(UIView *view, NSMutableSet *keys) {
    if (!view || !keys) return;
    Class keyViewClass = NSClassFromString(@"UIKBKeyView");
    NSArray *subviews = [view subviews];
    for (UIView *sub in subviews) {
        if (keyViewClass && [sub isKindOfClass:keyViewClass]) {
            UIKBTree *key = [(UIKBKeyView *)sub key];
            if (key) [keys addObject:key];
        }
        M3CollectKeyViews(sub, keys);
    }
}

// UIKBKeyplaneView normally renders most static keys into its own layer and
// only materialises live UIKBKeyView objects for keys that need their own
// tracking.  We therefore redraw the keys that have no live view here; keys
// with a live view are drawn by the UIKBKeyView hook above.
static void M3DrawKeyplaneContents(UIKBKeyplaneView *keyplaneView, CGContextRef ctx, CGRect bounds) {
    // The keyboard background is painted by UIKBBackgroundView (and our
    // backdrop below it).  Keep this layer transparent so the falling cats
    // can sit between the background and the keys.
    if (!keyplaneView) return;

    UIKBTree *keyplane = nil;
    @try {
        if ([keyplaneView respondsToSelector:@selector(keyplane)]) keyplane = [keyplaneView keyplane];
    } @catch (__unused NSException *exception) {
        keyplane = nil;
    }
    if (!keyplane) return;

    NSString *keyplaneName = nil;
    if ([keyplane respondsToSelector:@selector(name)]) {
        NSString *n = [keyplane name];
        if ([n isKindOfClass:[NSString class]]) keyplaneName = n;
    }
    // The Emoji keyboard is a custom input view; its pages, category bar and
    // emoji cells must keep UIKit's own layout.  Only repaint its background.
    if (keyplaneName &&
        [keyplaneName rangeOfString:@"emoji" options:NSCaseInsensitiveSearch].location != NSNotFound) {
        return;
    }

    NSArray *keys = nil;
    @try {
        if ([keyplane respondsToSelector:@selector(keys)]) keys = [keyplane keys];
    } @catch (__unused NSException *exception) {
        keys = nil;
    }
    if (![keys isKindOfClass:[NSArray class]]) return;

    NSMutableSet *liveKeys = [NSMutableSet set];
    M3CollectKeyViews(keyplaneView, liveKeys);

    CGFloat keyplaneArea = bounds.size.width * bounds.size.height;

    for (id keyObj in keys) {
        if (![keyObj respondsToSelector:@selector(frame)]) continue;
        if ([keyObj respondsToSelector:@selector(visible)] && ![keyObj visible]) continue;
        if ([liveKeys containsObject:keyObj]) continue;

        NSString *keyName = nil;
        if ([keyObj respondsToSelector:@selector(name)]) {
            NSString *n = [keyObj name];
            if ([n isKindOfClass:[NSString class]]) keyName = [n lowercaseString];
        }
        if (keyName &&
            ([keyName rangeOfString:@"emoji" options:NSCaseInsensitiveSearch].location != NSNotFound ||
             [keyName rangeOfString:@"candidate" options:NSCaseInsensitiveSearch].location != NSNotFound ||
             [keyName rangeOfString:@"dictation" options:NSCaseInsensitiveSearch].location != NSNotFound ||
             [keyName rangeOfString:@"handwriting" options:NSCaseInsensitiveSearch].location != NSNotFound ||
             [keyName rangeOfString:@"hwr" options:NSCaseInsensitiveSearch].location != NSNotFound)) {
            continue;
        }

        CGRect keyFrame = [keyObj frame];
        if (keyFrame.size.width <= 1.0f || keyFrame.size.height <= 1.0f) continue;
        if (keyplaneArea > 1.0f &&
            keyFrame.size.width * keyFrame.size.height > keyplaneArea * 0.55f) {
            // A full-keyboard custom input view key; leave it to UIKit.
            continue;
        }

        int keyState = 0;
        if ([keyplaneView respondsToSelector:@selector(stateForKey:)]) {
            keyState = [keyplaneView stateForKey:(UIKBTree *)keyObj];
        }
        M3DrawKeyTree((UIKBTree *)keyObj, keyState, ctx, keyFrame);
    }
}

#pragma mark - Key rendering

typedef enum {
    M3KeyKindNormal = 0,
    M3KeyKindSpecial,
    M3KeyKindSpace,
    M3KeyKindReturn,
    M3KeyKindShift,
    M3KeyKindDelete,
    M3KeyKindGlobe,
    M3KeyKindEmoji,
    M3KeyKindDictation,
    M3KeyKindDismiss
} M3KeyKind;

static BOOL M3Contains(NSString *s, NSString *needle) {
    if (!s || !needle) return NO;
    return [s rangeOfString:needle options:NSCaseInsensitiveSearch].location != NSNotFound;
}

static NSString *M3KeyDisplayString(UIKBTree *key) {
    NSString *str = nil;
    if ([key respondsToSelector:@selector(displayString)]) str = [key displayString];
    if ((!str || str.length == 0) && [key respondsToSelector:@selector(overrideDisplayString)]) {
        str = [key overrideDisplayString];
    }
    if (!str) str = @"";
    return str;
}

static M3KeyKind M3ClassifyKey(NSString *name, NSString *display) {
    NSString *lower = [name lowercaseString];
    if (M3Contains(lower, @"shift")) return M3KeyKindShift;
    if (M3Contains(lower, @"delete") || M3Contains(lower, @"backspace")) return M3KeyKindDelete;
    if (M3Contains(lower, @"return") || M3Contains(lower, @"confirm") || M3Contains(lower, @"emergency")) return M3KeyKindReturn;
    if (M3Contains(lower, @"space")) return M3KeyKindSpace;
    if (M3Contains(lower, @"international") || M3Contains(lower, @"globe") || M3Contains(lower, @"language")) return M3KeyKindGlobe;
    if (M3Contains(lower, @"emoji") && !M3Contains(lower, @"category") && !M3Contains(lower, @"control")) return M3KeyKindEmoji;
    if (M3Contains(lower, @"dictation")) return M3KeyKindDictation;
    if (M3Contains(lower, @"dismiss")) return M3KeyKindDismiss;
    if (M3Contains(lower, @"more") || M3Contains(lower, @"numbers") || M3Contains(lower, @"symbols") ||
        M3Contains(lower, @"keyplaneswitch") || M3Contains(lower, @"planeswitch") ||
        [lower isEqualToString:@"abc"] || [lower hasPrefix:@"abc-"] ||
        [display isEqualToString:@"ABC"] ||
        [display rangeOfString:@"123"].location != NSNotFound ||
        [display rangeOfString:@".?123"].location != NSNotFound) {
        return M3KeyKindSpecial;
    }
    return M3KeyKindNormal;
}

static BOOL M3KeyIsDisabled(UIKBTree *key) {
    if ([key respondsToSelector:@selector(disabled)] && [key disabled]) return YES;
    return NO;
}

static void M3DrawKeyTree(UIKBTree *key, int state, CGContextRef ctx, CGRect bounds) {
    if (!ctx || bounds.size.width <= 0.0f || bounds.size.height <= 0.0f) return;

    NSString *name = @"";
    if (key && [key respondsToSelector:@selector(name)]) {
        NSString *n = [key name];
        if ([n isKindOfClass:[NSString class]]) name = n;
    }
    NSString *display = M3KeyDisplayString(key);
    M3KeyKind kind = M3ClassifyKey(name, display);
    BOOL pressed = (state != 0);
    BOOL disabled = M3KeyIsDisabled(key);

    M3Palette *p = M3CurrentPalette();

    UIColor *fill = nil;
    UIColor *contentColor = nil;
    BOOL isIcon = NO;

    switch (kind) {
        case M3KeyKindReturn:
            fill = p.primary;
            contentColor = p.onPrimary;
            break;
        case M3KeyKindSpace:
            fill = pressed ? p.primary : p.keySpace;
            contentColor = pressed ? p.onPrimary : p.onSurface;
            break;
        case M3KeyKindNormal:
            fill = pressed ? p.primary : p.keyNormal;
            contentColor = pressed ? p.onPrimary : p.onSurface;
            break;
        case M3KeyKindShift:
            isIcon = YES;
            if (pressed || gM3ShiftActive) {
                fill = p.primary;
                contentColor = p.onPrimary;
            } else {
                fill = p.keySpecial;
                contentColor = p.onSurface;
            }
            break;
        case M3KeyKindDelete:
        case M3KeyKindGlobe:
        case M3KeyKindEmoji:
        case M3KeyKindDictation:
        case M3KeyKindDismiss:
            isIcon = YES;
            fill = pressed ? p.primary : p.keySpecial;
            contentColor = pressed ? p.onPrimary : p.onSurface;
            break;
        case M3KeyKindSpecial:
        default:
            fill = pressed ? p.primary : p.keySpecial;
            contentColor = pressed ? p.onPrimary : p.onSurface;
            break;
    }

    BOOL shiftLit = (kind == M3KeyKindShift && (pressed || gM3ShiftActive));
    BOOL emphasized = (pressed || shiftLit);

    BOOL glass = M3CustomBackgroundActive();
    if (glass) {
        if (emphasized) {
            fill = M3Alpha(p.primary, 0.88f);
            contentColor = p.onPrimary;
        } else if (kind == M3KeyKindReturn) {
            fill = M3Alpha(p.primary, 0.84f);
            contentColor = p.onPrimary;
        } else if (kind == M3KeyKindSpace) {
            fill = M3Alpha(p.keySpace, 0.64f);
            contentColor = p.onSurface;
        } else if (kind == M3KeyKindNormal) {
            fill = M3Alpha(p.surface, 0.58f);
            contentColor = p.onSurface;
        } else {
            fill = M3Alpha(p.surface, 0.68f);
            contentColor = p.onSurface;
        }
    }

    CGFloat h = bounds.size.height;
    CGFloat w = bounds.size.width;
    CGFloat gap = M3Clamp(h * 0.045f, 1.0f, 3.0f);
    CGRect keyRect = CGRectInset(bounds, gap, gap);
    if (keyRect.size.width <= 2.0f || keyRect.size.height <= 2.0f) return;

    BOOL pill = (kind == M3KeyKindReturn || kind == M3KeyKindSpace);
    CGFloat radius;
    if (pill) {
        radius = keyRect.size.height * 0.5f;
    } else if (gM3Expressive) {
        radius = MIN(keyRect.size.height * 0.29f, 16.0f);
        if (kind == M3KeyKindSpecial || isIcon) radius = MIN(keyRect.size.height * 0.34f, 18.0f);
    } else {
        radius = MIN(keyRect.size.height * 0.18f, 8.0f);
    }
    if (pressed) {
        keyRect = CGRectInset(keyRect, 0.5f, 0.5f);
        radius = MAX(radius - 0.5f, 1.0f);
    }

    UIColor *top = M3AdjustLightness(fill, emphasized ? 0.045f : 0.05f);
    UIColor *bottom = M3AdjustLightness(fill, emphasized ? -0.02f : -0.035f);
    UIColor *stroke = nil;
    CGFloat strokeWidth = 0.0f;
    if (!emphasized && glass) {
        stroke = M3Alpha(p.onSurface, 0.32f);
        strokeWidth = 1.0f;
    } else if (!emphasized && p.strokeAlpha > 0.01f) {
        stroke = M3Alpha(p.outline, p.strokeAlpha);
        strokeWidth = 0.75f;
    }
    UIColor *shadow = nil;
    if (!emphasized && !glass) shadow = p.shadow;
    CGSize shadowOffset = CGSizeMake(0.0f, p.shadowOffset);
    CGFloat shadowBlur = p.shadowBlur;

    if (disabled) {
        CGContextSaveGState(ctx);
        CGContextSetAlpha(ctx, 0.45f);
    }

    M3FillRoundedRect(ctx, keyRect, radius, top, bottom, stroke, strokeWidth, shadow, shadowOffset, shadowBlur);

    CGRect contentRect = CGRectInset(keyRect, 2.0f, 1.0f);

    if (isIcon) {
        switch (kind) {
            case M3KeyKindShift:
                M3DrawShiftGlyph(ctx, keyRect, contentColor, emphasized);
                break;
            case M3KeyKindDelete:
                M3DrawDeleteGlyph(ctx, keyRect, contentColor);
                break;
            case M3KeyKindGlobe:
                M3DrawGlobeGlyph(ctx, keyRect, contentColor);
                break;
            case M3KeyKindEmoji:
                M3DrawSmileyGlyph(ctx, keyRect, contentColor);
                break;
            case M3KeyKindDictation:
                M3DrawMicGlyph(ctx, keyRect, contentColor);
                break;
            case M3KeyKindDismiss:
                M3DrawDismissGlyph(ctx, keyRect, contentColor);
                break;
            default:
                break;
        }
    } else {
        NSString *text = display;
        if (text.length == 0) {
            if (kind == M3KeyKindReturn) text = @"return";
            else if (kind == M3KeyKindSpace) text = @"space";
            else if (kind == M3KeyKindSpecial) {
                if (M3Contains(name, @"ABC")) text = @"ABC";
                else text = @"123";
            } else if ([key respondsToSelector:@selector(representedString)]) {
                NSString *rep = [key representedString];
                if ([rep isKindOfClass:[NSString class]] && rep.length > 0) {
                    unichar ch = [rep characterAtIndex:0];
                    if (ch >= 32 && ch != 127 && ![[NSCharacterSet newlineCharacterSet] characterIsMember:ch]) {
                        text = rep;
                    }
                }
            }
        }

        CGFloat fontSize = 0.0f;
        if (kind == M3KeyKindReturn) {
            fontSize = MIN(keyRect.size.height * 0.40f, 19.0f);
        } else if (kind == M3KeyKindSpace) {
            fontSize = MIN(keyRect.size.height * 0.34f, 15.0f);
        } else if (kind == M3KeyKindSpecial) {
            fontSize = MIN(keyRect.size.height * 0.40f, 17.0f);
        } else {
            fontSize = MIN(keyRect.size.height * 0.56f, 28.0f);
            if (w < 34.0f) fontSize = MIN(fontSize, w * 0.62f);

            // Caps/Shift letters are drawn smaller; normal lowercase letters
            // are drawn larger, per the requested behaviour.
            if (kind == M3KeyKindNormal && text.length == 1) {
                unichar ch = [text characterAtIndex:0];
                if ([[NSCharacterSet letterCharacterSet] characterIsMember:ch]) {
                    // Only the manual Shift/Caps Lock state changes the font
                    // size; automatic sentence capitalisation must not make
                    // the keys jump when moving the caret to a sentence start.
                    fontSize *= gM3ShiftActive ? 1.12f : 0.94f;
                }
            }
        }
        UIFont *font = M3Font(fontSize, YES);
        if (text.length > 0) {
            M3DrawTextInRect(ctx, text, contentRect, font, contentColor);
        }
    }

    if (disabled) {
        CGContextRestoreGState(ctx);
    }
}

static void M3DrawKeyView(UIKBKeyView *view, CGContextRef ctx, CGRect bounds) {
    M3DrawKeyTree([view key], [view state], ctx, bounds);
}

#pragma mark - Emoji keyboard rendering

static void M3DrawEmojiTile(CGContextRef ctx, CGRect bounds) {
    if (!ctx || bounds.size.width <= 2.0f || bounds.size.height <= 2.0f) return;
    M3Palette *p = M3CurrentPalette();
    CGRect r = CGRectInset(bounds, 1.0f, 1.0f);
    if (r.size.width <= 3.0f || r.size.height <= 3.0f) return;
    CGFloat radius = MIN(r.size.height * 0.30f, 10.0f);
    UIBezierPath *path = [UIBezierPath bezierPathWithRoundedRect:r cornerRadius:radius];
    UIColor *fill = M3CustomBackgroundActive() ? M3Alpha(p.emojiTile, 0.62f) : p.emojiTile;
    [fill setFill];
    [path fill];
}

#pragma mark - Layer rendering helpers

static void M3RenderLayerWithView(UIView *view, CALayer *layer, void (^drawBlock)(CGContextRef ctx, CGRect bounds)) {
    if (!view || !layer || !drawBlock) return;
    CGRect bounds = view.bounds;
    if (bounds.size.width <= 0.0f || bounds.size.height <= 0.0f) return;
    CGFloat scale = [UIScreen mainScreen].scale;
    if (scale <= 0.0f) scale = 1.0f;
    UIGraphicsBeginImageContextWithOptions(bounds.size, NO, scale);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (ctx) {
        drawBlock(ctx, bounds);
    }
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    if (image) {
        layer.contents = (__bridge id)image.CGImage;
        layer.contentsScale = scale;
        layer.contentsGravity = kCAGravityResize;
    }
}

#pragma mark - Falling snow & flying boykisser cats

static NSString *const kM3BoykisserPath = @"/Library/Application Support/M3Keyboard6/boykisser.gif";

static UIImage *M3SnowflakeImage(CGFloat size, UIColor *color) {
    if (size < 4.0f) size = 4.0f;
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(size, size), NO, 0.0f);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (ctx) {
        CGFloat r = size * 0.42f;
        CGFloat cx = size * 0.5f;
        CGFloat cy = size * 0.5f;
        CGContextTranslateCTM(ctx, cx, cy);
        CGContextSetLineWidth(ctx, MAX(1.0f, size * 0.075f));
        CGContextSetLineCap(ctx, kCGLineCapRound);
        CGContextSetStrokeColorWithColor(ctx, color.CGColor);
        for (int i = 0; i < 6; i++) {
            CGContextSaveGState(ctx);
            CGContextRotateCTM(ctx, (CGFloat)i * (CGFloat)M_PI / 3.0f);
            CGContextMoveToPoint(ctx, 0.0f, -r);
            CGContextAddLineToPoint(ctx, 0.0f, r);
            CGContextMoveToPoint(ctx, 0.0f, -r * 0.55f);
            CGContextAddLineToPoint(ctx, -r * 0.24f, -r * 0.78f);
            CGContextMoveToPoint(ctx, 0.0f, -r * 0.55f);
            CGContextAddLineToPoint(ctx, r * 0.24f, -r * 0.78f);
            CGContextStrokePath(ctx);
            CGContextRestoreGState(ctx);
        }
    }
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

static NSArray *M3LoadGIFFrames(NSString *path, NSTimeInterval *outDuration) {
    if (outDuration) *outDuration = 0.1;
    if (!path) return nil;
    CGImageSourceRef source = CGImageSourceCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:path], NULL);
    if (!source) return nil;
    size_t count = CGImageSourceGetCount(source);
    if (count == 0) {
        CFRelease(source);
        return nil;
    }
    NSMutableArray *images = [NSMutableArray arrayWithCapacity:count];
    NSTimeInterval total = 0.0;
    for (size_t i = 0; i < count; i++) {
        CGImageRef cg = CGImageSourceCreateImageAtIndex(source, i, NULL);
        if (!cg) continue;
        UIImage *image = [UIImage imageWithCGImage:cg];
        CGImageRelease(cg);
        if (image) [images addObject:image];

        NSDictionary *properties = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(source, i, NULL));
        NSDictionary *gif = [properties objectForKey:(__bridge NSString *)kCGImagePropertyGIFDictionary];
        NSNumber *delay = [gif objectForKey:(__bridge NSString *)kCGImagePropertyGIFUnclampedDelayTime];
        if (!delay) delay = [gif objectForKey:(__bridge NSString *)kCGImagePropertyGIFDelayTime];
        NSTimeInterval frameDelay = delay ? [delay doubleValue] : 0.08;
        if (frameDelay < 0.02) frameDelay = 0.08;
        total += frameDelay;
    }
    CFRelease(source);
    if (images.count == 0) return nil;
    if (outDuration) *outDuration = MAX(total, 0.1);
    return images;
}

@interface M3FallingParticle : NSObject
@property (nonatomic, strong) UIImageView *view;
@property (nonatomic) CGFloat speed;
@property (nonatomic) CGFloat drift;
@property (nonatomic) CGFloat phase;
@property (nonatomic) CGFloat rotation;
@property (nonatomic) CGFloat rotationSpeed;
@property (nonatomic) BOOL cat;
@end

@implementation M3FallingParticle
@end

@interface M3FallingOverlayView : UIView {
    CADisplayLink *_link;
    NSMutableArray *_particles;
    UIImage *_snowImage;
    NSArray *_catImages;
    NSTimeInterval _catDuration;
    CFTimeInterval _lastTime;
    CGSize _lastSize;
    BOOL _snowEnabled;
    BOOL _catsEnabled;
}
- (void)configureSnow:(BOOL)snow cats:(BOOL)cats;
@end

@implementation M3FallingOverlayView

- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.userInteractionEnabled = NO;
        self.backgroundColor = [UIColor clearColor];
        self.opaque = NO;
        self.clipsToBounds = YES;
        self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _particles = [NSMutableArray array];
        _lastSize = CGSizeZero;
    }
    return self;
}

- (void)dealloc {
    [_link invalidate];
    _link = nil;
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window && (_snowEnabled || _catsEnabled)) {
        [self startAnimating];
    } else {
        [self stopAnimating];
    }
}

- (void)layoutSubviews {
    [super layoutSubviews];
    if (!CGSizeEqualToSize(self.bounds.size, _lastSize)) {
        _lastSize = self.bounds.size;
        [self rebuildParticles];
    }
}

- (void)startAnimating {
    if (_link) return;
    _lastTime = 0.0;
    _link = [CADisplayLink displayLinkWithTarget:self selector:@selector(step:)];
    _link.frameInterval = 2; // ~30 fps on iOS 6 hardware
    [_link addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
}

- (void)stopAnimating {
    [_link invalidate];
    _link = nil;
}

- (void)configureSnow:(BOOL)snow cats:(BOOL)cats {
    BOOL changed = (snow != _snowEnabled || cats != _catsEnabled);
    _snowEnabled = snow;
    _catsEnabled = cats;
    if (!snow && !cats) {
        [self stopAnimating];
        [self rebuildParticles];
        return;
    }
    if (changed || _particles.count == 0) [self rebuildParticles];
    [self startAnimating];
}

- (void)rebuildParticles {
    for (M3FallingParticle *particle in _particles) {
        [particle.view removeFromSuperview];
    }
    [_particles removeAllObjects];

    if (!_snowEnabled && !_catsEnabled) return;
    CGFloat width = self.bounds.size.width;
    CGFloat height = self.bounds.size.height;
    if (width <= 10.0f || height <= 10.0f) return;

    M3Palette *palette = M3CurrentPalette();
    if (!_snowImage) _snowImage = M3SnowflakeImage(26.0f, palette.primary);
    if (!_catImages && gM3CatsEnabled) {
        _catImages = M3LoadGIFFrames(kM3BoykisserPath, &_catDuration);
    }

    if (_snowEnabled) {
        for (int i = 0; i < 14; i++) {
            CGFloat size = 7.0f + (CGFloat)(rand() % 9);
            UIImageView *view = [[UIImageView alloc] initWithImage:_snowImage];
            view.frame = CGRectMake(0, 0, size, size);
            view.alpha = 0.55f + (CGFloat)(rand() % 45) / 100.0f;
            [self addSubview:view];

            M3FallingParticle *particle = [[M3FallingParticle alloc] init];
            particle.view = view;
            particle.speed = 22.0f + (CGFloat)(rand() % 28);
            particle.drift = 6.0f + (CGFloat)(rand() % 12);
            particle.phase = (CGFloat)(rand() % 628) / 100.0f;
            particle.rotation = (CGFloat)(rand() % 628) / 100.0f;
            particle.rotationSpeed = ((CGFloat)(rand() % 100) - 50.0f) / 100.0f;
            particle.cat = NO;
            particle.view.center = CGPointMake((CGFloat)(rand() % (int)width),
                                               -size + (CGFloat)(rand() % (int)(height + size)));
            particle.view.transform = CGAffineTransformMakeRotation(particle.rotation);
            [_particles addObject:particle];
        }
    }

    if (_catsEnabled && _catImages.count > 0) {
        for (int i = 0; i < 4; i++) {
            CGFloat catWidth = 34.0f + (CGFloat)(rand() % 22);
            CGFloat catHeight = catWidth * 200.0f / 162.0f;
            UIImageView *view = [[UIImageView alloc] initWithFrame:CGRectMake(0, 0, catWidth, catHeight)];
            view.contentMode = UIViewContentModeScaleAspectFit;
            view.animationImages = _catImages;
            view.animationDuration = _catDuration;
            view.animationRepeatCount = 0;
            [view startAnimating];
            [self addSubview:view];

            M3FallingParticle *particle = [[M3FallingParticle alloc] init];
            particle.view = view;
            particle.speed = 17.0f + (CGFloat)(rand() % 18);
            particle.drift = 5.0f + (CGFloat)(rand() % 10);
            particle.phase = (CGFloat)(rand() % 628) / 100.0f;
            particle.rotation = ((CGFloat)(rand() % 40) - 20.0f) / 100.0f;
            particle.rotationSpeed = ((CGFloat)(rand() % 40) - 20.0f) / 100.0f;
            particle.cat = YES;
            particle.view.center = CGPointMake((CGFloat)(rand() % (int)width),
                                               -catHeight + (CGFloat)(rand() % (int)(height + catHeight)));
            particle.view.transform = CGAffineTransformMakeRotation(particle.rotation);
            [_particles addObject:particle];
        }
    }
}

- (void)step:(CADisplayLink *)link {
    CFTimeInterval now = CACurrentMediaTime();
    if (_lastTime <= 0.0) {
        _lastTime = now;
        return;
    }
    CGFloat dt = (CGFloat)(now - _lastTime);
    _lastTime = now;
    if (dt > 0.1f) dt = 0.1f;

    CGFloat width = self.bounds.size.width;
    CGFloat height = self.bounds.size.height;
    if (width <= 1.0f || height <= 1.0f) return;

    for (M3FallingParticle *particle in _particles) {
        CGFloat x = particle.view.center.x + sinf(particle.phase + (CGFloat)now * 0.9f) * particle.drift * dt;
        CGFloat y = particle.view.center.y + particle.speed * dt;
        particle.rotation += particle.rotationSpeed * dt;
        if (y - particle.view.bounds.size.height * 0.5f > height) {
            y = -particle.view.bounds.size.height * 0.5f - (CGFloat)(rand() % 120);
            x = (CGFloat)(rand() % (int)MAX(width, 1.0f));
        }
        if (x < -particle.view.bounds.size.width) x = width + particle.view.bounds.size.width;
        if (x > width + particle.view.bounds.size.width) x = -particle.view.bounds.size.width;
        particle.view.center = CGPointMake(x, y);
        particle.view.transform = CGAffineTransformMakeRotation(particle.rotation);
    }
}

@end

static char kM3FallingSnowOverlayKey;
static char kM3FallingCatsOverlayKey;
static char kM3BackdropViewKey;

// Keep the custom layers in a stable order even after UIKit switches
// keyplanes (capital -> small letters after the first typed character).
// UIKit can re-insert its UIKBKeyplaneView below our backdrop/cat overlay;
// this restores: backdrop -> cats -> keyplane -> snowflakes.
static void M3EnsureLayerOrder(UIView *keyplaneView) {
    if (!keyplaneView) return;
    UIView *layout = keyplaneView.superview;
    if (!layout) return;

    UIView *backdrop = objc_getAssociatedObject(layout, &kM3BackdropViewKey);
    NSArray *subviews = [layout subviews];
    if (backdrop && subviews.count > 0 && [subviews objectAtIndex:0] != backdrop) {
        [layout insertSubview:backdrop atIndex:0];
    }

    UIView *snowOverlay = objc_getAssociatedObject(layout, &kM3FallingSnowOverlayKey);
    if (snowOverlay.superview != layout) snowOverlay = nil;
    UIView *catsOverlay = objc_getAssociatedObject(layout, &kM3FallingCatsOverlayKey);
    if (catsOverlay.superview != layout) catsOverlay = nil;

    subviews = [layout subviews];
    NSUInteger keyIndex = [subviews indexOfObject:keyplaneView];
    BOOL outOfOrder = NO;
    if (keyIndex == NSNotFound) {
        outOfOrder = YES;
    } else {
        for (NSUInteger i = keyIndex + 1; i < subviews.count; i++) {
            UIView *sub = [subviews objectAtIndex:i];
            if (sub != snowOverlay) {
                outOfOrder = YES;
                break;
            }
        }
    }
    if (outOfOrder) {
        [layout bringSubviewToFront:keyplaneView];
        if (snowOverlay) [layout bringSubviewToFront:snowOverlay];
    }

    if (catsOverlay) {
        subviews = [layout subviews];
        keyIndex = [subviews indexOfObject:keyplaneView];
        NSUInteger catsIndex = [subviews indexOfObject:catsOverlay];
        if (keyIndex != NSNotFound && (catsIndex == NSNotFound || catsIndex != keyIndex - 1)) {
            [layout insertSubview:catsOverlay belowSubview:keyplaneView];
        }
    }
}

static void M3UpdateFallingOverlay(UIView *layout) {
    if (!layout) return;

    UIView *keyplaneView = nil;
    UIView *backgroundView = nil;
    for (UIView *sub in layout.subviews) {
        NSString *cn = NSStringFromClass([sub class]);
        if ([cn isEqualToString:@"UIKBKeyplaneView"]) keyplaneView = sub;
        else if ([cn isEqualToString:@"UIKBBackgroundView"]) backgroundView = sub;
    }

    // Backdrop view guarantees the keyboard surface (or the custom picture)
    // exists below the keys even if UIKit's own background view is hidden.
    // Always keep it below UIKit's background/keyplane views: inserting it
    // at index 0 before UIKit finishes building the keyboard could otherwise
    // place it above the keys and hide all symbols.
    M3KeyboardBackdropView *backdrop = objc_getAssociatedObject(layout, &kM3BackdropViewKey);
    if (!backdrop) {
        backdrop = [[M3KeyboardBackdropView alloc] initWithFrame:layout.bounds];
        backdrop.userInteractionEnabled = NO;
        backdrop.backgroundColor = [UIColor clearColor];
        backdrop.opaque = NO;
        backdrop.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        objc_setAssociatedObject(layout, &kM3BackdropViewKey, backdrop, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    backdrop.frame = layout.bounds;
    [backdrop setNeedsDisplay];
    UIView *referenceView = backgroundView ? backgroundView : keyplaneView;
    if (referenceView) {
        [layout insertSubview:backdrop atIndex:0];
    }

    // Snowflakes stay above the keys.
    M3FallingOverlayView *snowOverlay = objc_getAssociatedObject(layout, &kM3FallingSnowOverlayKey);
    if (gM3Enabled && gM3SnowEnabled) {
        if (!snowOverlay) {
            snowOverlay = [[M3FallingOverlayView alloc] initWithFrame:layout.bounds];
            objc_setAssociatedObject(layout, &kM3FallingSnowOverlayKey, snowOverlay, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        snowOverlay.frame = layout.bounds;
        if (snowOverlay.superview != layout) [layout addSubview:snowOverlay];
        [layout bringSubviewToFront:snowOverlay];
        [snowOverlay configureSnow:YES cats:NO];
    } else if (snowOverlay) {
        [snowOverlay configureSnow:NO cats:NO];
        [snowOverlay removeFromSuperview];
    }

    // Boykisser cats sit below the keys, above the keyboard background.
    M3FallingOverlayView *catsOverlay = objc_getAssociatedObject(layout, &kM3FallingCatsOverlayKey);
    if (gM3Enabled && gM3CatsEnabled) {
        if (!catsOverlay) {
            catsOverlay = [[M3FallingOverlayView alloc] initWithFrame:layout.bounds];
            objc_setAssociatedObject(layout, &kM3FallingCatsOverlayKey, catsOverlay, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        catsOverlay.frame = layout.bounds;
        if (keyplaneView) {
            [layout insertSubview:catsOverlay belowSubview:keyplaneView];
            [catsOverlay configureSnow:NO cats:YES];
        } else if (catsOverlay.superview == layout) {
            [catsOverlay removeFromSuperview];
        }
    } else if (catsOverlay) {
        [catsOverlay configureSnow:NO cats:NO];
        [catsOverlay removeFromSuperview];
    }

    if (keyplaneView) M3EnsureLayerOrder(keyplaneView);
}

#pragma mark - Preference change notification

static void M3PreferencesChangedCallback(CFNotificationCenterRef center,
                                          void *observer,
                                          CFStringRef name,
                                          const void *object,
                                          CFDictionaryRef userInfo) {
    dispatch_async(dispatch_get_main_queue(), ^{
        M3ReloadConfig();
        M3RefreshAllKeyboardsOnMain();
    });
}

#pragma mark - Refresh

static void M3RefreshViewTree(UIView *view) {
    if (!view) return;

    static Class keyViewClass = Nil;
    static Class bgViewClass = Nil;
    static Class keyplaneClass = Nil;
    static Class emojiImageClass = Nil;
    static Class emojiPageClass = Nil;
    static Class layoutClass = Nil;
    static BOOL classesResolved = NO;
    if (!classesResolved) {
        keyViewClass = NSClassFromString(@"UIKBKeyView");
        bgViewClass = NSClassFromString(@"UIKBBackgroundView");
        keyplaneClass = NSClassFromString(@"UIKBKeyplaneView");
        emojiImageClass = NSClassFromString(@"UIKeyboardEmojiImageView");
        emojiPageClass = NSClassFromString(@"UIKeyboardEmojiPage");
        layoutClass = NSClassFromString(@"UIKeyboardLayoutStar");
        classesResolved = YES;
    }

    BOOL shouldRedraw = NO;
    if (keyViewClass && [view isKindOfClass:keyViewClass]) shouldRedraw = YES;
    else if (bgViewClass && [view isKindOfClass:bgViewClass]) shouldRedraw = YES;
    else if (keyplaneClass && [view isKindOfClass:keyplaneClass]) shouldRedraw = YES;
    else if (emojiImageClass && [view isKindOfClass:emojiImageClass]) shouldRedraw = YES;
    else if (emojiPageClass && [view isKindOfClass:emojiPageClass]) {
        shouldRedraw = YES;
        view.backgroundColor = [UIColor clearColor];
        view.opaque = NO;
    }

    if (shouldRedraw) {
        [view setNeedsDisplay];
        [view.layer setNeedsDisplay];
    }

    NSString *className = NSStringFromClass([view class]);
    if ([className isEqualToString:@"UIKeyboardEmojiScrollView"]) {
        M3StyleEmojiScrollView(view);
    } else if ([className hasPrefix:@"UIKeyboardEmojiCategoryBar"]) {
        M3StyleEmojiCategoryBar(view);
    } else if (layoutClass && [view isKindOfClass:layoutClass]) {
        M3UpdateFallingOverlay(view);
    }

    NSArray *subviews = [view subviews];
    for (UIView *sub in subviews) {
        M3RefreshViewTree(sub);
    }
}

#pragma mark - Original method pointers

static void (*origKeyDrawRect)(id, SEL, CGRect) = NULL;
static void (*origKeyDisplayLayer)(id, SEL, CALayer *) = NULL;
static void (*origKeyplaneDrawRect)(id, SEL, CGRect) = NULL;
static void (*origKeyplaneDisplayLayer)(id, SEL, CALayer *) = NULL;
static void (*origBackgroundDrawRect)(id, SEL, CGRect) = NULL;
static void (*origBackgroundDisplayLayer)(id, SEL, CALayer *) = NULL;
static void (*origEmojiImageDrawRect)(id, SEL, CGRect) = NULL;
static void (*origEmojiPageDrawRect)(id, SEL, CGRect) = NULL;
static void (*origEmojiScrollDoLayout)(id, SEL) = NULL;
static void (*origEmojiScrollForceLayout)(id, SEL) = NULL;
static void (*origEmojiScrollReload)(id, SEL, id) = NULL;
static void (*origEmojiCategoryLayout)(id, SEL) = NULL;
static void (*origEmojiCategoryUpdateImages)(id, SEL) = NULL;
static void (*origEmojiCategorySetSelected)(id, SEL, int) = NULL;
static void (*origShowKeyboard)(id, SEL, int, int, int, BOOL) = NULL;
static void (*origSetKeyboardAppearance)(id, SEL, int) = NULL;
static void (*origSetShift)(id, SEL, BOOL) = NULL;
static void (*origSetAutoShift)(id, SEL, BOOL) = NULL;
static void (*origKeyplaneSetState)(id, SEL, int, id) = NULL;

#pragma mark - UIKBKeyView hooks

static BOOL M3IsClassName(id object, NSString *className) {
    return [NSStringFromClass([object class]) isEqualToString:className];
}

static BOOL M3IsEmojiCategoryBar(id object) {
    return [NSStringFromClass([object class]) hasPrefix:@"UIKeyboardEmojiCategoryBar"];
}

static void M3KeyViewDrawInContext(id self, CGContextRef ctx, CGRect bounds) {
    if (!ctx) return;
    if (M3IsClassName(self, @"UIKBKeyView")) {
        M3DrawKeyView((UIKBKeyView *)self, ctx, bounds);
    } else if (M3IsClassName(self, @"UIKBCandidateView")) {
        M3DrawCandidateBarBackground(ctx, bounds);
    } else if (M3IsClassName(self, @"UIKBCandidateGapView")) {
        M3DrawCandidateGap(ctx, bounds);
    } else if (M3IsClassName(self, @"UIKeyboardEmojiScrollView")) {
        // Leave this transparent: the keyplane/background view already paints
        // the keyboard surface or the user's picture.  This keeps the Emoji
        // page background aligned with the rest of the keyboard.
    } else if (M3IsEmojiCategoryBar(self)) {
        M3DrawEmojiCategoryBarBackground(ctx, bounds);
    }
}

static BOOL M3ShouldHandleKeyViewClass(id self) {
    if (M3IsClassName(self, @"UIKBKeyView")) return YES;
    if (M3IsClassName(self, @"UIKBCandidateView")) return YES;
    if (M3IsClassName(self, @"UIKBCandidateGapView")) return YES;
    if (M3IsClassName(self, @"UIKeyboardEmojiScrollView")) return YES;
    if (M3IsEmojiCategoryBar(self)) return YES;
    return NO;
}

static void M3KeyViewDrawRect(id self, SEL _cmd, CGRect rect) {
    if (!gM3Enabled || !M3ShouldHandleKeyViewClass(self)) {
        if (origKeyDrawRect) origKeyDrawRect(self, _cmd, rect);
        return;
    }
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (!ctx) {
        if (origKeyDrawRect) origKeyDrawRect(self, _cmd, rect);
        return;
    }
    M3KeyViewDrawInContext(self, ctx, [(UIView *)self bounds]);
}

static void M3KeyViewDisplayLayer(id self, SEL _cmd, CALayer *layer) {
    if (!gM3Enabled || !M3ShouldHandleKeyViewClass(self)) {
        if (origKeyDisplayLayer) origKeyDisplayLayer(self, _cmd, layer);
        return;
    }
    UIView *parent = [(UIView *)self superview];
    if (parent && [NSStringFromClass([parent class]) isEqualToString:@"UIKBKeyplaneView"]) {
        M3EnsureLayerOrder(parent);
    }
    M3RenderLayerWithView((UIView *)self, layer, ^(CGContextRef ctx, CGRect bounds) {
        M3KeyViewDrawInContext(self, ctx, bounds);
    });
}

#pragma mark - UIKBKeyplaneView & UIKBBackgroundView hooks

static void M3DrawSurfaceRect(id self, SEL _cmd, CGRect rect, void (*orig)(id, SEL, CGRect)) {
    if (!gM3Enabled) {
        if (orig) orig(self, _cmd, rect);
        return;
    }
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (!ctx) return;
    M3DrawKeyboardBackground(ctx, [(UIView *)self bounds]);
}

static void M3DrawSurfaceLayer(id self, SEL _cmd, CALayer *layer, void (*orig)(id, SEL, CALayer *)) {
    if (!gM3Enabled) {
        if (orig) orig(self, _cmd, layer);
        return;
    }
    M3RenderLayerWithView((UIView *)self, layer, ^(CGContextRef ctx, CGRect bounds) {
        M3DrawKeyboardBackground(ctx, bounds);
    });
}

static void M3KeyplaneDrawRect(id self, SEL _cmd, CGRect rect) {
    if (!gM3Enabled) {
        if (origKeyplaneDrawRect) origKeyplaneDrawRect(self, _cmd, rect);
        return;
    }
    ((UIView *)self).backgroundColor = [UIColor clearColor];
    ((UIView *)self).opaque = NO;
    ((UIView *)self).layer.backgroundColor = NULL;
    M3EnsureLayerOrder((UIView *)self);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (!ctx) return;
    M3DrawKeyplaneContents((UIKBKeyplaneView *)self, ctx, [(UIView *)self bounds]);
}

static void M3KeyplaneDisplayLayer(id self, SEL _cmd, CALayer *layer) {
    if (!gM3Enabled) {
        if (origKeyplaneDisplayLayer) origKeyplaneDisplayLayer(self, _cmd, layer);
        return;
    }
    ((UIView *)self).backgroundColor = [UIColor clearColor];
    ((UIView *)self).opaque = NO;
    ((UIView *)self).layer.backgroundColor = NULL;
    M3EnsureLayerOrder((UIView *)self);
    M3RenderLayerWithView((UIView *)self, layer, ^(CGContextRef ctx, CGRect bounds) {
        M3DrawKeyplaneContents((UIKBKeyplaneView *)self, ctx, bounds);
    });
}

static void M3BackgroundDrawRect(id self, SEL _cmd, CGRect rect) {
    M3DrawSurfaceRect(self, _cmd, rect, origBackgroundDrawRect);
}

static void M3BackgroundDisplayLayer(id self, SEL _cmd, CALayer *layer) {
    M3DrawSurfaceLayer(self, _cmd, layer, origBackgroundDisplayLayer);
}

#pragma mark - Emoji keyboard hooks

static void M3EmojiImageDrawRect(id self, SEL _cmd, CGRect rect) {
    if (gM3Enabled) {
        CGContextRef ctx = UIGraphicsGetCurrentContext();
        if (ctx) M3DrawEmojiTile(ctx, [(UIView *)self bounds]);
    }
    if (origEmojiImageDrawRect) origEmojiImageDrawRect(self, _cmd, rect);
}

static void M3EmojiPageDrawRect(id self, SEL _cmd, CGRect rect) {
    if (!gM3Enabled) {
        if (origEmojiPageDrawRect) origEmojiPageDrawRect(self, _cmd, rect);
        return;
    }
    ((UIView *)self).backgroundColor = [UIColor clearColor];
    ((UIView *)self).opaque = NO;
    ((UIView *)self).layer.borderWidth = 0.0f;

    // UIKeyboardEmojiPage draws the actual Emoji glyphs in -drawRect:.  Keep
    // that original drawing intact (the page background stays transparent so
    // the themed keyboard surface or the user's picture shows behind them).
    if (origEmojiPageDrawRect) origEmojiPageDrawRect(self, _cmd, rect);
}

static void M3EmojiScrollDoLayout(id self, SEL _cmd) {
    if (origEmojiScrollDoLayout) origEmojiScrollDoLayout(self, _cmd);
    if (gM3Enabled) M3StyleEmojiScrollView((UIView *)self);
}

static void M3EmojiScrollForceLayout(id self, SEL _cmd) {
    if (origEmojiScrollForceLayout) origEmojiScrollForceLayout(self, _cmd);
    if (gM3Enabled) M3StyleEmojiScrollView((UIView *)self);
}

static void M3EmojiScrollReload(id self, SEL _cmd, id category) {
    if (origEmojiScrollReload) origEmojiScrollReload(self, _cmd, category);
    if (gM3Enabled) M3StyleEmojiScrollView((UIView *)self);
}

static void M3EmojiCategoryLayout(id self, SEL _cmd) {
    if (origEmojiCategoryLayout) origEmojiCategoryLayout(self, _cmd);
    if (gM3Enabled) M3StyleEmojiCategoryBar((UIView *)self);
}

static void M3EmojiCategoryUpdateImages(id self, SEL _cmd) {
    if (origEmojiCategoryUpdateImages) origEmojiCategoryUpdateImages(self, _cmd);
    if (gM3Enabled) M3StyleEmojiCategoryBar((UIView *)self);
}

static void M3EmojiCategorySetSelected(id self, SEL _cmd, int index) {
    if (origEmojiCategorySetSelected) origEmojiCategorySetSelected(self, _cmd, index);
    if (gM3Enabled) M3StyleEmojiCategoryBar((UIView *)self);
}

#pragma mark - Key press animation

static char kM3KeyStateAssocKey;

static void M3KeyplaneSetState(id self, SEL _cmd, int state, id key) {
    if (origKeyplaneSetState) origKeyplaneSetState(self, _cmd, state, key);
    if (!gM3Enabled) return;

    UIView *keyView = nil;
    @try {
        if ([self respondsToSelector:@selector(viewForKey:)]) {
            keyView = [(UIKBKeyplaneView *)self viewForKey:key];
        }
    } @catch (__unused NSException *exception) {
        keyView = nil;
    }
    if (!keyView) {
        // This key is painted directly by UIKBKeyplaneView (it has no live
        // key view), so repaint the keyplane to reflect the pressed state.
        [(UIView *)self setNeedsDisplay];
        [(CALayer *)[(UIView *)self layer] setNeedsDisplay];
        return;
    }
    if (!gM3Expressive) return;

    NSNumber *lastNumber = objc_getAssociatedObject(keyView, &kM3KeyStateAssocKey);
    int lastState = lastNumber ? [lastNumber intValue] : 0;
    objc_setAssociatedObject(keyView, &kM3KeyStateAssocKey, @(state), OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    if (lastState == 0 && state == 0) return;
    if (lastState != 0 && state != 0) return;

    CALayer *layer = keyView.layer;
    [layer removeAnimationForKey:@"m3press"];
    [layer removeAnimationForKey:@"m3release"];

    if (state != 0) {
        CABasicAnimation *anim = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
        anim.fromValue = @1.0f;
        anim.toValue = @0.94f;
        anim.duration = 0.07;
        anim.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
        anim.fillMode = kCAFillModeForwards;
        anim.removedOnCompletion = NO;
        [layer addAnimation:anim forKey:@"m3press"];
        layer.transform = CATransform3DMakeScale(0.94f, 0.94f, 1.0f);
    } else {
        CAKeyframeAnimation *anim = [CAKeyframeAnimation animationWithKeyPath:@"transform.scale"];
        anim.values = @[ @0.94f, @1.035f, @1.0f ];
        anim.keyTimes = @[ @0.0f, @0.55f, @1.0f ];
        anim.duration = 0.20;
        anim.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
        [layer addAnimation:anim forKey:@"m3release"];
        layer.transform = CATransform3DIdentity;
    }
}

#pragma mark - UIKeyboardLayoutStar hooks

static void M3ShowKeyboard(id self, SEL _cmd, int type, int appearance, int orientation, BOOL shift) {
    gM3KeyboardAppearance = appearance;
    gM3ShiftActive = shift;
    gM3AutoShiftActive = NO;
    if (!gM3ConfigLoaded) M3ReloadConfig();
    if (origShowKeyboard) origShowKeyboard(self, _cmd, type, appearance, orientation, shift);
    M3UpdateFallingOverlay((UIView *)self);
}

static void M3SetShift(id self, SEL _cmd, BOOL shift) {
    BOOL changed = (gM3ShiftActive != shift);
    gM3ShiftActive = shift;
    if (origSetShift) origSetShift(self, _cmd, shift);
    if (changed) M3RefreshAllKeyboards();
}

static void M3SetAutoShift(id self, SEL _cmd, BOOL autoShift) {
    gM3AutoShiftActive = autoShift;
    if (origSetAutoShift) origSetAutoShift(self, _cmd, autoShift);
}

static void M3SetKeyboardAppearance(id self, SEL _cmd, int appearance) {
    BOOL wasDark = M3CurrentIsDark();
    gM3KeyboardAppearance = appearance;
    BOOL isDark = M3CurrentIsDark();
    if (wasDark != isDark) M3InvalidatePalette();
    if (origSetKeyboardAppearance) origSetKeyboardAppearance(self, _cmd, appearance);
    M3RefreshViewTree((UIView *)self);
}

#pragma mark - Hook registration

static void M3HookMessage(Class cls, SEL sel, IMP replacement, IMP *original) {
    if (!cls) return;
    Method method = class_getInstanceMethod(cls, sel);
    if (!method) return;
    MSHookMessageEx(cls, sel, replacement, original);
}

%ctor {
    @autoreleasepool {
        M3ReloadConfig();

        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                        NULL,
                                        M3PreferencesChangedCallback,
                                        (__bridge CFStringRef)kM3PrefsChangedNotification,
                                        NULL,
                                        CFNotificationSuspensionBehaviorDeliverImmediately);

        Class keyView = objc_getClass("UIKBKeyView");
        M3HookMessage(keyView, @selector(drawRect:), (IMP)M3KeyViewDrawRect, (IMP *)&origKeyDrawRect);
        M3HookMessage(keyView, @selector(displayLayer:), (IMP)M3KeyViewDisplayLayer, (IMP *)&origKeyDisplayLayer);

        Class keyplane = objc_getClass("UIKBKeyplaneView");
        M3HookMessage(keyplane, @selector(drawRect:), (IMP)M3KeyplaneDrawRect, (IMP *)&origKeyplaneDrawRect);
        M3HookMessage(keyplane, @selector(displayLayer:), (IMP)M3KeyplaneDisplayLayer, (IMP *)&origKeyplaneDisplayLayer);
        M3HookMessage(keyplane, @selector(setState:forKey:), (IMP)M3KeyplaneSetState, (IMP *)&origKeyplaneSetState);

        Class background = objc_getClass("UIKBBackgroundView");
        M3HookMessage(background, @selector(drawRect:), (IMP)M3BackgroundDrawRect, (IMP *)&origBackgroundDrawRect);
        M3HookMessage(background, @selector(displayLayer:), (IMP)M3BackgroundDisplayLayer, (IMP *)&origBackgroundDisplayLayer);

        Class emojiImage = objc_getClass("UIKeyboardEmojiImageView");
        M3HookMessage(emojiImage, @selector(drawRect:), (IMP)M3EmojiImageDrawRect, (IMP *)&origEmojiImageDrawRect);

        Class emojiPage = objc_getClass("UIKeyboardEmojiPage");
        M3HookMessage(emojiPage, @selector(drawRect:), (IMP)M3EmojiPageDrawRect, (IMP *)&origEmojiPageDrawRect);

        Class emojiScroll = objc_getClass("UIKeyboardEmojiScrollView");
        M3HookMessage(emojiScroll, @selector(doLayout), (IMP)M3EmojiScrollDoLayout, (IMP *)&origEmojiScrollDoLayout);
        M3HookMessage(emojiScroll, @selector(forceLayout), (IMP)M3EmojiScrollForceLayout, (IMP *)&origEmojiScrollForceLayout);
        M3HookMessage(emojiScroll, @selector(reloadForCategory:), (IMP)M3EmojiScrollReload, (IMP *)&origEmojiScrollReload);

        Class categoryBarBase = objc_getClass("UIKeyboardEmojiCategoryBar");
        M3HookMessage(categoryBarBase, @selector(setSelectedIndex:), (IMP)M3EmojiCategorySetSelected, (IMP *)&origEmojiCategorySetSelected);

        Class categoryBarPhone = objc_getClass("UIKeyboardEmojiCategoryBar_iPhone");
        M3HookMessage(categoryBarPhone, @selector(layoutSubviews), (IMP)M3EmojiCategoryLayout, (IMP *)&origEmojiCategoryLayout);
        M3HookMessage(categoryBarPhone, @selector(updateSegmentImages), (IMP)M3EmojiCategoryUpdateImages, (IMP *)&origEmojiCategoryUpdateImages);

        Class layout = objc_getClass("UIKeyboardLayoutStar");
        M3HookMessage(layout, @selector(showKeyboardType:appearance:orientation:withShift:), (IMP)M3ShowKeyboard, (IMP *)&origShowKeyboard);
        M3HookMessage(layout, @selector(setKeyboardAppearance:), (IMP)M3SetKeyboardAppearance, (IMP *)&origSetKeyboardAppearance);
        M3HookMessage(layout, @selector(setShift:), (IMP)M3SetShift, (IMP *)&origSetShift);
        M3HookMessage(layout, @selector(setAutoShift:), (IMP)M3SetAutoShift, (IMP *)&origSetAutoShift);
    }
}
