#include "power.h"
#include "cpu.h"
#include "network.h"
#include "gpu_memory.h"
#include "details.h"
#include <QtCore/QDateTime>
#include <QtCore/QDir>
#include <QtCore/QElapsedTimer>
#include <QtCore/QFile>
#include <QtCore/QVariant>
#include <QtDBus/QDBusArgument>
#include <QtDBus/QDBusConnection>
#include <QtDBus/QDBusMessage>
#include <QtDBus/QDBusPendingCallWatcher>
#include <QtQml/QQmlExtensionPlugin>
#include <QtQml/qqml.h>
#include <algorithm>

namespace {
QByteArray readValue(const QString &path)
{
    QFile f(path);
    if (!f.open(QIODevice::ReadOnly)) return {};
    return f.readLine().trimmed();
}

std::optional<qint64> number(const QString &path)
{
    bool ok;
    qint64 v = readValue(path).toLongLong(&ok);
    if (!ok || v < 0) return {};
    return v;
}

class Counter {
    QString folder;
    qint64 range = 0;
    std::optional<qint64> last;
    QElapsedTimer elapsed;
public:
    explicit Counter(const QByteArray &domain) {
        QDir root("/sys/class/powercap");
        for (const auto &dir : root.entryList({"intel-rapl:*"},QDir::Dirs)) {
            const auto path = root.filePath(dir);
            if (readValue(path + "/name") != domain) continue;
            folder = path;
            range = number(path + "/max_energy_range_uj").value_or(0);
            sample();
            return;
        }
        qWarning() << "local.performance: unavailable RAPL domain" << domain;
    }

    Power::Reading sample() {
        if (folder.isEmpty()) return {};
        const auto value = number(folder + "/energy_uj");
        Power::Reading result;
        if (last && value)
            result = Power::watts(*last, *value, range, elapsed.nsecsElapsed());
        if (!value && (last || !elapsed.isValid()))
            qWarning() << "local.performance: cannot read" << folder + "/energy_uj";
        elapsed.start();
        last = value;
        return result;
    }
};
}

class Meter : public QObject {
    Q_OBJECT
    QML_ELEMENT
    Counter package{"package-0"};
    Counter cores{"core"};
    Counter uncore{"uncore"};
    Counter dram{"dram"};
    Counter psys{"psys"};
    const bool calibrated = readValue("/sys/class/dmi/id/product_name") == "21VG";
    qint64 lastRequest = 0;
    Cpu processor;
    Details details;
    Network network;
public:
    Q_INVOKABLE QVariantMap hardware() const {
        auto hw = processor.hardware();
        // KSysGuard groups this battery's sensors by its serial number.
        const auto serial = readValue("/sys/class/power_supply/BAT0/serial_number");
        if (!serial.isEmpty())
            hw["batterySensor"] = QStringLiteral("power/") + QString::fromLatin1(serial) + '/';
        return hw;
    }

    Q_INVOKABLE QVariantMap sample() {
        const QString bat = "/sys/class/power_supply/BAT0/";
        const auto status = readValue(bat + "status");
        const auto microwatts = number(bat + "power_now");
        const bool offline = readValue("/sys/class/power_supply/ADP1/online") == "0";
        Power::Reading rate;
        if (microwatts) {
            if (status == "Charging") rate = double(*microwatts) / 1e6;
            else if (status == "Discharging") rate = -double(*microwatts) / 1e6;
            else if (!*microwatts && (status == "Full" || status == "Not charging")) rate = 0;
        }
        const auto cpu = package.sample();
        const auto total = Power::system(offline, rate, psys.sample(), calibrated);
        QVariantMap result;
        if (const auto v = cores.sample()) result["coresPower"] = *v;
        if (const auto v = uncore.sample()) result["uncorePower"] = *v;
        if (const auto v = dram.sample()) result["dramPower"] = *v;
        const QString throttle = "/sys/devices/system/cpu/cpu0/thermal_throttle/package_throttle_";
        if (const auto v = number(throttle+"count")) result["throttleCount"] = *v;
        if (const auto v = number(throttle+"total_time_ms")) result["throttleTime"] = *v;
        const QString gt = "/sys/class/drm/card0/device/tile0/gt";
        result["gpuLimit"] = QString::fromLatin1(readValue(gt+"0/freq0/throttle/reasons"));
        result["mediaLimit"] = QString::fromLatin1(readValue(gt+"1/freq0/throttle/reasons"));
        if (const auto rating = number("/sys/bus/platform/devices/INTC10D8:00/dptf_power/adapter_rating_mw");
            !offline && rating && *rating > 0) result["adapterRating"] = *rating / 1000.0;
        processor.sample(result);
        details.sample(result);
        result.insert(SharedGpuMemory::sample());
        network.sample(result);
        result["status"] = QString::fromLatin1(status);
        if (const auto cycles = number(bat + "cycle_count")) result["cycles"] = *cycles;
        if (rate) result["rate"] = *rate;
        if (cpu) result["packagePower"] = *cpu;
        if (total) {
            result["systemPower"] = *total;
            result["fromBattery"] = offline && rate && *rate < 0;
        }
        return result;
    }

    Q_INVOKABLE void refreshHistory() {
        const auto now = QDateTime::currentSecsSinceEpoch();
        if (now >= lastRequest && now - lastRequest < 60) return;
        lastRequest = now;
        for (const QString &kind : {QStringLiteral("charge"), QStringLiteral("rate")}) {
            auto request = QDBusMessage::createMethodCall(
                "org.freedesktop.UPower", "/org/freedesktop/UPower/devices/battery_BAT0",
                "org.freedesktop.UPower.Device", "GetHistory");
            request << kind << uint(86400) << uint(0xffffffff);
            auto *watch = new QDBusPendingCallWatcher(
                QDBusConnection::systemBus().asyncCall(request, 6000), this);
            connect(watch, &QDBusPendingCallWatcher::finished, this, [this, kind, watch] {
                const auto reply = watch->reply();
                watch->deleteLater();
                if (reply.type() != QDBusMessage::ReplyMessage || reply.signature() != "a(udu)") {
                    qWarning() << "local.performance: GetHistory" << kind
                               << reply.errorMessage() << reply.signature();
                    emit historyReady(kind, {}, false);
                    return;
                }
                const QDBusArgument rows = reply.arguments().constFirst().value<QDBusArgument>();
                QVariantList points;
                const auto end = QDateTime::currentSecsSinceEpoch();
                bool gap = false;
                rows.beginArray();
                while (!rows.atEnd()) {
                    uint stamp, state;
                    double value;
                    rows.beginStructure();
                    rows >> stamp >> value >> state;
                    rows.endStructure();
                    if (stamp > end || stamp < end - 86400) continue;
                    auto y = Power::historyValue(value, state, kind == "rate");
                    if (!y) {
                        gap = true;
                        continue;
                    }
                    // UPower sends newest first. Mark a break after this older point.
                    points.append(QVariant(QVariantList{qint64(stamp)*1000, *y, gap}));
                    gap = false;
                }
                rows.endArray();
                std::reverse(points.begin(),points.end());
                emit historyReady(kind, points, true);
            });
        }
    }
signals:
    void historyReady(const QString &kind, const QVariantList &points, bool ok);
};

class LocalPowerPlugin final : public QQmlExtensionPlugin {
    Q_OBJECT
    Q_PLUGIN_METADATA(IID QQmlExtensionInterface_iid)
public:
    void registerTypes(const char *uri) override {
        qmlRegisterType<Meter>(uri, 1, 0, "Meter");
    }
};
#include "meter.moc"
