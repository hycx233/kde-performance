#!/bin/bash
set -eu
cd "$(dirname "$0")"
mkdir -p build
"$(pkg-config --variable=libexecdir Qt6Core)/moc" --output-json $(pkg-config --cflags Qt6Qml Qt6DBus Qt6Network) meter.cpp -o build/meter.moc
"$(pkg-config --variable=libexecdir Qt6Core)/qmltyperegistrar" --import-name LocalPower --major-version 1 --minor-version 0 --generate-qmltypes share/ksysguard/sensorfaces/local.performance/contents/ui/power/localpower.qmltypes -o build/registration.cpp build/meter.moc.json
c++ -std=c++17 -O2 -Wall -Wextra -Ibuild -shared -fPIC meter.cpp $(pkg-config --cflags --libs Qt6Qml Qt6DBus Qt6Network) -o build/liblocalpower.so
install -m755 build/liblocalpower.so share/ksysguard/sensorfaces/local.performance/contents/ui/power/
