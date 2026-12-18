pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import "power" as Power
import org.kde.ksysguard.sensors as Sensors

Rectangle {
    id: view
    color: palette.window
    // Keep each measurement recognizable across device rows, charts and legends.
    readonly property bool dark: palette.window.hslLightness < 0.5
    readonly property var accents: dark ? ({
        p:"#95b2ff", e:"#65d3ed", lp:"#7edba6",
        cpu:"#83b9f6", memory:"#a4c4f6", teal:"#76d1bd", gpu:"#ff9e86",
        network:"#dfa5da", battery:"#a1d98e", violet:"#c4a6ee", system:"#b0dbff"
    }) : ({
        p:"#3855b2", e:"#006f90", lp:"#147449",
        cpu:"#2765ae", memory:"#47669d", teal:"#157466", gpu:"#b4432d",
        network:"#973e80", battery:"#417329", violet:"#7642a6", system:"#205078"
    })
    property int selected: 0
    property bool perCore: true
    property int cpuChart: 0
    property int heatChart: 0
    property int gpuChart: 0
    readonly property bool onBatteryPage: selected === 5
    readonly property string batteryState: ({
        "Charging":"充电中","Discharging":"放电中","Full":"已充满","Not charging":"未充电"
    })[current.status] || "—"
    readonly property string powerHint: !("systemPower" in current) ? "整机功耗暂不可用"
        : current.fromBattery ? "来自内置电池的放电功率" : "根据 PSys × 2 估算，不含电池充电功率"
    readonly property string gpuPowerHint: "Intel RAPL 核显 GT 域（PP1），已计入 CPU 封装功耗"
    readonly property string sharedHint: "Xe 驱动统计的核显系统内存分配量，实际驻留量可能不同"
    readonly property var memoryBands: [
        {name:"共享显存", color:accents.gpu, hint:sharedHint+"。百分比按物理内存总量计算"},
        {name:"其他已用", color:accents.memory, hint:"已用内存减去共享显存分配量的估算值。百分比按物理内存总量计算"}
    ]
    function memoryPoint(t, vals) {
        // Keep the capacity with the percentage sample to show GiB at the cursor.
        const shared = 100*vals.gpuShared/vals.total
        const edges = vals.total>0 && shared>=0 && shared<=vals.mem && vals.mem<=100 ? [shared,vals.mem] : null
        return [t, vals.mem, false, edges, vals.total/1073741824]
    }
    readonly property var powerBands: [
        {name:"CPU 核心", color:accents.cpu, hint:"Intel RAPL 核心域（PP0）"},
        {name:"核显", color:accents.gpu, hint:gpuPowerHint},
        {name:"封装其余", color:accents.violet, hint:"CPU 封装功耗减去核心和核显功耗"},
        {name:"封装外", color:accents.teal, hint:"整机功耗减去 CPU 封装功耗，包含屏幕等其他用电和估算误差"}
    ]
    function powerStack(vals) {
        const cores = vals.coresPower, gt = vals.uncorePower
        const pkg = vals.packagePower, total = vals.systemPower
        // Battery and RAPL samples can cover different intervals. Keep only the total in that case.
        if (!(cores>=0 && gt>=0 && cores+gt<=pkg && pkg<=total)) return null
        return [cores, cores+gt, pkg, total]
    }
    Power.Meter {
        id: meter
        onHistoryReady: (kind,points,ok) => archive.update(kind,points,ok,view.current.charge,view.now)
    }
    readonly property var hw: meter.hardware()
    readonly property var kinds: ({
        "P":["性能核",accents.p], "E":["能效核",accents.e], "LP-E":["低功耗能效核",accents.lp]
    })
    onSelectedChanged: {
        readout.contentY = 0
        if (onBatteryPage) meter.refreshHistory()
    }
    readonly property bool narrow: width < 980
    readonly property bool details: width >= 905
    readonly property var devices: [
        ["处理器", "Intel® Core™ Ultra X7 358H", accents.cpu, "cpu", "freq"],
        ["内存", "物理内存", accents.memory, "mem", "swap"],
        ["NVMe", "UMIS UPJYJ1TBMNV1QWY", accents.teal, "read", "write"],
        ["显卡", "Panther Lake (Arc B390)", accents.gpu, "gpu", "gpuClock"],
        ["无线网络", "wlp0s20f3", accents.network, "wifiRx", "wifiTx", "wifi"],
        ["电池", "ATL L25N4PE3", accents.battery, "charge", "rate"],
        ["风扇", "系统风扇（固件）", accents.violet, "fan", "temp"],
        ["有线网络", "enp0s31f6", accents.network, "lanRx", "lanTx", "lan"],
        ["Tailscale", "tailscale0", accents.network, "tailscaleRx", "tailscaleTx", "tailscale"],
        ["虚拟网卡", "TUN", accents.network, "tunRx", "tunTx", "tun"],
        ["Docker", "网桥汇总", accents.network, "dockerRx", "dockerTx", "docker"]
    ]
    readonly property var device: devices[selected]
    readonly property string net: device[5] || ""
    readonly property string wifi: "network/wlp0s20f3/"
    readonly property string disk: "disk/nvme0n1/"
    readonly property var sources: {
        const s = {
            cpu:"cpu/all/usage", freq:"cpu/all/averageFrequency", temp:"cpu/all/averageTemperature",
            maxFreq:"cpu/all/maximumFrequency", maxTemp:"cpu/all/maximumTemperature",
            kernel:"cpu/all/system", user:"cpu/all/user", wait:"cpu/all/wait", uptime:"os/system/uptime",
            mem:"memory/physical/usedPercent", used:"memory/physical/used", cached:"memory/physical/cache",
            total:"memory/physical/total", free:"memory/physical/free", swap:"memory/swap/usedPercent",
            appMem:"memory/physical/application", buffer:"memory/physical/buffer", swapFree:"memory/swap/free",
            sockets:"cpu/all/cpuCount", swapUsed:"memory/swap/used", swapTotal:"memory/swap/total",
            read:disk+"read", write:disk+"write", nvmeSize:disk+"total",
            nvmeTemp:"lmsensors/nvme-pci-0100/temp1", nvme1:"lmsensors/nvme-pci-0100/temp2",
            nvme2:"lmsensors/nvme-pci-0100/temp3", wifiTemp:"lmsensors/iwlwifi_1-virtual-0/temp1",
            gpu:"gpu/gpu0/usage", gpuClock:"gpu/gpu0/coreFrequency", video:"gpu/gpu0/video",
            signalStrength:wifi+"signal", ssid:wifi+"network",
            volts:"lmsensors/BAT0-acpi-0/in0", fan:"lmsensors/thinkbook21vg-isa-0000/fan1"
        }
        if (hw.batterySensor) {
            s.charge = hw.batterySensor + "chargePercentage"
            s.energy = hw.batterySensor + "charge"
            s.capacity = hw.batterySensor + "capacity"
            s.design = hw.batterySensor + "design"
        }
        for (const cpu of hw.cores) {
            s["core"+cpu.id]="cpu/cpu"+cpu.id+"/usage"
            s["clock"+cpu.id]="cpu/cpu"+cpu.id+"/frequency"
        }
        return s
    }
    readonly property var keys: Object.keys(sources)
    // Each trace keeps its physical units and timestamps, even when another page is active.
    readonly property var metrics: {
        const defs = {
            cpu:["使用率","%",100], freq:["平均频率","GHz",5,1000], temp:["CPU 核心平均温度","°C",100],
            mem:["内存占用","%",100], swap:["交换空间占用","%",100],
            read:["读取速度","MiB/s",0,1048576], write:["写入速度","MiB/s",0,1048576],
            gpu:["显卡使用率","%",100], gpuClock:["核心频率","GHz",2.5,1000],
            gpuShared:["共享显存","GiB",0,1073741824], uncorePower:["核显功耗","W",0],
            charge:["剩余电量","%",100], rate:["充放电功率","W",0],
            fan:["风扇转速","转/分",0], packageTemp:["CPU 封装温度","°C",100],
            nvmeTemp:["NVMe 综合温度","°C",100], wifiTemp:["无线网卡温度","°C",100],
            packagePower:["CPU 封装功耗","W",0], systemPower:["整机功耗","W",0]
        }
        for (const d of devices) {
            if (d[5]) {
                defs[d[3]]=["接收速度","KiB/s",0,1024]
                defs[d[4]]=["发送速度","KiB/s",0,1024]
            }
        }
        return defs
    }
    readonly property var traceKeys: Object.keys(metrics).concat(keys.filter(k=>k.startsWith("core")))
    property var current: ({})
    property var history: ({})
    property double now: 0
    Instantiator {
        id: inputs
        model: view.keys
        delegate: Sensors.Sensor {
            required property string modelData
            sensorId: view.sources[modelData]
            updateRateLimit: 1000
        }
    }
    Timer {
        interval: 1000
        running: view.visible
        repeat: true
        onTriggered: {
            const t = Date.now()
            const vals=meter.sample()
            if (view.onBatteryPage) meter.refreshHistory()
            for (let i=0;i<inputs.count;i++) {
                const value=(inputs.objectAt(i) as Sensors.Sensor).value
                if (view.keys[i] === "ssid" && typeof value === "string") vals[view.keys[i]]=value
                else if (value !== undefined && value !== null && isFinite(value))
                    vals[view.keys[i]]=Number(value)
            }
            const traces = {}
            for (const key of view.traceKeys) {
                const metric=view.metrics[key]
                const plot=(view.history[key] || []).filter(pt => t-pt[0] <= 61000)
                if (key in vals) {
                    const pt = key==="mem" ? view.memoryPoint(t,vals) : [t,vals[key]/((metric && metric[3]) || 1)]
                    if (key === "systemPower") pt.push(false, view.powerStack(vals))
                    plot.push(pt)
                }
                traces[key]=plot
            }
            view.now=t
            view.current=vals
            view.history=traces
        }
    }
    function peak(key) {
        const fixed=metrics[key][2]
        if (fixed) return fixed
        let max=0
        for (const p of history[key] || []) max=Math.max(max,Math.abs(p[1]))
        if (key==="fan") return Math.max(1000,Math.ceil(max/1000)*1000)
        if (metrics[key][1]==="W") return Math.max(10,Math.ceil(max/10)*10)
        return Math.pow(2,Math.ceil(Math.log2(Math.max(1,max))))
    }
    function num(k,u="",d=0,scale=1) {
        return k in current ? (current[k]/scale).toFixed(d)+u : "—"
    }
    function watts(k) { return num(k," W",2) }
    function percent(k) { return num(k,"%") }
    function temp(k) { return num(k," °C") }
    function gib(k) { return num(k," GiB",1,1073741824) }
    function clock(k) { return num(k," GHz",2,1000) }
    function bytes(k) {
        if (!(k in current)) return "—"
        const level = Math.min(4,Math.floor(Math.log2(Math.max(1,current[k]))/10))
        return num(k," "+["B","KiB","MiB","GiB","TiB"][level],level ? 1 : 0,1024**level)
    }
    function speed(k) {
        if (!(k in current)) return "—"
        const n=current[k]
        return n>=1048576 ? num(k," MiB/s",1,1048576) : n>=1024 ? num(k," KiB/s",1,1024) : num(k," B/s")
    }
    function duration() {
        if (!("uptime" in current)) return "—"
        const s=Math.floor(current.uptime)
        return [Math.floor(s/3600),Math.floor(s/60)%60,s%60].map(n=>String(n).padStart(2,"0")).join(":")
    }
    function summary(i) {
        const prefix = devices[i][5]
        if (prefix) {
            const state = current[prefix+"State"]
            if (state !== "已连接" && state !== "已启用" && state !== "活跃") return state || "—"
            return "收 "+speed(prefix+"Rx")
        }
        switch(i) {
        case 0: return percent("cpu")+"  ·  "+temp("temp")
        case 1: return gib("used")+"  ·  "+percent("mem")
        case 2: return "读 "+speed("read")
        case 3: return percent("gpu")+"  ·  "+clock("gpuClock")
        case 5: return percent("charge")+"  ·  "+num("rate"," W",1)
        default: return num("fan"," 转/分")
        }
    }
    readonly property var stats: {
        if (net) {
            const rows = [
                ["接收",speed(net+"Rx")],["发送",speed(net+"Tx")],
                ["累计接收",bytes(net+"RxSum")],["累计发送",bytes(net+"TxSum")],
                ["接口状态",current[net+"State"] || "—"]
            ]
            if (net==="wifi") rows.push(["信号强度", current.wifiState==="已连接" ? percent("signalStrength") : "—"])
            if (net==="lan") rows.push(["链路速率",num("lanSpeed"," Mb/s")])
            if (net==="docker") rows.push(["活跃网桥",num("dockerActive")+" / "+num("dockerCount")])
            return rows
        }
        switch (selected) {
        case 0: return [
            ["使用率",percent("cpu")],["平均频率",clock("freq")],
            ["CPU 封装功耗",watts("packagePower")],["整机功耗",watts("systemPower")],
            ["核心平均温度",temp("temp")],["核心最高温度",temp("maxTemp")],
            ["进程",num("processes")],["线程",num("threads")],
            ["文件句柄",num("files")],["运行时间",duration()]
        ]
        case 1: return [
            ["使用中",gib("used")],["可用",gib("available")],["已提交",gib("committed")],["已缓存",gib("cached")],
            ["交换占用",gib("swapUsed")],["交换可用",gib("swapFree")]
        ]
        case 2: return [
            ["读取",speed("read")],["写入",speed("write")],["累计读取",bytes("readSum")],["累计写入",bytes("writeSum")],
            ["活动时间",num("diskBusy","%",1)],["平均响应时间",num("diskLatency"," ms",2)],
            ["综合温度",temp("nvmeTemp")],["容量",gib("nvmeSize")]
        ]
        case 3: return [
            ["使用率",percent("gpu")],["核心频率",clock("gpuClock")],
            ["视频引擎",percent("video")],["媒体频率",clock("mediaClock")],
            ["共享显存",num("gpuShared"," GiB",2,1073741824)],["核显功耗",watts("uncorePower")]
        ]
        case 5: return [
            ["剩余电量",percent("charge")],["剩余能量",num("energy"," Wh",1)],
            ["电池电压",num("volts"," V",2)],["电池功率",watts("rate")],
            ["状态",batteryState],["整机功耗",watts("systemPower")],
            ["健康度",current.design > 0 && "capacity" in current ? Math.round(100*current.capacity/current.design)+"%" : "—"],
            ["满充容量",num("capacity"," Wh",1)]
        ]
        default: return [
            ["风扇转速",num("fan"," 转/分")],["CPU 封装温度",temp("packageTemp")],
            ["核心平均温度",temp("temp")],["核心最高温度",temp("maxTemp")]
        ]
        }
    }
    function throttle(key) {
        if (!current[key]) return "—"
        if (current[key]==="none") return "无限频"
        return current[key].split(/[, ]+/).filter(Boolean).map(reason => ({
            "thermal":"温度", "vr_thermalert":"供电过热", "vr_tdc":"供电电流"
        })[reason] || reason.toUpperCase()).join(" / ")
    }
    readonly property var extra: {
        if (net) {
            if (net==="docker") {
                const names=(current.dockerNames || "").split(",").filter(n=>n.length)
                return [["统计范围","主机网桥接口"],...names.map((n,i)=>[i===0 ? "网桥" : "",n.trim()])]
            }
            const rows = [["接口",net==="tun" ? current.tunName || "—" : device[1]],
                          ["类型",net==="wifi" ? "Wi-Fi" : net==="lan" ? "以太网" : "TUN"]]
            if (net==="wifi") {
                if (current.wifiState==="已连接") rows.push(["SSID",current.ssid])
                rows.push(["网卡温度",temp("wifiTemp")])
            }
            if (current[net+"Mtu"]) rows.push(["MTU",num(net+"Mtu"," B")])
            for (const key of ["IPv4","IPv6","Mac"]) {
                const value=current[net+key]
                if (value) rows.push([key==="Mac" ? "MAC" : key,value])
            }
            return rows
        }
        switch(selected) {
        case 0: {
            const rows = [
                ["用户态 / 内核态",num("user","%",1)+" / "+num("kernel","%",1)],
                ["I/O 等待",num("wait","%",1)],["当前最高频率",clock("maxFreq")],
                ["核心域功耗",watts("coresPower")],["核显功耗",watts("uncorePower")],
                ["MMIO  PL1 / PL2",num("mmio1"," W")+" / "+num("mmio2"," W")],
                ["MSR  PL1 / PL2",num("msr1"," W")+" / "+num("msr2"," W")],
                ["插槽 / 逻辑处理器",num("sockets")+" / "+hw.cores.length]
            ]
            for (const kind of Object.keys(kinds)) {
                if (hw[kind]) rows.push([kind+" 基准频率",hw[kind+"Base"] ? hw[kind+"Base"].toFixed(2)+" GHz" : "—"])
            }
            for (let i=1;i<=3;i++) {
                const size = hw["l"+i]
                if (size) rows.push(["L"+i+" 缓存", Number((size/1024).toFixed(2))+" MiB"])
            }
            rows.push(["虚拟化",hw.virtualization],["调频驱动",hw.driver],["调频策略",current.governor],["能效偏好",current.preference])
            return rows
        }
        case 1: return [
            ["DRAM 功耗",watts("dramPower")],["物理内存",gib("total")],["内存占用",percent("mem")],["应用程序",gib("appMem")],
            ["空闲",gib("free")],["共享内存",bytes("shared")],["缓冲区",bytes("buffer")],
            ["提交上限",gib("commitLimit")],["交换空间",gib("swapTotal")],["交换占用率",percent("swap")]
        ]
        case 2: return [
            ["设备","nvme0n1"],["接口","NVMe"],["固件版本",current.diskFirmware],
            ["逻辑块大小",num("blockSize"," B")],["根文件系统",current.rootFs],
            ["温度传感器 1",temp("nvme1")],["温度传感器 2",temp("nvme2")]
        ]
        case 3: return [
            ["厂商","Intel"],["架构","Panther Lake"],["内核驱动",current.gpuDriver],
            ["PCI 地址",current.gpuPci],["核心频率上限",clock("gpuMax")],["媒体频率上限",clock("mediaMax")],
            ["渲染限频原因",throttle("gpuLimit")],["媒体限频原因",throttle("mediaLimit")]
        ]
        case 5: return [
            ["适配器识别功率",num("adapterRating"," W")],
            ["外接电源","acOnline" in current ? (current.acOnline ? "已接入" : "未接入") : "—"],
            ["充电模式",({"Long_Life":"养护模式","Standard":"标准充电","Fast":"快速充电"})[current.chargeMode] || current.chargeMode],
            ["充电循环次数",num("cycles")],["设计容量",num("design"," Wh",1)],
            ["设计最低电压",num("designVolts"," V",2)],["电池类型",current.batteryTech==="Li-ion" ? "锂离子" : current.batteryTech],
            ["电池型号","L25N4PE3"]
        ]
        default: return [
            ["NVMe 综合温度",temp("nvmeTemp")],["无线网卡温度",temp("wifiTemp")],
            ["封装热降频次数",num("throttleCount"," 次")],["热降频总时长",num("throttleTime"," ms")],
            ["转速来源","thinkbook21vg"],["核心温度来源","KDE · CPU"],["封装温度来源","coretemp"]
        ]
        }
    }

    Rectangle {
        id: rail
        width: view.narrow ? 192 : Math.min(285, Math.round(view.width*0.21))
        height: parent.height
        color: palette.base
        Type {
            anchors.horizontalCenter: parent.horizontalCenter
            height: 58; text: "设备"; font.pixelSize: 17; font.bold: true
        }
        ListView {
            anchors.fill: parent
            anchors.topMargin: 58
            anchors.leftMargin: 8
            anchors.rightMargin: 8
            anchors.bottomMargin: 6
            clip: true
            Controls.ScrollBar.vertical: Controls.ScrollBar {}
            currentIndex: view.selected
            model: view.devices
            delegate: Rectangle {
                id: deviceRow
                required property int index
                required property var modelData
                readonly property bool chosen: index===view.selected
                readonly property string key: modelData[3]
                width: ListView.view.width - (ListView.view.contentHeight>ListView.view.height ? 14 : 0)
                height: Math.max(70,Math.min(94,Math.floor((rail.height-64)/view.devices.length)))
                radius: 7
                color: chosen ? Qt.alpha(palette.highlight,view.dark ? 1 : 0.32)
                       : over.hovered ? Qt.alpha(palette.highlight,view.dark ? 0.48 : 0.14) : "transparent"
                HoverHandler { id: over; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: view.selected=deviceRow.index }
                Trace {
                    id: spark
                    anchors.left: parent.left; anchors.leftMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    height: Math.min(62,parent.height-22)
                    width: Math.min(80, Math.floor(parent.width*0.30))
                    points: view.history[deviceRow.key] || []
                    now: view.now
                    high: view.peak(deviceRow.key)
                    compact: true
                    tint: deviceRow.modelData[2]
                }
                Column {
                    palette.windowText: deviceRow.chosen && view.dark ? rail.palette.highlightedText : rail.palette.text
                    anchors.left: spark.right; anchors.leftMargin: 11
                    anchors.right: parent.right; anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: deviceRow.height < 78 ? 1 : 3
                    Type {
                        width: parent.width; text: deviceRow.modelData[0]
                        font.pixelSize: 16; font.weight: deviceRow.chosen ? Font.Bold : Font.Medium
                    }
                    Type {
                        width: parent.width
                        text: deviceRow.index===1 ? view.gib("total") : deviceRow.modelData[1]
                        font.pixelSize: 12; color: palette.windowText
                    }
                    Type { width: parent.width; text: view.summary(deviceRow.index); font.pixelSize: 13 }
                }
            }
        }
    }

    Item {
        anchors.fill: parent
        anchors.leftMargin: rail.width+18
        anchors.rightMargin: view.details ? 5 : 18
        anchors.topMargin: 16
        anchors.bottomMargin: 14
        Type { id: heading; text:view.device[0]; font.pixelSize:30; font.bold:true }
        Type {
            anchors { left:heading.right; leftMargin:12; right:charts.right; verticalCenter:heading.verticalCenter }
            horizontalAlignment: Text.AlignRight
            text: view.selected === 1 ? view.gib("total") : view.device[1]
            font.pixelSize: view.narrow ? 17 : 21
            font.weight: Font.DemiBold
        }
        Flickable {
            id: readout
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            contentWidth: width
            contentHeight: detailList.y + detailList.height + 4
            Controls.ScrollBar.vertical: Controls.ScrollBar { anchors.right: parent.right }
            anchors {top:heading.bottom; topMargin: 26; bottom:parent.bottom; right:parent.right }
            visible: view.details
            width: visible ? Math.min(260,Math.max(220,view.width*0.182)) : 0
            Grid {
                id: statsGrid
                width:Math.max(0,readout.width-20)
                columns:2
                columnSpacing: 8
                rowSpacing: readout.height < 520 ? 8 : 14
                Repeater {
                    model: view.stats.length
                    delegate: Column {
                        id: statCell
                        required property int index
                        width: (statsGrid.width-8)/2
                        spacing: 5
                        HoverHandler { id: statHover }
                        Controls.ToolTip.visible: statHover.hovered && Controls.ToolTip.text.length>0
                        Controls.ToolTip.text: {
                            const key = view.stats[index]?.[0]
                            if (key==="共享显存") return view.sharedHint
                            if (key==="核心平均温度") return "KDE 采集的各 CPU 核心温度平均值"
                            if (key==="核心最高温度") return "当前最热的 CPU 核心"
                            if (key==="CPU 封装温度") return "Intel coretemp · Package id 0"
                            if (key==="文件句柄") return "系统分配的文件句柄数"
                            if (key==="平均响应时间") return "本次采样区间完成的读写请求平均耗时"
                            if (key==="整机功耗") return view.powerHint
                            if (key==="CPU 封装功耗") return "Intel RAPL 封装功耗，包含 CPU 核心、核显和封装内其他部分"
                            if (key==="核显功耗") return view.gpuPowerHint
                            return ""
                        }
                        Type {
                            width:parent.width
                            text:view.stats[statCell.index]?.[0] || ""
                            color:palette.windowText
                            font.pixelSize: 14
                        }
                        Type {
                            width:parent.width
                            text:view.stats[statCell.index]?.[1] || "—"; font.pixelSize: 20; font.weight:Font.DemiBold
                            fontSizeMode:Text.HorizontalFit; minimumPixelSize:13
                        }
                    }
                }
            }
            Column {
                id: detailList
                anchors {top:statsGrid.bottom;topMargin:20}
                width:statsGrid.width
                spacing: readout.height < 790 ? 5 : 9
                Rectangle {width:parent.width;height:1;color:Qt.alpha(palette.windowText,0.18)}
                Repeater {
                    model:view.extra.length
                    delegate: Item {
                        id: detailRow
                        required property int index
                        width:detailList.width
                        height:Math.max(19,detailValue.implicitHeight)
                        HoverHandler { id: detailHover }
                        Controls.ToolTip.visible: detailHover.hovered && Controls.ToolTip.text.length>0
                        Controls.ToolTip.text: {
                            if (detailKey.text.endsWith("PL1 / PL2")) return "CPU 封装长时 / 短时功率限制。两组寄存器可能不同，以负载实测为准"
                            if (detailKey.text==="适配器识别功率") return "固件报告的适配器额定功率，实时输入功率未知"
                            if (detailKey.text==="封装热降频次数") return "开机以来 CPU 封装的累计热降频事件"
                            if (detailKey.text==="提交上限") return "内核的 CommitLimit，允许内存超额分配时已提交量可高于该值"
                            if (detailKey.text==="核显功耗") return view.gpuPowerHint
                            if (detailKey.text==="统计范围") return "对当前 Docker 网桥的主机侧计数求和，不含 veth 和 host 网络"
                            return ""
                        }
                        Type {
                            id: detailKey
                            text:view.extra[detailRow.index]?.[0] || ""
                            color:Qt.alpha(palette.windowText,0.92);font.pixelSize:13
                        }
                        Type {
                            id: detailValue
                            text:view.extra[detailRow.index]?.[1] || "—"
                            anchors { left:detailKey.right; leftMargin:6; right:parent.right }
                            horizontalAlignment:Text.AlignRight
                            wrapMode:Text.Wrap
                            textFormat:Text.PlainText
                            font.pixelSize:13
                            elide: Text.ElideNone
                        }
                    }
                }
            }
        }
        ColumnLayout {
            id: charts
            anchors {top:heading.bottom; topMargin:9; bottom:parent.bottom; left:parent.left;right:readout.left; rightMargin:view.details ? 22 : 0}
            spacing: 10
            Repeater {
                model: 2
                delegate: ColumnLayout {
                    id: section
                    required property int index
                    readonly property string key: {
                        if (view.selected===3 && index===1) return ["gpuClock","gpuShared","uncorePower"][view.gpuChart]
                        if (view.selected===6 && index===1) return ["temp","packageTemp","nvmeTemp","wifiTemp"][view.heatChart]
                        if (view.onBatteryPage) return index===0 ? "rate" : "systemPower"
                        if (view.selected===0 && index===1) return ["freq","packagePower","systemPower"][view.cpuChart]
                        return view.device[3+index]
                    }
                    readonly property var def: view.metrics[key]
                    readonly property bool cores: key==="cpu" && view.perCore
                    readonly property var stackPoint: trace.bands.length ? (trace.hoveredPoint ||
                        (key in view.current ? trace.points[trace.points.length-1] : null)) : null
                    Layout.fillHeight:true; Layout.fillWidth:true
                    Layout.preferredHeight:cores ? 17 : 10
                    spacing: 6
                    RowLayout {
                        Layout.fillWidth:true
                        Layout.preferredHeight:30
                        Type {
                            Layout.fillWidth:true
                            text: section.def[0] + (section.def[1] === "%" ? "" : "（" + section.def[1] + "）")
                                  + (width < 210 ? "" : " · 最近 1 分钟")
                            font.pixelSize:14
                        }
                        Row {
                            visible: section.cores && section.width > 458
                            spacing: section.width < 600 ? 9 : 16
                            Repeater {
                                model: Object.keys(view.kinds)
                                delegate: Type {
                                    required property string modelData
                                    visible: !!view.hw[modelData]
                                    color: view.kinds[modelData][1]
                                    text: (section.width > 595 ? view.kinds[modelData][0] : modelData) + " × " + view.hw[modelData]
                                    font.pixelSize: 13
                                    font.weight: Font.DemiBold
                                }
                            }
                        }
                        Item { visible:section.cores && section.width > 458; Layout.preferredWidth: 10 }
                        Modes {
                            visible: section.key === "cpu"
                            labels: ["总使用率","逻辑处理器"]
                            selected: view.perCore ? 1 : 0
                            onPicked: option => view.perCore = option === 1
                        }
                        Modes {
                            visible: view.selected===0 && section.index===1
                            labels: ["平均频率","封装功耗","整机功耗"]
                            selected: view.cpuChart
                            onPicked: option => view.cpuChart = option
                        }
                        Modes {
                            visible: view.selected===3 && section.index===1
                            labels: ["核心频率","共享显存","核显功耗"]
                            selected:view.gpuChart
                            onPicked: option => view.gpuChart=option
                        }
                        Modes {
                            visible: view.selected===6 && section.index===1
                            labels: ["核心平均","CPU 封装","NVMe","无线网卡"]
                            Layout.preferredWidth: Math.min(326,section.width * 0.57)
                            selected:view.heatChart
                            onPicked: option => view.heatChart=option
                        }
                        Type {
                            visible:section.key!=="cpu"
                            text: {
                                if (section.stackPoint) return trace.valueText(section.stackPoint,section.stackPoint[1])
                                if (!(section.key in view.current)) return "—"
                                if (section.def[1]==="W") return view.watts(section.key)
                                const data = view.history[section.key]
                                if (!data || !data.length) return "—"
                                return Number(data[data.length-1][1].toFixed(2)).toString()+(section.def[1]==="%" ? "%" : " "+section.def[1])
                            }
                        }
                    }
                    Row {
                        visible: trace.bands.length > 0
                        Layout.fillWidth: true
                        Repeater {
                            model: trace.bands
                            delegate: Type {
                                required property int index
                                required property var modelData
                                readonly property bool small: section.width < 550
                                width: parent.width / trace.bands.length
                                color: modelData.color
                                font.pixelSize: small ? 12 : 13
                                font.weight: Font.DemiBold
                                fontSizeMode: Text.HorizontalFit
                                minimumPixelSize: 10
                                text: modelData.name + "  " + trace.bandText(section.stackPoint,index,small)
                                HoverHandler { id: bandHover }
                                Controls.ToolTip.visible: bandHover.hovered
                                Controls.ToolTip.text: modelData.hint
                            }
                        }
                    }
                    Grid {
                        id: grid
                        columns:4; rows:Math.ceil(view.hw.cores.length/4); spacing:7
                        visible: section.cores
                        Layout.fillWidth:true; Layout.fillHeight:true
                        Layout.minimumHeight:0; Layout.minimumWidth:0
                        Layout.preferredHeight:1; Layout.preferredWidth:1
                        Repeater {
                            model: section.cores ? view.hw.cores : []
                            delegate: Trace {
                                id: tile
                                required property var modelData
                                readonly property int cpuId: modelData.id
                                readonly property string kind: modelData.kind
                                width:(grid.width-3*grid.spacing)/4
                                height:(grid.height-(grid.rows-1)*grid.spacing)/grid.rows
                                points: view.history["core"+cpuId] || []
                                now:view.now; high:100
                                tint:view.kinds[kind]?.[1] || view.device[2]
                                Type {
                                    visible: !tile.showingPoint
                                    x:8; y:4
                                    text: "CPU "+tile.cpuId+(tile.kind ? "  ·  "+tile.kind : "")
                                    font.pixelSize:tile.width>155 ? 13 : 11
                                    font.weight:Font.DemiBold
                                    color:tile.tint
                                    style: Text.Outline
                                    styleColor: tile.surface
                                }
                                Type {
                                    visible: !tile.showingPoint && tile.width>155
                                    anchors {right:parent.right;rightMargin:8;top:parent.top;topMargin:5}
                                    text:view.clock("clock"+tile.cpuId)
                                    font.pixelSize:12
                                    color:palette.windowText
                                    style: Text.Outline
                                    styleColor: tile.surface
                                }
                            }
                        }
                    }
                    Trace {
                        id: trace
                        visible: !section.cores
                        Layout.fillWidth:true; Layout.fillHeight:true
                        Layout.minimumHeight:0; Layout.minimumWidth:0
                        Layout.preferredHeight:1; Layout.preferredWidth:1
                        axes:true
                        bands:section.key==="systemPower" ? view.powerBands : section.key==="mem" ? view.memoryBands : []
                        tint:section.key==="systemPower" ? view.accents.system : view.device[2]
                        now:view.now
                        high:view.peak(section.key)
                        low:section.key==="rate" ? -high : 0
                        unit:section.def[1]
                        digits:unit==="GHz"||unit==="GiB"||unit==="W" ? 2 : unit==="转/分" ? 0 : 1
                        points:view.history[section.key]||[]
                    }
                }
            }
            BatteryHistory {
                id: archive
                tint: view.accents.battery
                visible: view.onBatteryPage
                Layout.fillWidth:true
                Layout.fillHeight:true
                Layout.preferredHeight:11
                Layout.minimumHeight:0
            }
        }
    }
}
