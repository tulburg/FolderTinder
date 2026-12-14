#!/bin/sh
# Build FolderTinder into ./build and open it.
set -e
cd "$(dirname "$0")/.."
xcodegen generate --quiet
xcodebuild -project FolderTinder.xcodeproj -scheme FolderTinder -configuration Debug -derivedDataPath build -quiet build
open build/Build/Products/Debug/FolderTinder.app
