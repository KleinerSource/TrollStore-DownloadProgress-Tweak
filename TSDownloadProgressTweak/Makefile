# Build TSDownloadProgress.dylib on macOS (with Xcode Command Line Tools) or Linux (with iOS SDK / Theos)
# Usage on macOS:
#   make
#
# Output:
#   TSDownloadProgress.dylib (arm64, iOS 14.0+)

SDK ?= $(shell xcrun --sdk iphoneos --show-sdk-path 2>/dev/null)
CC ?= $(shell xcrun --sdk iphoneos --find clang 2>/dev/null)

CFLAGS = -arch arm64 -isysroot $(SDK) -miphoneos-version-min=14.0 -fobjc-arc -Wall -O2
LDFLAGS = -shared -framework UIKit -framework Foundation -Wl,-install_name,@executable_path/TSDownloadProgress.dylib

all: TSDownloadProgress.dylib

TSDownloadProgress.dylib: TSDownloadProgress.m
	$(CC) $(CFLAGS) $(LDFLAGS) -o $@ $<
	codesign -s - $@ || true

clean:
	rm -f TSDownloadProgress.dylib
