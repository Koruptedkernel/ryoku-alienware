pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Io

// Read-only service for the Alienware desktop tile: polls `alienwarectl status`
// (one short process, no root, no writes) every `poll` seconds. The full
// controls stay in the `alienware` Quick settings card.
Item {
    id: svc

    property var pluginApi
    readonly property var settings: pluginApi ? pluginApi.pluginSettings : null
    function setting(key, fallback) {
        const v = svc.settings ? svc.settings[key] : undefined;
        return v === undefined || v === null ? fallback : v;
    }

    property var status: null
    property string error: ""
    readonly property bool ok: svc.status !== null && svc.status.ok === true
    readonly property string model: svc.ok && svc.status.model ? svc.status.model : ""
    readonly property var temps: svc.ok && svc.status.temps ? svc.status.temps : ({})
    readonly property var fans: svc.ok && svc.status.fans ? svc.status.fans : []
    readonly property int cpuMhz: svc.ok && svc.status.cpu && svc.status.cpu.mhz ? svc.status.cpu.mhz : 0
    readonly property var gpu: svc.ok && svc.status.gpu ? svc.status.gpu : ({ available: false, asleep: false })

    // Seconds between reads; 2..60, default 5 (the tile is always visible, so
    // it reads more slowly than the card does).
    readonly property int poll: Math.max(2, Math.min(60, Number(svc.setting("poll", 5)) || 5))

    function parse(text) {
        try {
            return JSON.parse(text);
        } catch (e) {
            return null;
        }
    }

    Component.onCompleted: poller.running = true

    Timer {
        interval: svc.poll * 1000
        running: true
        repeat: true
        onTriggered: if (!poller.running) poller.running = true
    }

    Process {
        id: poller
        command: ["alienwarectl", "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                const d = svc.parse(this.text);
                svc.status = d;
                svc.error = d === null ? "alienwarectl gave no status"
                    : (d.ok === true ? "" : (d.error || "alienwarectl error"));
            }
        }
        onExited: (code) => {
            if (code !== 0 && svc.status === null)
                svc.error = "alienwarectl not running (alienwarectl.service)";
        }
    }
}
