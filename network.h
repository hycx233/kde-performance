#pragma once

#include <QtCore/QElapsedTimer>
#include <QtCore/QFile>
#include <QtCore/QHash>
#include <QtCore/QRegularExpression>
#include <QtCore/QVariantMap>
#include <QtNetwork/QNetworkInterface>
#include <linux/if_tun.h>

class Network {
    struct Counters {
        int index;
        quint64 rx, tx;
    };
    QHash<QString, Counters> previous;
    QElapsedTimer timer;

    // One extra TUN slot. Keep tailscale0 on its own page.
    static QString tunnel(const QList<QNetworkInterface> &interfaces) {
        QString inactive;
        for (const auto &iface : interfaces) {
            const auto name = iface.name();
            if (name == "tailscale0" || !iface.flags().testFlag(QNetworkInterface::IsPointToPoint))
                continue;
            QFile flags("/sys/class/net/" + name + "/tun_flags");
            if (!flags.open(QFile::ReadOnly) || !(flags.readLine().trimmed().toUInt(nullptr, 0) & IFF_TUN))
                continue;
            if (iface.flags().testFlag(QNetworkInterface::IsRunning)) return name;
            inactive = name;
        }
        return inactive;
    }

    static QString prefix(const QString &name, const QString &tun) {
        if (name == "wlp0s20f3") return "wifi";
        if (name == "enp0s31f6") return "lan";
        if (name == "tailscale0") return "tailscale";
        if (!tun.isEmpty() && name == tun) return "tun";
        // Count the host side of each local Docker bridge once, excluding veth peers.
        static const QRegularExpression bridge("^br-[0-9a-f]{12}$");
        if (name == "docker0" || name == "br-easyconnect" || bridge.match(name).hasMatch())
            return "docker";
        return {};
    }

public:
    struct Link { int index; bool active; };
    void update(QVariantMap &result, const QHash<QString, Link> &links,
                const QByteArray &dev, qint64 elapsedNs, const QString &tun) {
        result["wifiState"] = result["lanState"] = "不可用";
        result["tailscaleState"] = result["tunState"] = "未创建";
        QStringList bridges;
        int active = 0;
        QHash<QString, Counters> current;
        for (const auto &line : dev.split('\n')) {
            const auto colon = line.indexOf(':');
            if (colon < 0) continue;
            const auto name = QString::fromLatin1(line.left(colon).trimmed());
            const auto key = prefix(name, tun);
            if (key.isEmpty() || !links.contains(name)) continue;
            const auto link = links.value(name);
            if (key == "docker") {
                bridges.append(name);
                if (link.active) ++active;
            } else if (key == "wifi" || key == "lan") {
                result[key+"State"] = link.active ? "已连接" : "未连接";
            } else {
                if (key == "tun") result["tunName"] = name;
                result[key+"State"] = link.active ? "已启用" : "已停用";
            }

            const auto fields = line.mid(colon + 1).simplified().split(' ');
            if (fields.size() < 9) continue;
            bool rxOk, txOk;
            const quint64 rx = fields[0].toULongLong(&rxOk), tx = fields[8].toULongLong(&txOk);
            if (!rxOk || !txOk) continue;
            current.insert(name, {link.index, rx, tx});
            result[key+"RxSum"] = result.value(key+"RxSum").toULongLong() + rx;
            result[key+"TxSum"] = result.value(key+"TxSum").toULongLong() + tx;

            // Difference each interface before summing, so a new bridge cannot spike the rate.
            const auto old = previous.constFind(name);
            if (old == previous.cend() || old->index != link.index || rx < old->rx || tx < old->tx
                || elapsedNs <= 0 || elapsedNs > 2500000000LL) continue;
            result[key+"Rx"] = result.value(key+"Rx").toDouble() + (rx-old->rx)*1e9/elapsedNs;
            result[key+"Tx"] = result.value(key+"Tx").toDouble() + (tx-old->tx)*1e9/elapsedNs;
        }
        previous.swap(current);
        bridges.sort();
        result["dockerCount"] = bridges.size();
        result["dockerActive"] = active;
        result["dockerNames"] = bridges.join(", ");
        result["dockerState"] = bridges.isEmpty() ? "未创建" : active ? "活跃" : "空闲";
    }

    void sample(QVariantMap &result) {
        QFile dev("/proc/net/dev");
        if (!dev.open(QIODevice::ReadOnly)) {
            if (!timer.isValid() || !previous.isEmpty())
                qWarning() << "local.performance: /proc/net/dev" << dev.errorString();
            previous.clear();
            timer.start();
            return;
        }
        const auto rows = dev.readAll();
        const auto elapsed = timer.isValid() ? timer.nsecsElapsed() : 0;
        timer.start();
        QHash<QString, Link> links;
        const auto interfaces = QNetworkInterface::allInterfaces();
        const auto tun = tunnel(interfaces);
        for (const auto &iface : interfaces) {
            const auto name = iface.name();
            const auto key = prefix(name, tun);
            if (key.isEmpty()) continue;
            const bool up = iface.flags().testFlag(QNetworkInterface::IsRunning);
            links.insert(name, {iface.index(), up});
            if (key == "docker") continue;
            if (iface.maximumTransmissionUnit() > 0)
                result[key+"Mtu"] = iface.maximumTransmissionUnit();
            if (!iface.hardwareAddress().isEmpty())
                result[key+"Mac"] = iface.hardwareAddress();
            const auto addresses = iface.addressEntries();
            for (const auto &entry : addresses) {
                const auto ip = entry.ip();
                const auto field = key + (ip.protocol() == QAbstractSocket::IPv4Protocol ? "IPv4" : "IPv6");
                if (!result.contains(field) || !ip.isLinkLocal()) result[field] = ip.toString();
            }
            if (key == "lan" && up) {
                QFile speed("/sys/class/net/enp0s31f6/speed");
                if (speed.open(QIODevice::ReadOnly)) {
                    const int mbps = speed.readLine().trimmed().toInt();
                    if (mbps > 0) result["lanSpeed"] = mbps;
                }
            }
        }
        update(result, links, rows, elapsed, tun);
    }
};
