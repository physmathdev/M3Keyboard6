#import "M3RootListController.h"
#import <CoreFoundation/CoreFoundation.h>

static NSString *const kM3PrefsDomain = @"com.physmath.m3keyboard6";
static NSString *const kM3PrefsPlistPath = @"/var/mobile/Library/Preferences/com.physmath.m3keyboard6.plist";
static NSString *const kM3BackgroundDirectory = @"/var/mobile/Library/M3Keyboard6";
static NSString *const kM3BackgroundPath = @"/var/mobile/Library/M3Keyboard6/background.png";

static void M3WritePlistValue(NSString *key, id value) {
    NSMutableDictionary *dict = [NSMutableDictionary dictionaryWithContentsOfFile:kM3PrefsPlistPath];
    if (!dict) dict = [NSMutableDictionary dictionary];
    if (value) [dict setObject:value forKey:key];
    else [dict removeObjectForKey:key];
    [dict writeToFile:kM3PrefsPlistPath atomically:YES];
}

static void M3WritePreference(NSString *key, id value) {
    CFPreferencesSetAppValue((__bridge CFStringRef)key,
                             (__bridge CFPropertyListRef)value,
                             (__bridge CFStringRef)kM3PrefsDomain);
    CFPreferencesAppSynchronize((__bridge CFStringRef)kM3PrefsDomain);
    // Also write immediately; some iOS 6 processes keep a stale
    // CFPreferences cache and only see the change after a respring.
    M3WritePlistValue(key, value);
}

static void M3RemovePreference(NSString *key) {
    CFPreferencesSetAppValue((__bridge CFStringRef)key,
                             NULL,
                             (__bridge CFStringRef)kM3PrefsDomain);
    CFPreferencesAppSynchronize((__bridge CFStringRef)kM3PrefsDomain);
    M3WritePlistValue(key, nil);
}

static void M3NotifyChanged(void) {
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         CFSTR("com.physmath.m3keyboard6/preferences.changed"),
                                         NULL, NULL, YES);
}

@implementation M3RootListController

- (NSArray *)specifiers {
    if (!_specifiers) {
        _specifiers = [self loadSpecifiersFromPlistName:@"Root" target:self];
    }
    return _specifiers;
}

- (void)setPreferenceValue:(id)value specifier:(PSSpecifier *)specifier {
    [super setPreferenceValue:value specifier:specifier];

    NSString *key = [specifier propertyForKey:@"key"];
    NSString *domain = [specifier propertyForKey:@"defaults"];
    if (![domain isKindOfClass:[NSString class]] || domain.length == 0) {
        domain = kM3PrefsDomain;
    }
    if ([key isKindOfClass:[NSString class]] && key.length > 0) {
        CFPreferencesSetAppValue((__bridge CFStringRef)key,
                                 (__bridge CFPropertyListRef)value,
                                 (__bridge CFStringRef)domain);
        CFPreferencesAppSynchronize((__bridge CFStringRef)domain);
        M3WritePlistValue(key, value);
    }

    // Picking one of the six presets should immediately leave custom-colour
    // mode; otherwise the custom colour would keep overriding the new preset.
    if ([key isEqualToString:@"accent"]) {
        M3WritePreference(@"customEnabled", [NSNumber numberWithBool:NO]);
    }

    M3NotifyChanged();
}

- (UIImage *)normalizedBackgroundImage:(UIImage *)image {
    if (!image) return nil;
    CGSize source = image.size;
    if (source.width <= 0.0f || source.height <= 0.0f) return nil;
    CGFloat maxSide = 1600.0f;
    CGFloat scale = MIN(1.0f, maxSide / MAX(source.width, source.height));
    CGSize target = CGSizeMake(source.width * scale, source.height * scale);
    if (target.width < 1.0f) target.width = 1.0f;
    if (target.height < 1.0f) target.height = 1.0f;
    UIGraphicsBeginImageContextWithOptions(target, NO, 1.0f);
    [image drawInRect:CGRectMake(0.0f, 0.0f, target.width, target.height)];
    UIImage *normalized = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return normalized;
}

- (void)saveBackgroundImage:(UIImage *)image {
    UIImage *normalized = [self normalizedBackgroundImage:image];
    if (!normalized) return;

    // Store the picture in the preferences domain so every sandboxed app and
    // process that hosts a keyboard can read it, even though it cannot read
    // arbitrary files from /var/mobile/Library.
    NSData *jpeg = UIImageJPEGRepresentation(normalized, 0.88f);
    if (!jpeg) return;
    M3WritePreference(@"backgroundImageData", jpeg);
    M3WritePreference(@"customBackgroundEnabled", [NSNumber numberWithBool:YES]);
    M3NotifyChanged();
}

- (void)chooseBackgroundImage:(PSSpecifier *)specifier {
    if (![UIImagePickerController isSourceTypeAvailable:UIImagePickerControllerSourceTypePhotoLibrary]) return;
    UIImagePickerController *picker = [[UIImagePickerController alloc] init];
    picker.sourceType = UIImagePickerControllerSourceTypePhotoLibrary;
    picker.allowsEditing = YES;
    picker.delegate = self;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)removeBackgroundImage:(PSSpecifier *)specifier {
    [[NSFileManager defaultManager] removeItemAtPath:kM3BackgroundPath error:NULL];
    M3RemovePreference(@"backgroundImageData");
    M3RemovePreference(@"backgroundImagePath");
    M3WritePreference(@"customBackgroundEnabled", [NSNumber numberWithBool:NO]);
    M3NotifyChanged();
}

- (void)imagePickerController:(UIImagePickerController *)picker
didFinishPickingMediaWithInfo:(NSDictionary *)info {
    UIImage *image = [info objectForKey:UIImagePickerControllerEditedImage];
    if (!image) image = [info objectForKey:UIImagePickerControllerOriginalImage];
    [picker dismissViewControllerAnimated:YES completion:nil];
    if (image) [self saveBackgroundImage:image];
}

- (void)imagePickerControllerDidCancel:(UIImagePickerController *)picker {
    [picker dismissViewControllerAnimated:YES completion:nil];
}

@end
