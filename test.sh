#!/bin/sh
# Builds and runs AutoKey's tests (no real keys get pressed).   Usage: sh test.sh
set -e
cd "$(dirname "$0")" || exit 1

mkdir -p .build
swiftc -D TESTING -parse-as-library AutoKey.swift Tests/AutoKeyTests.swift -o .build/tests
.build/tests
