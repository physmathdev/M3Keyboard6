TARGET := iphone:clang:latest:6.0
ARCHS := armv7 armv7s

include $(THEOS)/makefiles/common.mk

BUNDLE_NAME = M3Keyboard6Preferences
M3Keyboard6Preferences_FILES = M3RootListController.m M3CustomColorController.m
M3Keyboard6Preferences_FRAMEWORKS = UIKit QuartzCore CoreGraphics
M3Keyboard6Preferences_PRIVATE_FRAMEWORKS = Preferences
M3Keyboard6Preferences_INSTALL_PATH = /Library/PreferenceBundles
M3Keyboard6Preferences_CFLAGS = -fobjc-arc

include $(THEOS_MAKE_PATH)/bundle.mk
