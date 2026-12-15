#!/bin/sh
set -e
cd "$(dirname "$0")"

SDK=${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Android/Sdk}}
OUT=$PWD/build
mkdir -p "$OUT"
WORK=$(mktemp -d "$OUT/.onn-truehd.XXXXXXXX")
trap 'rm -rf -- "$WORK"' 0
PACKAGE=$WORK/package
mkdir "$PACKAGE" "$WORK/classes"
cp -R module/. "$PACKAGE/"

javac --release 8 -d "$WORK/classes" src/SetParam.java src/ManualFormats.java
"$SDK/build-tools/34.0.0/d8" --min-api 26 --output "$WORK" "$WORK/classes/SetParam.class"
cp "$WORK/classes.dex" "$PACKAGE/setparam.dex"
"$SDK/build-tools/34.0.0/d8" --min-api 26 --output "$WORK" "$WORK/classes/ManualFormats.class"
cp "$WORK/classes.dex" "$PACKAGE/manual.dex"

VERSION=$(sed -n 's/^version=//p' module/module.prop)
ARCHIVE=onn-truehd-dtshd-$VERSION.zip
(cd "$PACKAGE" && zip -qr9 "$WORK/$ARCHIVE" . -x '.*')
mv "$WORK/$ARCHIVE" "$OUT/$ARCHIVE"
echo "build/$ARCHIVE"
