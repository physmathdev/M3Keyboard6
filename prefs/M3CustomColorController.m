#import "M3CustomColorController.h"
#import <UIKit/UIKit.h>
#import <CoreFoundation/CoreFoundation.h>
#import <QuartzCore/QuartzCore.h>
#import <math.h>

static NSString *const kM3Domain = @"com.physmath.m3keyboard6";
static NSString *const kM3PlistPath = @"/var/mobile/Library/Preferences/com.physmath.m3keyboard6.plist";

static CGFloat M3Clamp(CGFloat v, CGFloat lo, CGFloat hi) {
    if (v < lo) return lo;
    if (v > hi) return hi;
    return v;
}

static CGFloat M3WrapHue(CGFloat h) {
    h = fmodf(h, 360.0f);
    if (h < 0.0f) h += 360.0f;
    return h;
}

static UIColor *M3ColorFromHSL(CGFloat h, CGFloat s, CGFloat l) {
    h = M3WrapHue(h);
    s = M3Clamp(s, 0.0f, 1.0f);
    l = M3Clamp(l, 0.0f, 1.0f);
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
                           alpha:1.0f];
}

static NSDictionary *M3ReadPrefs(void) {
    NSDictionary *dict = [NSDictionary dictionaryWithContentsOfFile:kM3PlistPath];
    if ([dict isKindOfClass:[NSDictionary class]]) return dict;
    return nil;
}

static CGFloat M3PrefDouble(NSDictionary *dict, NSString *key, CGFloat fallback) {
    id value = [dict objectForKey:key];
    if (!value) value = (__bridge_transfer id)CFPreferencesCopyAppValue((__bridge CFStringRef)key, (__bridge CFStringRef)kM3Domain);
    if ([value respondsToSelector:@selector(doubleValue)]) return [value doubleValue];
    return fallback;
}

static void M3WritePlistValue(NSString *key, id value) {
    NSMutableDictionary *dict = [NSMutableDictionary dictionaryWithContentsOfFile:kM3PlistPath];
    if (!dict) dict = [NSMutableDictionary dictionary];
    if (value) [dict setObject:value forKey:key];
    else [dict removeObjectForKey:key];
    [dict writeToFile:kM3PlistPath atomically:YES];
}

static void M3WriteNumber(NSString *key, double value) {
    NSNumber *number = [NSNumber numberWithDouble:value];
    CFPreferencesSetAppValue((__bridge CFStringRef)key, (__bridge CFPropertyListRef)number, (__bridge CFStringRef)kM3Domain);
    CFPreferencesAppSynchronize((__bridge CFStringRef)kM3Domain);
    M3WritePlistValue(key, number);
}

static void M3WriteBool(NSString *key, BOOL value) {
    NSNumber *number = [NSNumber numberWithBool:value];
    CFPreferencesSetAppValue((__bridge CFStringRef)key, (__bridge CFPropertyListRef)number, (__bridge CFStringRef)kM3Domain);
    CFPreferencesAppSynchronize((__bridge CFStringRef)kM3Domain);
    M3WritePlistValue(key, number);
}

static void M3NotifyChanged(void) {
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         CFSTR("com.physmath.m3keyboard6/preferences.changed"),
                                         NULL, NULL, YES);
}

#pragma mark - Hue wheel control

@interface M3HueWheelControl : UIControl {
    UIImage *_ringImage;
    CGSize _ringImageSize;
    CGFloat _ringScale;
    CGFloat _hue;
}
@property (nonatomic) CGFloat hue;
- (void)rebuildRingIfNeeded;
@end

@implementation M3HueWheelControl

- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [UIColor clearColor];
        self.opaque = NO;
        _hue = 258.0f;
    }
    return self;
}

- (void)setHue:(CGFloat)hue {
    _hue = M3WrapHue(hue);
    [self setNeedsDisplay];
}

- (CGFloat)outerRadius {
    return MIN(self.bounds.size.width, self.bounds.size.height) * 0.5f - 3.0f;
}

- (CGFloat)innerRadius {
    return [self outerRadius] * 0.62f;
}

- (void)rebuildRingIfNeeded {
    CGSize size = self.bounds.size;
    CGFloat scale = [UIScreen mainScreen].scale;
    if (scale <= 0.0f) scale = 1.0f;
    if (_ringImage && CGSizeEqualToSize(size, _ringImageSize) && _ringScale == scale) return;

    UIGraphicsBeginImageContextWithOptions(size, NO, scale);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (ctx) {
        CGFloat cx = size.width * 0.5f;
        CGFloat cy = size.height * 0.5f;
        CGFloat outer = MIN(size.width, size.height) * 0.5f - 3.0f;
        CGFloat inner = outer * 0.62f;
        for (int i = 0; i < 360; i++) {
            CGFloat a0 = (i - 0.8f) * (CGFloat)M_PI / 180.0f;
            CGFloat a1 = (i + 0.8f) * (CGFloat)M_PI / 180.0f;
            CGContextBeginPath(ctx);
            CGContextAddArc(ctx, cx, cy, outer, a0, a1, 0);
            CGContextAddArc(ctx, cx, cy, inner, a1, a0, 1);
            CGContextClosePath(ctx);
            CGContextSetFillColorWithColor(ctx, M3ColorFromHSL(i, 1.0f, 0.5f).CGColor);
            CGContextFillPath(ctx);
        }
    }
    _ringImage = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    _ringImageSize = size;
    _ringScale = scale;
}

- (void)drawRect:(CGRect)rect {
    [self rebuildRingIfNeeded];
    if (_ringImage) [_ringImage drawInRect:self.bounds];
    if (self.bounds.size.width <= 20.0f) return;

    CGFloat cx = self.bounds.size.width * 0.5f;
    CGFloat cy = self.bounds.size.height * 0.5f;
    CGFloat inner = [self innerRadius] - 1.0f;
    UIBezierPath *innerCircle = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(cx - inner, cy - inner, inner * 2.0f, inner * 2.0f)];
    [[UIColor whiteColor] setFill];
    [innerCircle fill];
    innerCircle.lineWidth = 1.0f;
    [[UIColor colorWithWhite:0.0f alpha:0.10f] setStroke];
    [innerCircle stroke];

    CGFloat mid = ([self outerRadius] + [self innerRadius]) * 0.5f;
    CGFloat angle = _hue * (CGFloat)M_PI / 180.0f;
    CGPoint p = CGPointMake(cx + cosf(angle) * mid, cy + sinf(angle) * mid);

    UIBezierPath *knob = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(p.x - 11.0f, p.y - 11.0f, 22.0f, 22.0f)];
    [[UIColor whiteColor] setFill];
    [knob fill];
    knob.lineWidth = 2.0f;
    [[UIColor colorWithWhite:0.0f alpha:0.35f] setStroke];
    [knob stroke];

    UIBezierPath *dot = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(p.x - 7.0f, p.y - 7.0f, 14.0f, 14.0f)];
    [M3ColorFromHSL(_hue, 1.0f, 0.5f) setFill];
    [dot fill];
}

- (void)updateHueForTouch:(UITouch *)touch {
    CGPoint p = [touch locationInView:self];
    CGFloat dx = p.x - self.bounds.size.width * 0.5f;
    CGFloat dy = p.y - self.bounds.size.height * 0.5f;
    if (fabsf(dx) < 0.5f && fabsf(dy) < 0.5f) return;
    CGFloat hue = atan2f(dy, dx) * 180.0f / (CGFloat)M_PI;
    self.hue = hue;
    [self sendActionsForControlEvents:UIControlEventValueChanged];
}

- (BOOL)beginTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
    [self updateHueForTouch:touch];
    return YES;
}

- (BOOL)continueTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
    [self updateHueForTouch:touch];
    return YES;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    [self rebuildRingIfNeeded];
}

@end

#pragma mark - Controller

@interface M3CustomColorController () {
    M3HueWheelControl *_wheel;
    UISlider *_saturationSlider;
    UISlider *_lightnessSlider;
    UIView *_preview;
    UILabel *_infoLabel;
    UILabel *_saturationValueLabel;
    UILabel *_lightnessValueLabel;
    UIScrollView *_scrollView;
}
@end

@implementation M3CustomColorController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Custom Color";
    self.view.backgroundColor = [UIColor groupTableViewBackgroundColor];

    _scrollView = [[UIScrollView alloc] initWithFrame:self.view.bounds];
    _scrollView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _scrollView.backgroundColor = [UIColor clearColor];
    [self.view addSubview:_scrollView];

    CGFloat width = self.view.bounds.size.width;
    if (width < 280.0f) width = 280.0f;
    CGFloat contentWidth = width;

    UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(16.0f, 14.0f, contentWidth - 32.0f, 24.0f)];
    title.backgroundColor = [UIColor clearColor];
    title.font = [UIFont boldSystemFontOfSize:17.0f];
    title.text = @"Material Accent Color";
    title.textAlignment = NSTextAlignmentCenter;
    title.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [_scrollView addSubview:title];

    UILabel *subtitle = [[UILabel alloc] initWithFrame:CGRectMake(16.0f, 38.0f, contentWidth - 32.0f, 32.0f)];
    subtitle.backgroundColor = [UIColor clearColor];
    subtitle.font = [UIFont systemFontOfSize:12.0f];
    subtitle.textColor = [UIColor darkGrayColor];
    subtitle.numberOfLines = 2;
    subtitle.textAlignment = NSTextAlignmentCenter;
    subtitle.text = @"Drag around the wheel to choose hue.\nSaturation and lightness let you reach any color.";
    subtitle.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [_scrollView addSubview:subtitle];

    CGFloat wheelSize = MIN(230.0f, contentWidth - 40.0f);
    _wheel = [[M3HueWheelControl alloc] initWithFrame:CGRectMake((contentWidth - wheelSize) * 0.5f, 78.0f, wheelSize, wheelSize)];
    _wheel.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin;
    [_wheel addTarget:self action:@selector(colorChanged:) forControlEvents:UIControlEventValueChanged];
    [_scrollView addSubview:_wheel];

    CGFloat sliderWidth = contentWidth - 100.0f;
    if (sliderWidth < 150.0f) sliderWidth = 150.0f;

    UILabel *satLabel = [[UILabel alloc] initWithFrame:CGRectMake(20.0f, 322.0f, 80.0f, 22.0f)];
    satLabel.backgroundColor = [UIColor clearColor];
    satLabel.font = [UIFont systemFontOfSize:14.0f];
    satLabel.text = @"Saturation";
    [_scrollView addSubview:satLabel];

    _saturationValueLabel = [[UILabel alloc] initWithFrame:CGRectMake(contentWidth - 66.0f, 322.0f, 46.0f, 22.0f)];
    _saturationValueLabel.backgroundColor = [UIColor clearColor];
    _saturationValueLabel.font = [UIFont systemFontOfSize:13.0f];
    _saturationValueLabel.textAlignment = NSTextAlignmentRight;
    _saturationValueLabel.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    [_scrollView addSubview:_saturationValueLabel];

    _saturationSlider = [[UISlider alloc] initWithFrame:CGRectMake(20.0f, 346.0f, contentWidth - 40.0f, 28.0f)];
    _saturationSlider.minimumValue = 0.0f;
    _saturationSlider.maximumValue = 100.0f;
    _saturationSlider.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [_saturationSlider addTarget:self action:@selector(colorChanged:) forControlEvents:UIControlEventValueChanged];
    [_scrollView addSubview:_saturationSlider];

    UILabel *lightLabel = [[UILabel alloc] initWithFrame:CGRectMake(20.0f, 382.0f, 80.0f, 22.0f)];
    lightLabel.backgroundColor = [UIColor clearColor];
    lightLabel.font = [UIFont systemFontOfSize:14.0f];
    lightLabel.text = @"Lightness";
    [_scrollView addSubview:lightLabel];

    _lightnessValueLabel = [[UILabel alloc] initWithFrame:CGRectMake(contentWidth - 66.0f, 382.0f, 46.0f, 22.0f)];
    _lightnessValueLabel.backgroundColor = [UIColor clearColor];
    _lightnessValueLabel.font = [UIFont systemFontOfSize:13.0f];
    _lightnessValueLabel.textAlignment = NSTextAlignmentRight;
    _lightnessValueLabel.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    [_scrollView addSubview:_lightnessValueLabel];

    _lightnessSlider = [[UISlider alloc] initWithFrame:CGRectMake(20.0f, 406.0f, contentWidth - 40.0f, 28.0f)];
    _lightnessSlider.minimumValue = 0.0f;
    _lightnessSlider.maximumValue = 100.0f;
    _lightnessSlider.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [_lightnessSlider addTarget:self action:@selector(colorChanged:) forControlEvents:UIControlEventValueChanged];
    [_scrollView addSubview:_lightnessSlider];

    _preview = [[UIView alloc] initWithFrame:CGRectMake((contentWidth - 64.0f) * 0.5f, 446.0f, 64.0f, 64.0f)];
    _preview.layer.cornerRadius = 14.0f;
    _preview.layer.borderWidth = 1.0f;
    _preview.layer.borderColor = [UIColor colorWithWhite:0.0f alpha:0.18f].CGColor;
    _preview.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin;
    [_scrollView addSubview:_preview];

    _infoLabel = [[UILabel alloc] initWithFrame:CGRectMake(16.0f, 516.0f, contentWidth - 32.0f, 22.0f)];
    _infoLabel.backgroundColor = [UIColor clearColor];
    _infoLabel.font = [UIFont systemFontOfSize:13.0f];
    _infoLabel.textAlignment = NSTextAlignmentCenter;
    _infoLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [_scrollView addSubview:_infoLabel];

    UIButton *reset = [UIButton buttonWithType:UIButtonTypeRoundedRect];
    reset.frame = CGRectMake((contentWidth - 170.0f) * 0.5f, 546.0f, 170.0f, 34.0f);
    [reset setTitle:@"Reset to Violet" forState:UIControlStateNormal];
    reset.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin;
    [reset addTarget:self action:@selector(resetColor) forControlEvents:UIControlEventTouchUpInside];
    [_scrollView addSubview:reset];

    _scrollView.contentSize = CGSizeMake(contentWidth, 600.0f);
    [self loadCurrentColor];
}

- (void)viewWillDisappear:(BOOL)animated {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(persistColor) object:nil];
    [self persistColor];
    [super viewWillDisappear:animated];
}

- (void)viewDidUnload {
    [super viewDidUnload];
    _wheel = nil;
    _saturationSlider = nil;
    _lightnessSlider = nil;
    _preview = nil;
    _infoLabel = nil;
    _saturationValueLabel = nil;
    _lightnessValueLabel = nil;
    _scrollView = nil;
}

- (void)loadCurrentColor {
    NSDictionary *prefs = M3ReadPrefs();
    CGFloat hue = M3PrefDouble(prefs, @"customHue", 258.0f);
    CGFloat sat = M3PrefDouble(prefs, @"customSaturation", 42.0f);
    CGFloat light = M3PrefDouble(prefs, @"customLightness", 48.0f);
    _wheel.hue = hue;
    _saturationSlider.value = (float)M3Clamp(sat, 0.0f, 100.0f);
    _lightnessSlider.value = (float)M3Clamp(light, 0.0f, 100.0f);
    [self updatePreview];
}

- (void)updatePreview {
    CGFloat hue = _wheel.hue;
    CGFloat sat = _saturationSlider.value / 100.0f;
    CGFloat light = _lightnessSlider.value / 100.0f;
    _preview.backgroundColor = M3ColorFromHSL(hue, sat, light);
    _saturationValueLabel.text = [NSString stringWithFormat:@"%.0f%%", _saturationSlider.value];
    _lightnessValueLabel.text = [NSString stringWithFormat:@"%.0f%%", _lightnessSlider.value];
    _infoLabel.text = [NSString stringWithFormat:@"H %.0f°   S %.0f%%   L %.0f%%",
                       hue, _saturationSlider.value, _lightnessSlider.value];
}

- (void)persistColor {
    M3WriteNumber(@"customHue", _wheel.hue);
    M3WriteNumber(@"customSaturation", _saturationSlider.value);
    M3WriteNumber(@"customLightness", _lightnessSlider.value);
    M3WriteBool(@"customEnabled", YES);
    M3NotifyChanged();
}

- (void)colorChanged:(id)sender {
    [self updatePreview];
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(persistColor) object:nil];
    [self performSelector:@selector(persistColor) withObject:nil afterDelay:0.15];
}

- (void)resetColor {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(persistColor) object:nil];
    _wheel.hue = 258.0f;
    _saturationSlider.value = 42.0f;
    _lightnessSlider.value = 48.0f;
    [self updatePreview];
    [self persistColor];
}

@end