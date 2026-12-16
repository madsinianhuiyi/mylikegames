#!/bin/sh
set -eu
cd "$(dirname "$0")"
export MACOSX_DEPLOYMENT_TARGET=13.0
python3 catalog_games.py
python3 validate_catalog.py
shasum -a 256 -c checksums.txt
mkdir -p build/core
if [ ! -f build/core/Makefile.star ]; then
    tar -xzf vendor/fceumm.tar.gz -C build/core --strip-components 1
    sed 's/^GIT_VERSION := .*/GIT_VERSION := fb919fb/' build/core/Makefile.libretro > build/core/Makefile.star
fi
make -s -j6 -C build/core -f Makefile.star -f "$PWD/static.mk" platform=osx HAVE_HDPACK=0 WANT_32BPP=1 stararcade.a
clang -O2 -Wall -Wextra -Ibuild/core/src/drivers/libretro/libretro-common/include -c bridge.c -o build/bridge.o
out="$PWD/build/星火游戏厅.app"
mkdir -p "$out/Contents/MacOS"
cp Info.plist "$out/Contents/Info.plist"
ditto assets "$out/Contents/Resources"
xcrun swiftc -swift-version 5 -parse-as-library -O -target arm64-apple-macosx13.0 -import-objc-header bridge.h Cartridge.swift Player.swift ArcadeGames.swift Console.swift Arcade.swift build/bridge.o build/core/stararcade.a -lz -framework SwiftUI -framework AppKit -framework AVFoundation -o "$out/Contents/MacOS/StarArcade"
plutil -lint "$out/Contents/Info.plist"
codesign --force --sign - --timestamp=none "$out"
codesign --verify --deep --strict --verbose=2 "$out"
