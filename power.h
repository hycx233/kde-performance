#pragma once
#include <cmath>
#include <optional>
#include <QtCore/QtGlobal>

namespace Power {
using Reading = std::optional<double>;

// RAPL counters wrap at max_energy_range_uj. Discard suspend and reset intervals.
inline Reading watts(qint64 previous, qint64 value, qint64 range, qint64 elapsedNs)
{
    if (elapsedNs <= 0 || elapsedNs > 2500000000LL)
        return {};
    qint64 delta = value - previous;
    if (delta < 0) {
        if (range <= 0 || previous < range * 9 / 10 || value > range / 10)
            return {};
        delta += range;
    }
    return double(delta) * 1000.0 / elapsedNs;
}

inline Reading system(bool offline, Reading battery, Reading psys, bool thinkBook21VG)
{
    if (offline && battery && *battery < 0)
        return -*battery;
    if (thinkBook21VG && psys)
        return *psys * 2;
    return {};
}

// UPower stores magnitudes and charge state separately. Unknown marks a gap.
inline Reading historyValue(double value, uint state, bool rate)
{
    if (!state || !std::isfinite(value))
        return {};
    if (!rate)
        return value >= 0 && value <= 100 ? Reading(value) : Reading();
    if (state == 1)
        return std::abs(value);
    if (state == 2)
        return -std::abs(value);
    if (value == 0)
        return 0;
    return {};
}
}
