TARGET := iphone:clang:latest:15.0
ARCHS := arm64 arm64e

INSTALL_TARGET_PROCESSES := SpringBoard

include $(THEOS)/makefiles/common.mk

TWEAK_NAME := LiquidSwitch

LiquidSwitch_FILES := Tweak.xm LGSwitchGlassView.m
LiquidSwitch_CFLAGS := -fobjc-arc -O2 -Wall
LiquidSwitch_FRAMEWORKS := UIKit QuartzCore

include $(THEOS_MAKE_PATH)/tweak.mk
