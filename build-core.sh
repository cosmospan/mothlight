#!/bin/sh
set -eu
cd "$(dirname "$0")"
mkdir -p build
cd core
blood check
blood test
blood lint
blood build core --emit staticlib --emit-header ../build/Core.h -o ../build/libCore.a
