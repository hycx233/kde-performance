#include "../network.h"
#include <cassert>

int main() {
    Network net;
    QHash<QString, Network::Link> links{
        {"wlp0s20f3", {1, true}}, {"enp0s31f6", {2, false}}, {"tailscale0", {3, true}},
        {"docker0", {4, true}}, {"br-easyconnect", {5, false}}, {"veth001", {6, true}},
        {"br-unrelated", {7, true}}
    };
    auto sample = [&](const QByteArray &rows, qint64 ns = 1000000000LL) {
        QVariantMap out;
        net.update(out, links, rows, ns, "tun0");
        return out;
    };
    auto r = sample("Inter-| Receive | Transmit\n"
                    "  wlp0s20f3: 123 0 0 0 0 0 0 0 456 0 0 0 0 0 0 0\n"
                    "enp0s31f6: 0 0 0 0 0 0 0 0 0\n"
                    "tailscale0: 45 0 0 0 0 0 0 0 87\n"
                    "docker0: 100 0 0 0 0 0 0 0 200\n"
                    "br-easyconnect: 10 0 0 0 0 0 0 0 20\n"
                    "veth001: 123 0 0 0 0 0 0 0 456\n"
                    "br-unrelated: 123 0 0 0 0 0 0 0 456\n");
    assert(r.value("wifiState") == "已连接" && r.value("wifiTxSum") == 456);
    assert(r.value("lanState") == "未连接" && !r.contains("lanSpeed"));
    assert(r.value("tailscaleState") == "已启用" && !r.contains("tailscaleRx"));
    assert(r.value("tunState") == "未创建" && !r.contains("tunTxSum"));
    assert(r.value("dockerCount") == 2 && r.value("dockerActive") == 1);
    assert(r.value("dockerNames") == "br-easyconnect, docker0");
    assert(r.value("dockerRxSum") == 110 && r.value("dockerTxSum") == 220);
    assert(!r.contains("dockerRx"));

    links.insert("tun0", {8, true});
    links.insert("br-0123456789ab", {9, true});
    r = sample("tun0: 20 0 0 0 0 0 0 0 40\n"
               "docker0: 150 0 0 0 0 0 0 0 250\n"
               "br-0123456789ab: 90000 0 0 0 0 0 0 0 80000\n");
    assert(r.value("tunState") == "已启用" && !r.contains("tunRx"));
    assert(r.value("tunName") == "tun0");
    assert(r.value("dockerCount") == 2 && r.value("dockerActive") == 2);
    assert(r.value("dockerRxSum") == 90150 && r.value("dockerTxSum") == 80250);
    assert(r.value("dockerRx") == 50 && r.value("dockerTx") == 50);

    r = sample("tun0: 60 0 0 0 0 0 0 0 50\n"
               "docker0: 160 0 0 0 0 0 0 0 270\n"
               "br-0123456789ab: 90050 0 0 0 0 0 0 0 80060\n", 500000000);
    assert(r.value("tunRx") == 80 && r.value("tunTx") == 20);
    assert(r.value("dockerRx") == 120 && r.value("dockerTx") == 160);
    r = sample("docker0: 175 0 0 0 0 0 0 0 300\n");
    assert(r.value("tunState") == "未创建" && !r.contains("tunRx"));
    assert(r.value("dockerCount") == 1 && r.value("dockerTx") == 30);
    r = sample("tun0: 500 0 0 0 0 0 0 0 900\n");
    assert(!r.contains("tunRx") && !r.contains("dockerRxSum"));
    links["tun0"].index++;
    assert(!sample("tun0: 900 0 0 0 0 0 0 0 910\n").contains("tunRx"));
    assert(!sample("tun0: 10 0 0 0 0 0 0 0 20\n").contains("tunTx"));
    assert(!sample("tun0: 30 0 0 0 0 0 0 0 50\n", 3000000000LL).contains("tunRx"));
    assert(!sample("tun0: bad 0 0 0 0 0 0 0 10\n").contains("tunRxSum"));
}
