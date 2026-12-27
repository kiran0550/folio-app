#!/bin/bash
set -eu
cd "$(dirname "$0")"
bundle=${FOLIO_BUILD_DIR:-.}/Folio.app
app="$bundle/Contents"
mkdir -p "$app"/{MacOS,Resources,Frameworks} runtime/cache
cp Info.plist "$app/"
cp runtime/build/bin/lib*.dylib "$app/Frameworks/"
cp runtime/build/bin/LICENSE* runtime/build/bin/ggml*.{h,metal} "$app/Resources/"
if ! cmp -s runtime/model.gguf "$app/Resources/model.gguf"; then
    cp -c runtime/model.gguf "$app/Resources/model.gguf" || cp runtime/model.gguf "$app/Resources/"
fi
clang -mmacosx-version-min=14.0 -O2 -Iruntime/include -c Engine.c -o runtime/Engine.o
swiftc -target arm64-apple-macosx14.0 -module-cache-path runtime/cache -import-objc-header Engine.h Documents.swift Sessions.swift Folio.swift runtime/Engine.o -Lruntime/build/bin -lllama -Xlinker -rpath -Xlinker @executable_path/../Frameworks -o "$app/MacOS/Folio"
codesign --force --sign - --entitlements Privacy.plist "$bundle"
codesign --verify --deep "$bundle"
