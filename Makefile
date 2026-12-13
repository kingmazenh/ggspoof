TARGET = iphone:clang:latest:14.0
ARCHS = arm64
include $(THEOS)/makefiles/common.mk

LIBRARY_NAME = GGSpoof
GGSpoof_FILES = Tweak.m
GGSpoof_CFLAGS = -fobjc-arc
GGSpoof_FRAMEWORKS = UIKit
GGSpoof_LOGOS_DEFAULT_GENERATOR = internal

include $(THEOS_MAKE_PATH)/library.mk
