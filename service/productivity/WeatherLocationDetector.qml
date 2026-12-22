//@ pragma Env QT_QPA_PLATFORMTHEME=generic

import QtQuick
import QtPositioning
import Quickshell

ShellRoot {
    id: root

    property bool finished: false
    property bool requesting: false

    function finish(result) {
        if (finished)
            return;
        finished = true;
        console.log("SOWNTEESHELL_LOCATION:" + JSON.stringify(result));
        Qt.callLater(Qt.quit);
    }
    function reportError(error) {
        if (error === PositionSource.NoError)
            return;
        var reason = error === PositionSource.AccessError ? "access" : error === PositionSource.ClosedError ? "closed" : error === PositionSource.UpdateTimeoutError ? "timeout" : "unknown";
        finish({
            "error": reason
        });
    }

    Component.onCompleted: {
        if (!detector.valid)
            finish({
                "error": "closed"
            });
        else if (detector.sourceError !== PositionSource.NoError)
            reportError(detector.sourceError);
        else {
            requesting = true;
            detector.update(15000);
        }
    }

    PositionSource {
        id: detector

        name: "geoclue2"
        preferredPositioningMethods: PositionSource.NonSatellitePositioningMethods

        onPositionChanged: {
            if (!root.requesting)
                return;
            var latitude = position.coordinate.latitude;
            var longitude = position.coordinate.longitude;
            if (isFinite(latitude) && isFinite(longitude) && latitude >= -90 && latitude <= 90 && longitude >= -180 && longitude <= 180)
                root.finish({
                    "latitude": latitude,
                    "longitude": longitude
                });
        }
        onSourceErrorChanged: root.reportError(sourceError)

        PluginParameter {
            name: "desktopId"
            value: "org.quickshell"
        }
    }
}
