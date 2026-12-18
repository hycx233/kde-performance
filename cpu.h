#pragma once
#include <QtCore/QDir>
#include <QtCore/QFile>
#include <QtCore/QSet>
#include <QtCore/QVariantMap>

class Cpu {
    QString packagePath;
    const QString policy = "/sys/devices/system/cpu/cpu0/cpufreq/";

    static QString line(const QString &path) {
        QFile file(path);
        if (!file.open(QFile::ReadOnly)) return {};
        return QString::fromLatin1(file.readLine().trimmed());
    }

    static QList<int> cpuList(const QString &path) {
        QList<int> result;
        for (const auto &part : line(path).split(',', Qt::SkipEmptyParts)) {
            bool ok;
            const int first = part.section('-', 0, 0).toInt(&ok);
            if (!ok) continue;
            const int last = part.section('-', -1).toInt(&ok);
            if (ok) for (int i = first; i <= last; ++i) result.append(i);
        }
        return result;
    }
public:
    Cpu() {
        const QDir sensors("/sys/class/hwmon");
        for (const auto &name : sensors.entryList({"hwmon*"}, QDir::Dirs)) {
            const auto dir = sensors.filePath(name);
            if (line(dir + "/name") == "coretemp" && line(dir + "/temp1_label") == "Package id 0") {
                packagePath = dir + "/temp1_input";
                break;
            }
        }
    }

    QVariantMap hardware() const {
        const auto big = cpuList("/sys/bus/event_source/devices/cpu_core/cpus");
        const auto small = cpuList("/sys/bus/event_source/devices/cpu_atom/cpus");
        const bool hybrid = line("/sys/class/dmi/id/product_name") == "21VG"
                            && big.size() == 4 && small.size() == 12;
        QVariantList cores;
        QSet<QString> counted;
        QVariantMap hw;
        for (int id : cpuList("/sys/devices/system/cpu/online")) {
            const QString dir = QString("/sys/devices/system/cpu/cpu%1/").arg(id);
            const QDir cache(dir + "cache");
            bool hasL3 = false;
            for (const auto &entry : cache.entryList({"index*"}, QDir::Dirs)) {
                const auto index = cache.filePath(entry) + "/";
                const QString level = line(index + "level");
                hasL3 |= level == "3";
                const QString group = line(index + "shared_cpu_list");
                const QString key = level + line(index + "type") + "/" + group;
                if (group.isEmpty() || counted.contains(key)) continue;
                counted.insert(key);
                const auto size = line(index + "size");
                if (size.endsWith('K')) {
                    auto &total = hw["l" + level];
                    total = total.toInt() + size.chopped(1).toInt();
                }
            }
            QString kind;
            if (big.contains(id)) kind = "P";
            if (small.contains(id)) {
                // The 358H LP-E cluster is on the low-power island, outside the shared L3.
                const bool lp = hybrid && !hasL3 && line(dir + "cpufreq/cpuinfo_max_freq") == "3300000";
                kind = lp ? "LP-E" : "E";
            }
            cores.append(QVariantMap{{"id",id}, {"kind",kind}});
            if (!kind.isEmpty()) {
                hw[kind] = hw.value(kind).toInt() + 1;
                const auto base = line(dir + "cpufreq/base_frequency").toInt();
                if (base > 0) hw[kind+"Base"] = base / 1e6;
            }
        }
        hw["cores"] = cores;
        hw["driver"] = line(policy + "scaling_driver");
        if (QFile::exists("/sys/module/kvm_intel")) hw["virtualization"] = "KVM / VT-x";
        return hw;
    }

    void sample(QVariantMap &result) const {
        const QDir proc("/proc");
        result["processes"] = proc.entryList({"[0-9]*"}, QDir::Dirs, QDir::Unsorted).size();
        const auto threads = line("/proc/loadavg").section('/', 1).section(' ', 0, 0).toInt();
        const auto files = line("/proc/sys/fs/file-nr").section('\t', 0, 0).toLongLong();
        if (threads > 0) result["threads"] = threads;
        if (files > 0) result["files"] = files;
        result["governor"] = line(policy + "scaling_governor");
        result["preference"] = line(policy + "energy_performance_preference");
        for (const auto &space : {QStringLiteral("msr"),QStringLiteral("mmio")}) {
            const QString base = space == "msr" ? "/sys/class/powercap/intel-rapl:0/"
                                                : "/sys/class/powercap/intel-rapl-mmio:0/";
            if (line(base+"enabled") != "1") continue;
            for (int i = 0; i < 2; ++i) {
                const auto limit = line(base+QString("constraint_%1_power_limit_uw").arg(i)).toLongLong();
                if (limit > 0) result[space+QString::number(i+1)] = limit / 1e6;
            }
        }
        if (!packagePath.isEmpty()) {
            bool ok;
            const int temp = line(packagePath).toInt(&ok);
            if (ok) result["packageTemp"] = temp / 1000.0;
        }
    }
};
