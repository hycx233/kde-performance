pragma ComponentBehavior: Bound
import QtQuick
import "ByteRate.js" as ByteRate

Item {
    id: plot
    required property var points
    required property color tint
    required property real high
    property real low: 0
    property bool axes: false
    property bool compact: false
    property string unit: "%"
    readonly property int rateLevel: unit === "B/s" ? ByteRate.level(high) : 0
    readonly property string tickSuffix: unit === "%" ? "%" : " " + (unit === "B/s" ? ByteRate.units[rateLevel] : unit)
    property int span: 60
    readonly property bool daily: span === 86400
    property bool bridgeGaps: false
    readonly property bool showingPoint: frame.nearest !== null
    readonly property var hoveredPoint: frame.nearest
    property var bands: []
    property double now: 0
    property int digits: 1
    readonly property int ticks: height < 205 ? 2 : 4
    readonly property bool wide: width >= 470
    readonly property real delta: Math.max(high - low, 0.001)
    readonly property color surface: Qt.tint(palette.window,Qt.alpha(palette.base,0.55))
    readonly property color gridColor: Qt.alpha(palette.windowText,0.075)
    function label(v) {
        return Number((v / 1024 ** rateLevel).toFixed(2)).toString() + tickSuffix
    }
    function valueText(point, value, small=false) {
        if (unit === "B/s") return ByteRate.format(value)
        if (point[4] > 0)
            return (point[4]*value/100).toFixed(small ? 1 : 2)+" GiB · "+value.toFixed(1)+"%"
        return value.toFixed(small ? 1 : digits) + tickSuffix
    }
    function bandText(point, index, small=false) {
        const edges = point?.[3]
        if (!edges || index>=edges.length) return "—"
        return valueText(point, edges[index] - (index ? edges[index-1] : 0), small)
    }
    Repeater {
        model: plot.axes ? (plot.wide ? 5 : 3) : 0
        delegate: Type {
            required property int index
            readonly property real pos: index / (plot.wide ? 4 : 2)
            x: frame.x + (frame.width - width) * pos
            y: frame.y + frame.height + 5
            text: pos === 1 ? "现在" : !plot.daily ? Math.round(plot.span * (1-pos)) + " 秒前"
                  : pos === 0 ? "24 小时前"
                  : Qt.formatTime(new Date(plot.now - plot.span * 1000 * (1-pos)),"hh:mm")
            color: Qt.alpha(palette.windowText,0.84)
            font.pixelSize: 12
        }
    }

    Item {
        id: frame
        anchors.fill: parent
        anchors.bottomMargin: plot.axes ? 24 : 0
        readonly property int rounding: plot.compact ? 5 : 6
        function px(t) { return (1 - (plot.now-t)/(1000*plot.span))*width }
        function py(v) { return Math.min(height-1, Math.max(1,(plot.high - v) * height / plot.delta)) }
        Canvas {
            id: canvas
            anchors.fill: parent
            function bridge(c, a, b) {
                const x = frame.px(a[0]), y = frame.py(a[1])
                const dx = frame.px(b[0])-x, dy = frame.py(b[1])-y
                const length = Math.hypot(dx, dy)
                c.save()
                c.globalAlpha = 0.72
                c.beginPath()
                for (let d=0; d<length; d+=9) {
                    const end = Math.min(d+5, length)
                    c.moveTo(x+dx*d/length, y+dy*d/length)
                    c.lineTo(x+dx*end/length, y+dy*end/length)
                }
                c.stroke()
                c.restore()
            }
            function stack(c, series, start, end) {
                // Each point carries cumulative upper edges, or no breakdown for this sample.
                c.save()
                c.lineWidth = 1.1
                let i = start
                while (i<end) {
                    if (!series[i][3]) { i++; continue }
                    const first = i
                    while (i<end && series[i][3]) i++
                    if (i-first<2) continue
                    for (let k=0; k<plot.bands.length; k++) {
                        const color = plot.bands[k].color
                        c.beginPath()
                        c.moveTo(frame.px(series[first][0]),frame.py(series[first][3][k]))
                        for (let j=first+1; j<i; j++)
                            c.lineTo(frame.px(series[j][0]),frame.py(series[j][3][k]))
                        if (k+1<plot.bands.length) {
                            c.strokeStyle = color
                            c.stroke()
                        }
                        for (let j=i-1; j>=first; j--)
                            c.lineTo(frame.px(series[j][0]),k ? frame.py(series[j][3][k-1]) : height)
                        c.closePath()
                        c.fillStyle = color
                        c.globalAlpha = 0.43
                        c.fill()
                        c.globalAlpha = 1
                    }
                }
                c.restore()
            }
            onPaint: {
                const c = getContext("2d")
                c.reset()
                c.beginPath()
                c.roundedRect(0, 0, width, height, frame.rounding, frame.rounding)
                c.clip()
                const col = plot.tint
                if (!plot.compact) {
                    c.fillStyle = plot.surface
                    c.fillRect(0,0,width,height)
                    c.strokeStyle = plot.gridColor
                    c.lineWidth = 1
                    c.beginPath()
                    const divisions = plot.axes ? (plot.wide ? 12 : 6) : 6
                    for (let j=1; j<divisions; j++) {
                        const x = Math.floor(j * width / divisions)+0.5
                        c.moveTo(x,0)
                        c.lineTo(x,height)
                    }
                    for (let k=1; k<plot.ticks; k++) {
                        const y = Math.floor(k * height / plot.ticks)+0.5
                        c.moveTo(0,y)
                        c.lineTo(width,y)
                    }
                    c.stroke()
                    if (plot.low < 0 && plot.high > 0) {
                        // Keep the zero reference distinct from recorded 0 W during gaps.
                        c.strokeStyle = plot.daily ? Qt.alpha(plot.palette.windowText,0.32) : Qt.alpha(col,0.78)
                        c.beginPath()
                        c.moveTo(0,frame.py(0))
                        c.lineTo(width,frame.py(0))
                        c.stroke()
                    }
                }
                const series = plot.points
                const base = plot.low < 0 ? frame.py(0) : height
                c.lineWidth = plot.compact ? 1.2 : 1.45
                c.strokeStyle = col
                c.fillStyle = Qt.alpha(col,plot.compact ? 0.24 : 0.27)
                c.lineJoin = "round"
                let i=0
                while (i<series.length) {
                    const start=i
                    const x0 = frame.px(series[i][0])
                    if (plot.bridgeGaps && start>0) bridge(c, series[start-1], series[start])
                    i++
                    while (i<series.length && !series[i-1][2]
                           && series[i][0] - series[i-1][0] <= (plot.daily ? 900000 : 2500)) i++
                    if (i-start===1) {
                        c.beginPath()
                        c.arc(x0,frame.py(series[start][1]),1.3,0,2*Math.PI)
                        c.stroke()
                        continue
                    }
                    if (plot.bands.length) stack(c,series,start,i)
                    c.beginPath()
                    c.moveTo(x0,frame.py(series[start][1]))
                    for (let j=start+1; j<i; j++)
                        c.lineTo(frame.px(series[j][0]),frame.py(series[j][1]))
                    c.stroke()
                    if (plot.bands.length) continue
                    c.lineTo(frame.px(series[i-1][0]),base)
                    c.lineTo(x0,base)
                    c.closePath()
                    c.fill()
                }
            }
        }
        Rectangle {
            anchors.fill: parent
            color: "transparent"
            border.width: 1
            border.color: Qt.alpha(plot.tint,0.44)
            radius: frame.rounding
        }
        Item {
            id: tickLabels
            implicitWidth: childrenRect.width
            x: 9
            Repeater {
                model: plot.axes ? plot.ticks + 1 : 0
                delegate: Type {
                    required property int index
                    readonly property real tickY: frame.height * index / plot.ticks
                    y: Math.round(Math.max(4, Math.min(frame.height - height - 4, tickY - height/2)))
                    text: plot.label(plot.high - plot.delta * index / plot.ticks)
                    font.pixelSize: 12
                    color: palette.windowText
                    style: Text.Outline
                    styleColor: Qt.alpha(plot.surface,0.88)
                    readonly property bool coversPoint: frame.nearest !== null
                        && frame.px(frame.nearest[0]) < tickLabels.x + width + 6
                        && Math.abs(frame.py(frame.nearest[1]) - y - height/2) < height/2 + 5
                    visible: !coversPoint && frame.height >= 2*height + 10
                             && (index === 0 || index === plot.ticks || frame.height >= 3*height + 14)
                }
            }
        }
        HoverHandler {
            id: mouse
            enabled: !plot.compact
            cursorShape: Qt.CrossCursor
        }
        readonly property var nearest: {
            if (!mouse.hovered || !plot.points.length) return null
            const target = plot.now - (1 - mouse.point.position.x / width) * 1000 * plot.span
            let closest = null
            let gap = plot.daily ? Math.min(300000, 5*plot.span*1000/width) : 1250
            for (const p of plot.points) {
                const d = Math.abs(p[0] - target)
                if (d < gap) { gap = d; closest = p }
            }
            return closest
        }
        Item {
            id: crosshair
            visible: frame.nearest !== null
            anchors.fill: parent
            readonly property var edges: plot.bands.length ? frame.nearest?.[3] : null
            readonly property real cx: frame.nearest ? frame.px(frame.nearest[0]) : 0
            readonly property real cy: frame.nearest ? frame.py(frame.nearest[1]) : 0
            Rectangle { x: parent.cx; height: parent.height; width: 1; color: Qt.alpha(palette.windowText,0.65) }
            Rectangle { y: parent.cy; height: 1; width: parent.width; color: Qt.alpha(palette.windowText,0.35) }
            Repeater {
                model: crosshair.edges ? plot.bands.length-1 : 0
                delegate: Rectangle {
                    required property int index
                    x: crosshair.cx - 3
                    y: frame.py(crosshair.edges[index]) - 3
                    width: 6; height: 6; radius: 3
                    color: plot.bands[index].color
                    border.color: plot.surface
                }
            }
            Rectangle {
                x: parent.cx - 4; y: parent.cy-4
                width: 8; height: 8; radius: 4
                color: plot.tint; border.width: 1; border.color: palette.windowText
            }
            Rectangle {
                id: hoverBox
                readonly property bool shortPlot: frame.height < 116 && plot.bands.length === 4
                readonly property bool memory: !!crosshair.edges && frame.nearest[4]>0
                readonly property real leftLimit: plot.axes ? tickLabels.x + tickLabels.width + 6 : 3
                x: Math.max(3, crosshair.cx+width+14 > frame.width ? crosshair.cx-width-10
                            : Math.max(leftLimit, crosshair.cx+10))
                y: height+12 > frame.height ? (frame.height-height)/2
                   : crosshair.cy > frame.height/2 ? 6 : frame.height - height - 6
                width: content.width+18
                height: content.height+(shortPlot ? 6 : 12)
                color: Qt.alpha(palette.base,0.98); border.color: Qt.alpha(palette.text,0.26); radius: 7
                palette.windowText: plot.palette.text
                Column {
                    id: content
                    anchors.centerIn: parent
                    spacing: hoverBox.shortPlot ? 0 : 4
                    Item {
                        width: Math.max(stamp.width+14+sumText.width,parts.width)
                        height: stamp.height
                        Type {
                            id: stamp
                            font.pixelSize: plot.axes && !hoverBox.shortPlot ? 13 : 11
                            text: frame.nearest ? Qt.formatTime(new Date(frame.nearest[0]),"hh:mm:ss") : ""
                        }
                        Type {
                            id: sumText
                            anchors.right: parent.right
                            font.pixelSize: stamp.font.pixelSize
                            font.weight: crosshair.edges ? Font.DemiBold : Font.Normal
                            text: frame.nearest ? (crosshair.edges ? "合计  " : "")+plot.valueText(frame.nearest,frame.nearest[1]) : ""
                        }
                    }
                    Grid {
                        id: parts
                        columns: hoverBox.shortPlot ? 2 : 1
                        columnSpacing: 12
                        rowSpacing: hoverBox.shortPlot ? 0 : 2
                        Repeater {
                            model: crosshair.edges ? plot.bands : []
                            delegate: Item {
                                required property int index
                                required property var modelData
                                width: hoverBox.memory ? 214 : hoverBox.shortPlot ? 100 : 158
                                height: partName.height
                                Type {
                                    id: partName
                                    text: parent.modelData.name
                                    color: parent.modelData.color
                                    font.pixelSize: hoverBox.shortPlot ? 11 : 12
                                    font.weight: Font.DemiBold
                                }
                                Type {
                                    anchors.right: parent.right
                                    text: plot.bandText(frame.nearest,parent.index)
                                    font.pixelSize: partName.font.pixelSize
                                }
                            }
                        }
                    }
                    Type {
                        visible: hoverBox.memory && frame.nearest[1]>0
                        font.pixelSize: 12
                        color: palette.windowText
                        text: visible ? "共享显存占已用内存  "+(100*crosshair.edges[0]/frame.nearest[1]).toFixed(1)+"%" : ""
                    }
                }
            }
        }
    }
    onPointsChanged: canvas.requestPaint()
    onSurfaceChanged: canvas.requestPaint()
    onGridColorChanged: canvas.requestPaint()
    onBandsChanged: canvas.requestPaint()
    onBridgeGapsChanged: canvas.requestPaint()
    onVisibleChanged: if (visible) canvas.requestPaint()
    onTintChanged: canvas.requestPaint()
    onHighChanged: canvas.requestPaint()
    onLowChanged: canvas.requestPaint()
}
