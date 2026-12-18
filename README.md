# KDE 系统监视器 · 性能页

本项目为 KDE Plasma 6 系统监视器提供中文性能监控页面，由 **Codex（GPT-6.3 Astra）** 完成。

**个人自用，未做过多通用适配。** 目标机型为 ThinkBook 21VG（Core Ultra X7 358H、Arc B390）。在其他设备上使用时，请先核对设备名称、传感器路径和功耗校正系数。

布局参考 Mission Center，左侧切换设备，中间看曲线，右侧查看实时读数和硬件信息。页面跟随 KDE 的深浅配色，额外的传感器由随页面加载的 Qt 6 插件采集。

![处理器页，按 P、E、LP-E 核心分色，下方显示整机功耗构成](docs/performance.png)

*预览图使用模拟读数。实际界面可在「总使用率」和「逻辑处理器」之间切换，下方图表可选平均频率、封装功耗或整机功耗。*

## 能看什么

- **处理器与功耗**　区分 P、E 和 LP-E 核心，显示每核频率、核心平均与最高温度，以及封装 PL1 / PL2。整机功耗按 CPU 核心、核显、封装其余和封装外分层。悬停可查看同一时刻的总量和各分量。
- **内存与核显**　把共享显存标在已用内存里。显卡页还可查看渲染和媒体频率、核显功耗及限频原因。
- **电池**　实时查看充放电功率与整机功耗，回看过去 24 小时的电量或功率。充电为正，放电为负。缺少记录时，电量用虚线连接，功率保留空白。
- **存储、散热和网络**　查看 NVMe 读写、响应时间、风扇转速及多路温度。Wi-Fi、有线、Tailscale、虚拟网卡和 Docker 网桥分别统计流量。

## 常用页面预览

[![处理器、内存、NVMe、显卡、无线网络和电池六个页面的合图](docs/overview.png)](docs/overview.png)

*从左到右、从上到下依次为处理器、内存、NVMe、显卡、无线网络和电池。点击合图可查看原图，图中的监控读数、网络信息和电池历史均为模拟数据。*

## 安装

验证环境为 Arch Linux、Plasma 6.8.4 和 Qt 6.12.1。

Arch Linux 构建依赖为 `gcc`、`pkgconf`、`qt6-base`、`qt6-declarative` 和提供 `drm/xe_drm.h` 的 `linux-api-headers`。运行需要 `plasma-systemmonitor`、`libksysguard` 和 `ksystemstats`，电池历史由 `upower` 提供。

先退出系统监视器。如已安装同名页面或组件，请先备份下面两个目标。以普通用户执行即可。

```bash
git clone https://github.com/hycx233/kde-performance.git
cd kde-performance
./build.sh

data="${XDG_DATA_HOME:-$HOME/.local/share}"
mkdir -p "$data/ksysguard/sensorfaces" "$data/plasma-systemmonitor"
cp -R share/ksysguard/sensorfaces/local.performance "$data/ksysguard/sensorfaces/"
install -m644 share/plasma-systemmonitor/performance.page "$data/plasma-systemmonitor/"
plasma-systemmonitor --page-id performance.page
```

更新时重新构建并复制上述两项。卸载时退出系统监视器，移走 `local.performance` 目录和 `performance.page` 文件即可。

## 读数与适配

- **图表刻度**　每个纵轴刻度都标注单位。网络收发和 NVMe 读写各自按最近一分钟的峰值调整量程和单位。悬停时按该点的速率换算，方便在大流量过后查看小流量。
- **整机功耗**在离电放电时取 BAT0 放电功率。其余情况下仅在 21VG 上按 PSys × 2 估算，结果不含电池充电功率。适配器识别功率来自 DPTF，两者都不能用来直接测量 USB-C 输入功率。
- **CPU 封装功耗**包含核显。插件读取 Intel RAPL 能量计数器并按时间差换算功率，本机以 PP1 估算核显功耗。若当前用户无法读取 `/sys/class/powercap` 下的 `energy_uj`，对应读数会留空。分量缺失或相减出现负数时，图表只画可用的总量。
- **共享显存**取 Xe 驱动报告的系统内存分配量，实际驻留量可能不同。需要能访问对应的 `/dev/dri/renderD*` 节点。
- **网络**按主机接口收发方向统计。虚拟网卡页自动识别一个 `tailscale0` 以外的 TUN 接口，优先显示运行中的接口。Docker 汇总 `docker0`、`br-easyconnect` 和常规的 `br-<12 位十六进制 ID>` 网桥。同一数据包可能经过多层接口，各页流量不能直接相加。

移植时先看 [Performance.qml](share/ksysguard/sensorfaces/local.performance/contents/ui/Performance.qml) 中的 `devices` 和 `sources`，再核对 [网卡名](network.h)、[CPU 拓扑](cpu.h)、[磁盘与显卡路径](details.h) 和 [电源采样](meter.cpp)。电池传感器 ID 由 BAT0 在运行时提供。

## 验证

构建后可在仓库根目录运行图表测试。第二条命令还会检查本机硬件，依赖上述 21VG 的 CPU 拓扑、可读的 RAPL、Xe 和已有的 UPower 历史记录。

```bash
QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qmltestrunner -input tests/tst_Stack.qml
CHECK_XE=1 bash tests/run.sh
```

## 参考项目

- [Mission Center](https://gitlab.com/mission-center-devs/mission-center) 提供了主要的布局参考，包括设备列表、逐核曲线和右侧详情栏。
- [System Monitor Setup](https://github.com/IamAndelib/system-monitor-setup) 展示了如何在 KDE 系统监视器中组织类似任务管理器的页面。
- [Breeze Libadwaita](https://github.com/vizenc/breeze-libadwaita) 是早期预览中协调 KDE 与 GNOME 配色的参考。
- [Nordic](https://github.com/EliverLara/Nordic) 是预览图使用的桌面主题。页面配色和图表描边在这个主题下做过调整，其他 KDE 主题也可使用。

页面运行在 [Plasma System Monitor](https://apps.kde.org/plasma-systemmonitor/) 中，通过 [libksysguard](https://github.com/KDE/libksysguard) 的 Sensor Face 接口接入 [KSystemStats](https://github.com/KDE/ksystemstats) 提供的传感器。

## 开源协议

本项目采用 [GNU 通用公共许可证第 3 版或任何后续版本](LICENSE)（`GPL-3.0-or-later`）。依赖和参考项目各自遵循其原有许可证。
