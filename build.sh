#!/bin/bash
set -eu
cd "$(dirname "$0")"
app=build/贾维斯.app
mkdir -p "$app/Contents/MacOS"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>Jarvis</string>
<key>CFBundleIdentifier</key><string>local.chenglongye.jarvis</string>
<key>CFBundleIconFile</key><string>Jarvis.icns</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>NSMicrophoneUsageDescription</key><string>仅在你点语音后收听中文指令。</string>
<key>NSSpeechRecognitionUsageDescription</key><string>使用本机普通话识别将语音转成可编辑的指令。</string>
<key>CFBundleName</key><string>贾维斯</string>
<key>CFBundleDisplayName</key><string>贾维斯</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>26.0</string>
</dict></plist>
PLIST
swiftc -parse-as-library -swift-version 5 -module-cache-path "$PWD/.local/cache" Feather.swift Voice.swift Tasks.swift Jarvis.swift -o "$app/Contents/MacOS/Jarvis"
if [[ -x .local/llama-b13418/llama-completion ]]; then
    resources="$app/Contents/Resources"
    mkdir -p "$resources/llama-b13418"
    cp -c .local/model.gguf "$resources/" || cp .local/model.gguf "$resources/"
    cp -P .local/llama-b13418/{llama-completion,*.dylib,LICENSE} "$resources/llama-b13418/"
fi
mkdir -p "$app/Contents/Resources"
cp Jarvis.icns Qwen-LICENSE.txt "$app/Contents/Resources/"
codesign --force --sign - "$app"
