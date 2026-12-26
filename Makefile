TARGET := iphone:clang:latest:6.0
ARCHS := armv7 armv7s
INSTALL_TARGET_PROCESSES = SpringBoard

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = M3Keyboard6
M3Keyboard6_FILES = Tweak.xm
M3Keyboard6_FRAMEWORKS = Foundation UIKit CoreGraphics QuartzCore ImageIO
M3Keyboard6_LIBRARIES = substrate
M3Keyboard6_CFLAGS = -fobjc-arc

SUBPROJECTS += prefs

include $(THEOS_MAKE_PATH)/tweak.mk
include $(THEOS_MAKE_PATH)/aggregate.mk

after-install::
	install.exec "killall -9 SpringBoard"
