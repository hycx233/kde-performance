#pragma once
#include <QtCore/QElapsedTimer>
#include <QtCore/QFile>
#include <QtCore/QFileInfo>
#include <QtCore/QStorageInfo>
#include <QtCore/QVariant>
#include <algorithm>

class Details {
    QVariantMap fixed;
    QElapsedTimer interval;
    qint64 requests = 0, waitMs = 0, busyMs = 0;

    static QByteArray readFile(const QString &path) {
        QFile file(path);
        if (!file.open(QIODevice::ReadOnly)) return {};
        return file.readAll().trimmed();
    }

    static void addNumber(QVariantMap &values, const QString &key, const QString &path) {
        bool ok;
        const auto value = readFile(path).toLongLong(&ok);
        if (ok && value >= 0) values[key] = value;
    }

    static void memory(QVariantMap &values) {
        for (const auto &line : readFile("/proc/meminfo").split('\n')) {
            QString key;
            if (line.startsWith("MemAvailable:")) key = "available";
            else if (line.startsWith("Committed_AS:")) key = "committed";
            else if (line.startsWith("CommitLimit:")) key = "commitLimit";
            else if (line.startsWith("Shmem:")) key = "shared";
            else continue;
            const auto fields = line.simplified().split(' ');
            if (fields.size() != 3 || fields[2] != "kB") continue;
            bool ok;
            const auto kib = fields[1].toLongLong(&ok);
            if (ok && kib >= 0) values[key] = kib * 1024;
        }
    }

    void disk(QVariantMap &values) {
        const auto fields = readFile("/sys/class/block/nvme0n1/stat").simplified().split(' ');
        const auto elapsed = interval.isValid() ? interval.elapsed() : 0;
        interval.invalidate();
        if (fields.size() < 10) return;
        qint64 stats[10];
        for (int i = 0; i < 10; ++i) {
            bool ok;
            stats[i] = fields[i].toLongLong(&ok);
            if (!ok || stats[i] < 0) return;
        }

        // Diskstats always counts 512-byte sectors, independent of logical_block_size.
        values["readSum"] = stats[2] * 512;
        values["writeSum"] = stats[6] * 512;
        const auto completed = stats[0] + stats[4];
        const auto waited = stats[3] + stats[7];
        if (elapsed > 0 && elapsed <= 2500 && stats[9] >= busyMs
                && completed >= requests && waited >= waitMs) {
            values["diskBusy"] = std::min(100.0, (stats[9] - busyMs) * 100.0 / elapsed);
            if (completed > requests)
                values["diskLatency"] = double(waited - waitMs) / (completed - requests);
        }
        requests = completed;
        waitMs = waited;
        busyMs = stats[9];
        interval.start();
    }

public:
    Details() {
        const auto text = [this](const QString &key, const QString &value) {
            if (!value.isEmpty()) fixed[key] = value;
        };
        const QString nvme = "/sys/class/block/nvme0n1/";
        text("diskFirmware", QString::fromLatin1(readFile(nvme + "device/firmware_rev")));
        addNumber(fixed, "blockSize", nvme + "queue/logical_block_size");
        text("rootFs", QString::fromLatin1(QStorageInfo::root().fileSystemType()));

        const QString gpu = "/sys/class/drm/card0/device";
        text("gpuPci", QFileInfo(QFileInfo(gpu).symLinkTarget()).fileName());
        text("gpuDriver", QFileInfo(QFileInfo(gpu + "/driver").symLinkTarget()).fileName());
        addNumber(fixed, "gpuMax", gpu + "/tile0/gt0/freq0/rp0_freq");
        addNumber(fixed, "mediaMax", gpu + "/tile0/gt1/freq0/rp0_freq");

        const QString bat = "/sys/class/power_supply/BAT0/";
        text("batteryTech", QString::fromLatin1(readFile(bat + "technology")));
        bool ok;
        const auto microvolts = readFile(bat + "voltage_min_design").toLongLong(&ok);
        if (ok && microvolts > 0) fixed["designVolts"] = microvolts / 1e6;
    }

    void sample(QVariantMap &values) {
        values.insert(fixed);
        memory(values);
        disk(values);
        addNumber(values, "mediaClock", "/sys/class/drm/card0/device/tile0/gt1/freq0/act_freq");
        const auto modes = readFile("/sys/class/power_supply/BAT0/charge_types");
        const auto left = modes.indexOf('[');
        const auto right = modes.indexOf(']');
        if (left >= 0 && right > left + 1)
            values["chargeMode"] = QString::fromLatin1(modes.mid(left + 1, right - left - 1));
        const auto online = readFile("/sys/class/power_supply/ADP1/online");
        if (online == "0" || online == "1") values["acOnline"] = (online == "1");
    }
};
