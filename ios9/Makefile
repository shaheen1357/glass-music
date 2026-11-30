# glass-music, iOS 9 / iPad 2 (armv7) port — Objective-C + UIKit, built with Theos.
# Everything under src/ is compiled; every src subdir is an include path so headers
# resolve wherever they live. Paths are RELATIVE (Theos resolves _FILES against the
# project dir; absolute paths from $(PWD) can confuse it).

TARGET := iphone:clang:latest:9.0
ARCHS := armv7

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = Glass

Glass_FILES = main.m $(shell find src -name '*.m')
Glass_FRAMEWORKS = UIKit CoreGraphics QuartzCore Foundation AVFoundation CoreMedia MediaPlayer
Glass_CFLAGS = -fobjc-arc $(addprefix -I,$(shell find src -type d))

include $(THEOS_MAKE_PATH)/application.mk
