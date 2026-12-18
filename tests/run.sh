#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
c++ -fPIC -Wall -Wextra -std=c++17 -O2 tests/network.cpp $(pkg-config --cflags --libs Qt6Core Qt6Network) -o build/check-network
build/check-network
c++ -fPIC -Wall -Wextra -std=c++17 -O2 tests/check.cpp $(pkg-config --cflags --libs Qt6Qml Qt6DBus) -o build/check
QT_LOGGING_RULES="*.debug=true;qt.*.debug=false" build/check "${1:-$PWD/share/ksysguard/sensorfaces/local.performance/contents/ui}"
