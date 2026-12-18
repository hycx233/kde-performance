import QtQuick
import QtQuick.Layouts

ColumnLayout {
    id: history
    required property color tint
    property int mode: 0
    property var charge
    property var rate
    property double stamp: 0
    readonly property var records: mode ? rate : charge
    readonly property real limit: {
        let max = 0
        for (const p of rate || []) max = Math.max(max,Math.abs(p[1]))
        return Math.max(10,Math.ceil(max/10)*10)
    }
    function update(kind, points, ok, currentCharge, sampleTime) {
        stamp = Date.now()
        const list = ok ? Array.from(points,p=>[p[0],p[1],p[2]]) : null
        // UPower may have no new charge entries for hours at the charge threshold.
        if (kind === "charge" && list?.length && Number.isFinite(currentCharge)
            && stamp-sampleTime < 2500 && sampleTime-list[list.length-1][0] > 900000)
            list.push([sampleTime,currentCharge,false])
        if (kind === "charge") charge = list
        else rate = list
    }
    spacing: 6
    RowLayout {
        Layout.fillWidth: true
        Type { text:"过去 24 小时"; font.pixelSize:14 }
        Modes {
            labels: ["电池电量","电池功率"]
            selected: history.mode
            onPicked: option => history.mode = option
        }
        Type {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignRight
            text: history.mode ? (width > 164 ? "充电为正，放电为负  ·  W" : "W") : "%"
            font.pixelSize: 13
            color: palette.windowText
        }
    }
    Item {
        Layout.fillHeight: true
        Layout.fillWidth: true
        Trace {
            anchors.fill: parent
            visible: points.length > 0
            points: history.records || []
            now: history.stamp
            axes: true
            span: 86400
            bridgeGaps: history.mode === 0
            unit: history.mode ? "W" : "%"
            digits: history.mode ? 2 : 0
            high: history.mode ? history.limit : 100
            low: history.mode ? -high : 0
            tint: history.tint
        }
        Type {
            anchors.centerIn: parent
            visible: !history.records || !history.records.length
            text: history.records === undefined ? "正在读取电池记录…" :
                  history.records === null ? "无法读取 UPower 电池记录" : "过去 24 小时没有记录"
        }
    }
}
