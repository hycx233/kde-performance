#include "../power.h"
#include <QtCore/QCoreApplication>
#include <QtCore/QTimer>
#include <QtQml/QQmlComponent>
#include <QtQml/QQmlContext>
#include <QtQml/QQmlEngine>
#include <cassert>
int main(int argc, char **argv) {
    using namespace Power;
    assert(watts(1000, 8001000, 1000000000, 1000000000) == 8.0);
    assert(watts(9990, 10, 10000, 1000000000) == 0.00002);
    assert(!watts(8000, 30, 10000, 1000000000));
    assert(!watts(0, 10, 100, 9000000000));
    assert(system(true, -12, 5, true) == 12);
    assert(system(false, -12, 5, true) == 10);
    assert(system(false, 74.9, 9, true) == 18);
    assert(!system(false, 74.9, {}, true));
    assert(!system(false, {}, 9, false));
    assert(historyValue(12.0, 2, true) == -12.0);
    assert(historyValue(74.9, 1, true) == 74.9);
    assert(!historyValue(0, 0, true));
    assert(historyValue(75, 2, false) == 75);
    assert(!historyValue(155, 1, false));
    qInstallMessageHandler([](QtMsgType,const QMessageLogContext &,const QString &message) { fprintf(stderr,"%s\n",qPrintable(message)); });
    QCoreApplication app(argc, argv);
    QQmlEngine engine;
    QQmlComponent c(&engine);
    engine.rootContext()->setContextProperty("requireGpu", qEnvironmentVariableIsSet("CHECK_XE"));
    c.setData(R"(
import QtQml
import "power" as Power
Power.Meter {
    id: meter
    property int count: 0
    property Timer readAgain: Timer {
        interval: 1100; running: true; repeat: true
        onTriggered: {
            let data = meter.sample()
            console.log("Xe shared bytes",data.gpuShared)
            if (requireGpu && !(data.gpuShared > 0)) { Qt.exit(7); return }
            console.log("RAPL",data.packagePower,data.coresPower,data.uncorePower,data.dramPower,
                        "system",data.systemPower,"BAT0",data.rate,"CPU",data.packageTemp,
                        "disk",data.diskBusy,"network",data.wifiState,data.lanState,data.tailscaleState,
                        data.tunState,data.dockerCount)
            for (const k of ["available","committed","readSum","gpuMax","designVolts","processes",
                             "threads","packageTemp","throttleCount","dockerCount","wifiRxSum"])
                if (!(k in data)) { console.error(k); Qt.exit(6); return }
            if (meter.count === 2 && data.systemPower>0 && data.packagePower>0 && data.rate!==undefined) Qt.exit(0)
        }
    }
    onHistoryReady: (kind, points, ok) => {
        if (!ok || points.length<1) Qt.exit(2)
        let min=Infinity, max=-Infinity
        for(let i=0;i<points.length;i++) {
            if(i && points[i-1][0]>points[i][0]) Qt.exit(3)
            min=Math.min(min,points[i][1])
            max=Math.max(max,points[i][1])
        }
        console.log(kind,points.length,min,max,JSON.stringify(points[0]))
        count++
    }
    Component.onCompleted: {
        const hw = hardware()
        console.log("CPU",hw.cores.map(c=>c.kind+" "+c.id).join(", "),hw.l1,hw.l2,hw.l3)
        if (hw.P!==4 || hw.E!==8 || hw["LP-E"]!==4 || hw.cores.length!==16
            || hw.l1!==1600 || hw.l2!==24576 || hw.l3!==18432) throw new Error("Unexpected CPU topology")
        refreshHistory()
    }
})", QUrl::fromLocalFile(QString::fromLocal8Bit(argv[1])+"/MeterSmoke.qml"));
    QObject::connect(&engine, &QQmlEngine::exit, &app, &QCoreApplication::exit);
    QScopedPointer<QObject> object(c.create());
    if (!object) {qWarning() << c.errors();return 1;}
    QTimer::singleShot(8000,&app,[]{QCoreApplication::exit(4);});
    return app.exec();
}
