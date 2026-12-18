import QtQuick
import QtTest
import "../share/ksysguard/sensorfaces/local.performance/contents/ui" as Ui

TestCase {
    name: "StackAndHistory"
    Ui.Performance { id: perf; visible:false; width:1200; height:800 }
    Ui.BatteryHistory { id: archive; tint:perf.accents.battery; visible:false; width:670; height:200 }
    Ui.Trace { id: trace; visible:false; points:[]; high:100; tint:"blue"; unit:"W"; digits:2 }
    Ui.Trace { id: io; visible:false; points:perf.history.read || []; high:perf.peak("read"); tint:"teal"; unit:perf.metrics.read[1] }
    function test_tickUnits() {
        for (const [unit,value,expected] of [
            ["%",75,"75%"], ["GHz",1.25,"1.25 GHz"], ["GiB",2.5,"2.5 GiB"],
            ["°C",50,"50 °C"], ["转/分",2000,"2000 转/分"],
            ["W",-40,"-40 W"], ["W",0,"0 W"], ["W",20,"20 W"]
        ]) {
            trace.unit=unit
            compare(trace.label(value),expected)
        }
    }
    function test_throughput() {
        const kib=1024, mib=kib*kib, gib=mib*kib
        const slow=[1,768]
        for (const [peak,unit,top,quarter,text] of [
            [0,"B/s","4","1","0 B/s"],
            [768,"B/s","800","200","768 B/s"],
            [kib,"KiB/s","1","0.25","1.00 KiB/s"],
            [41*kib,"KiB/s","50","12.5","41.0 KiB/s"],
            [950*kib,"MiB/s","1","0.25","950.0 KiB/s"],
            [mib-1,"MiB/s","1","0.25","1.00 MiB/s"],
            [12*mib,"MiB/s","12","3","12.0 MiB/s"],
            [3.25*gib,"GiB/s","4","1","3.25 GiB/s"],
            [2*kib,"KiB/s","2","0.5","2.00 KiB/s"]
        ]) {
            const point=[2,peak]
            perf.history={read:[point]}
            perf.current={read:peak}
            verify(io.high>=peak)
            compare(io.label(io.high),top+" "+unit)
            compare(io.label(io.high/4),quarter+" "+unit)
            compare(io.label(0),"0 "+unit)
            compare(io.valueText(point,peak),text)
            compare(perf.speed("read"),text)
        }
        perf.history={read:[[0,2*gib],slow],write:[slow],wifiRx:[[1,63*mib]],wifiTx:[slow]}
        compare(io.label(io.high),"2 GiB/s")
        compare(io.valueText(slow,slow[1]),"768 B/s")
        compare(perf.peak("write"),800)
        compare(perf.peak("wifiRx"),80*mib)
        compare(perf.peak("wifiTx"),800)
        for (const device of perf.devices) {
            if (device[3]!=="read" && !device[5]) continue
            for (const key of [device[3],device[4]]) {
                compare(perf.metrics[key].slice(1),["B/s",0])
            }
        }
        perf.history={read:[slow]}
        compare(io.label(io.high),"800 B/s")
        compare(io.high,800)
        perf.history={}
        perf.current={}
        compare(perf.speed("read"),"—")
    }
    function test_components() {
        const data = {coresPower:12,uncorePower:6,packagePower:22,systemPower:35,dramPower:3}
        compare(perf.powerStack(data),[12,18,22,35])
        const point = [1,35,false,perf.powerStack(data)]
        compare([0,1,2,3].map(i=>trace.bandText(point,i)),["12.00 W","6.00 W","4.00 W","13.00 W"])
        data.uncorePower=0
        compare(perf.powerStack(data),[12,12,22,35])
        data.systemPower=20
        compare(perf.powerStack(data),null)
        data.packagePower=11
        compare(perf.powerStack(data),null)
        data.packagePower=16
        delete data.uncorePower
        compare(perf.powerStack(data),null)
    }
    function test_memory() {
        const gib = 1073741824
        const data = {total:32*gib,mem:62.5,gpuShared:4*gib}
        const point = perf.memoryPoint(10,data)
        compare(point,[10,62.5,false,[12.5,62.5],32])
        compare(trace.bandText(point,0),"4.00 GiB · 12.5%")
        compare(trace.bandText(point,1),"16.00 GiB · 50.0%")
        compare(trace.valueText(point,point[1]),"20.00 GiB · 62.5%")
        data.gpuShared=0
        compare(perf.memoryPoint(11,data)[3],[0,62.5])
        data.gpuShared=21*gib
        const mismatch = perf.memoryPoint(12,data)
        compare(mismatch[3],null)
        compare(trace.bandText(mismatch,0),"—")
        compare(mismatch[1],62.5)
        delete data.gpuShared
        compare(perf.memoryPoint(13,data)[3],null)
        data.gpuShared=4*gib
        data.total=0
        compare(perf.memoryPoint(14,data)[3],null)
    }
    function test_gap() {
        const t = Date.now()
        const data = [[t-8000000,66,true],[t-4400000,60,false]]
        archive.update("charge",data,true,55,t)
        compare(archive.charge.length,3)
        compare(archive.charge[0][2],true)
        compare(archive.charge[2],[t,55,false])
        archive.update("rate",data,true,55,t)
        compare(archive.rate.length,2)
        archive.update("charge",data,true,undefined,t)
        compare(archive.charge.length,2)
        archive.update("charge",data,true,55,t-5000)
        compare(archive.charge.length,2)
        archive.update("charge",[],false,55,t)
        compare(archive.charge,null)
    }
}
