# Milestone 0 of the iOS 9 port: a UIKit app that draws "H".
# Proves the toolchain emits armv7, the app installs on the jailbroken iPad 2,
# and the view layer renders. The real app is built on whatever launches clean.

TARGET := iphone:clang:latest:9.0
ARCHS := armv7

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = GlassH

GlassH_FILES = main.m AppDelegate.m
GlassH_FRAMEWORKS = UIKit CoreGraphics
GlassH_CFLAGS = -fobjc-arc

include $(THEOS_MAKE_PATH)/application.mk
