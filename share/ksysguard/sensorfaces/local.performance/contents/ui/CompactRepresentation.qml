import QtQuick
import org.kde.ksysguard.faces as Faces
import org.kde.ksysguard.sensors as Sensors
Faces.CompactSensorFace {
    Sensors.Sensor { id: usage; sensorId: "cpu/all/usage" }
    contentItem: Text { color: palette.windowText; text: usage.formattedValue }
}
