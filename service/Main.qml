pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Io

// Alienware controls: logic only. Everything goes through `alienwarectl`
// (github.com/chr0nzz/omarchy-alienware), whose root daemon owns the sysfs
// writes and checks polkit; this plugin never escalates.
//
// - `status` is polled while this service exists: the Quick settings host
//   loads it with the panel and unloads it on close, so nothing runs hidden.
// - Actions run one at a time through a queue: the AW-ELC lighting controller
//   wedges if two processes open it at once, and each `rgb` verb opens it.
Item {
    id: svc

    property var pluginApi
    readonly property var settings: pluginApi ? pluginApi.pluginSettings : null
    readonly property int pollSeconds: {
        const v = svc.settings ? svc.settings.poll : undefined;
        return (typeof v === "number" && v >= 1) ? v : 3;
    }

    // Live state, from `alienwarectl status` / `rgb status`.
    property var status: null
    property var rgb: null
    property string error: ""
    property string lastAction: ""
    property bool busy: actor.running

    readonly property bool ok: svc.status !== null && svc.status.ok === true
    readonly property string model: svc.ok ? (svc.status.model || "") : ""
    readonly property var temps: svc.ok && svc.status.temps ? svc.status.temps : ({})
    readonly property var fans: svc.ok && svc.status.fans ? svc.status.fans : []
    readonly property var profile: svc.ok && svc.status.profile ? svc.status.profile : ({ current: "", choices: [] })
    readonly property var turbo: svc.ok && svc.status.turbo ? svc.status.turbo : ({ available: false, enabled: false })
    readonly property var power: svc.ok && svc.status.power ? svc.status.power : ({ available: false, constraints: [] })
    readonly property var gpu: svc.ok && svc.status.gpu ? svc.status.gpu : ({ available: false, asleep: false })
    readonly property int cpuMhz: svc.ok && svc.status.cpu && svc.status.cpu.mhz ? svc.status.cpu.mhz : 0
    readonly property bool rgbReady: svc.rgb !== null && svc.rgb.ok === true
    readonly property var rgbRegions: svc.rgbReady && svc.rgb.regions ? svc.rgb.regions : []

    // Kept for views that report visibility; polling no longer depends on it.
    function setActive(on) {
        if (on)
            svc.refresh();
    }

    Component.onCompleted: {
        svc.refresh();
        svc.run(["alienwarectl", "rgb", "status"], "");
    }

    function parse(text) {
        try {
            return JSON.parse(text);
        } catch (e) {
            return null;
        }
    }

    function refresh() {
        if (!poller.running)
            poller.running = true;
    }

    // ---- actions (all queued) ----
    property var queue: []
    function run(argv, label) {
        svc.queue = svc.queue.concat([{ argv: argv, label: label }]);
        svc.pump();
    }
    function pump() {
        if (actor.running || svc.queue.length === 0)
            return;
        const next = svc.queue[0];
        svc.queue = svc.queue.slice(1);
        actor.label = next.label;
        actor.command = next.argv;
        actor.running = true;
    }

    function setProfile(name) { svc.run(["alienwarectl", "profile", name], "Profile " + name); }
    function setBoost(fan, value) { svc.run(["alienwarectl", "boost", fan, String(value)], fan.toUpperCase() + " fan boost " + value); }
    function setTurbo(on) { svc.run(["alienwarectl", "turbo", on ? "on" : "off"], "Turbo " + (on ? "on" : "off")); }
    function lightAll(hex) { svc.run(["alienwarectl", "rgb", "set-all", hex.replace("#", "")], "Lights " + hex); }
    function lightRegion(region, hex) { svc.run(["alienwarectl", "rgb", "set", region, hex.replace("#", "")], region + " " + hex); }
    function lightBrightness(pct) { svc.run(["alienwarectl", "rgb", "brightness", String(pct)], "Brightness " + pct + "%"); }
    function lightOff() { svc.run(["alienwarectl", "rgb", "off"], "Lights off"); }

    Process {
        id: poller
        command: ["alienwarectl", "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                const d = svc.parse(this.text);
                if (d === null)
                    console.warn("alienware: unreadable status:", this.text.slice(0, 200));
                svc.status = d;
                svc.error = d === null ? "alienwarectl gave no status"
                    : (d.ok === true ? "" : (d.error || "alienwarectl error"));
            }
        }
    }

    Process {
        id: actor
        property string label: ""
        stdout: StdioCollector {
            onStreamFinished: {
                const d = svc.parse(this.text);
                const verb = actor.command.length > 2 ? actor.command[1] + " " + actor.command[2] : "";
                if (verb === "rgb status") {
                    svc.rgb = d;
                } else if (d && d.ok === false) {
                    svc.error = d.error || "alienwarectl error";
                } else if (actor.label !== "") {
                    svc.error = "";
                    svc.lastAction = actor.label;
                }
            }
        }
        onExited: {
            svc.refresh();
            svc.pump();
        }
    }

    Timer {
        interval: svc.pollSeconds * 1000
        running: true
        repeat: true
        onTriggered: svc.refresh()
    }
}
