#!/bin/sh
# Rebuild the macOS interpreter from the accompanying source and patch.
set -eu
cd "$(dirname "$0")"
src="$PWD"
work=$(mktemp -d)
cd "$work"
unzip -q "$src/PCSX-ReARMed-source.zip"
cd pcsx_rearmed-master
patch -p1 < "$src/PCSX-ReARMed-mac.patch"
cd ..
cp -R pcsx_rearmed-master pcsx-x64
for name in arm64 x86_64; do
  case "$name" in
    arm64) folder=pcsx_rearmed-master;;
    x86_64) folder=pcsx-x64;;
  esac
  (cd "$folder" && make -j6 -f Makefile.libretro platform=osx ARCH="$name" ARCHFLAGS="-arch $name -mmacosx-version-min=11.0" DYNAREC=0 CC=clang CXX=clang++)
done
n=pcsx_rearmed_libretro.dylib
lipo -create "pcsx_rearmed-master/$n" "pcsx-x64/$n" -output "$n"
codesign -f -s - --timestamp=none "$n"
printf 'Built %s/%s\n' "$work" "$n"
