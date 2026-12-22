pragma ComponentBehavior: Bound

import QtQuick
import Ryoku.PluginKit
import Ryoku.PluginKit.Singletons

// Quick settings > Extensions card for alienwarectl. Every change is an
// explicit click; state comes from the shared service.
Item {
    id: root

    // Host-set (sidebarCard and the generic hosts). Read, never assign.
    property var pluginApi
    property var screen
    property bool active: false
    property string density: "full"
    property real s: 1
    property real widthBudget: 0
    property bool open: false
    property real reveal: 0
    property bool tabActive: false
    property bool compact: false
    property real viewportHeight: 0
    signal requestClose()

    readonly property var svc: pluginApi ? pluginApi.mainInstance : null
    readonly property var cfg: pluginApi ? pluginApi.pluginSettings : null
    readonly property real cw: root.width > 0 ? root.width : (root.widthBudget > 0 ? root.widthBudget : 340 * root.s)

    // Poll only while the card can be seen.
    readonly property bool live: (root.open || root.active) && root.svc !== null
    property bool reported: false
    function report(on) {
        if (!root.svc || root.reported === on)
            return;
        root.reported = on;
        root.svc.setActive(on);
    }
    onLiveChanged: root.report(root.live)
    Component.onCompleted: root.report(root.live)
    Component.onDestruction: root.report(false)

    readonly property bool showPower: root.cfg && typeof root.cfg.showPower === "boolean" ? root.cfg.showPower : true
    readonly property var presetColors: {
        const raw = root.cfg && typeof root.cfg.colors === "string" ? root.cfg.colors : "";
        const list = raw.split(/[\s,]+/).map(c => c.replace("#", "").toLowerCase())
            .filter(c => /^[0-9a-f]{6}$/.test(c));
        return list.length > 0 ? list : ["ffffff", "ff0000", "00ff66", "0066ff", "8000ff", "00ffff"];
    }
    // GPU power from alienwarectl (nvidia-smi); it skips nvidia-smi while the
    // dGPU is runtime-suspended and reports asleep instead.
    readonly property string gpuText: {
        const g = root.svc ? root.svc.gpu : null;
        if (!g)
            return "";
        if (g.asleep)
            return "GPU asleep";
        if (!g.available || typeof g.draw !== "number")
            return "";
        const lim = typeof g.limit === "number" ? " / " + Math.round(g.limit) + "W"
            : (typeof g.maxLimit === "number" ? " / " + Math.round(g.maxLimit) + "W max" : "");
        return "GPU " + Math.round(g.draw) + "W" + lim;
    }
    readonly property string lightTarget: {
        const v = root.cfg ? root.cfg.lightTarget : undefined;
        return (v === "chassis" || v === "keys") ? v : "all";
    }
    readonly property string accentHex: Theme.accent.toString().slice(1, 7)

    implicitWidth: root.cw
    implicitHeight: body.implicitHeight

    // ---- small parts ----
    component Chip: Rectangle {
        id: chip
        property string text: ""
        property bool selected: false
        property bool allowed: true
        property color swatch: "transparent"
        property bool isSwatch: false
        signal clicked()

        implicitHeight: 26 * root.s
        implicitWidth: chip.isSwatch ? 26 * root.s : chipLabel.implicitWidth + 16 * root.s
        radius: Theme.radius
        color: chip.isSwatch ? chip.swatch : (chip.selected ? Theme.bright : (hover.containsMouse ? Theme.sheen : "transparent"))
        border.width: chip.selected && chip.isSwatch ? 2 * root.s : Theme.border2
        border.color: chip.selected && chip.isSwatch ? Theme.bright : (hover.containsMouse ? Theme.lineStrong : Theme.hair)
        opacity: chip.allowed ? 1 : 0.4

        Text {
            id: chipLabel
            visible: !chip.isSwatch
            anchors.centerIn: parent
            text: chip.text
            color: chip.selected ? Theme.cardBot : Theme.bright
            font.family: Theme.font
            font.pixelSize: 11 * root.s
        }
        MouseArea {
            id: hover
            anchors.fill: parent
            hoverEnabled: true
            enabled: chip.allowed
            cursorShape: Qt.PointingHandCursor
            onClicked: chip.clicked()
        }
    }

    component Readout: Column {
        id: ro
        property string label: ""
        property string value: ""
        spacing: 2 * root.s
        width: (root.cw - 3 * 8 * root.s) / 4
        Text {
            text: ro.label
            color: Theme.dim
            font.family: Theme.mono
            font.pixelSize: 9 * root.s
            font.capitalization: Font.AllUppercase
            elide: Text.ElideRight
            width: parent.width
        }
        Text {
            text: ro.value
            color: Theme.bright
            font.family: Theme.font
            font.pixelSize: 15 * root.s
            elide: Text.ElideRight
            width: parent.width
        }
    }

    component Head: MicroLabel {
        s: root.s
    }

    function pct(fan) {
        return fan && fan.max > 0 ? Math.round(100 * fan.rpm / fan.max) : 0;
    }
    function profileLabel(name) {
        const map = { "cool": "Cool", "quiet": "Quiet", "balanced": "Balanced",
            "balanced-performance": "Bal+Perf", "performance": "Perf", "custom": "Custom" };
        return map[name] || name;
    }
    readonly property var boostSteps: [
        { label: "Auto", value: 0 }, { label: "Low", value: 64 }, { label: "Mid", value: 128 },
        { label: "High", value: 192 }, { label: "Max", value: 255 }
    ]

    Column {
        id: body
        width: root.cw
        spacing: 12 * root.s

        // ---- not available ----
        Text {
            visible: root.svc !== null && !root.svc.ok
            width: root.cw
            wrapMode: Text.WordWrap
            text: root.svc && root.svc.error !== "" ? root.svc.error : "Reading alienwarectl…"
            color: Theme.dim
            font.family: Theme.font
            font.pixelSize: 12 * root.s
        }

        // ---- readout ----
        Row {
            visible: root.svc !== null && root.svc.ok
            spacing: 8 * root.s
            Readout { label: "CPU"; value: root.svc && root.svc.temps.cpu !== undefined ? root.svc.temps.cpu + "°" : "–" }
            Readout { label: "GPU"; value: root.svc && root.svc.temps.gpu !== undefined ? root.svc.temps.gpu + "°" : "–" }
            Readout {
                label: "Fans"
                value: root.svc && root.svc.fans.length > 0
                    ? root.svc.fans.map(f => f.rpm >= 1000 ? (f.rpm / 1000).toFixed(1) + "k" : String(f.rpm)).join(" / ") : "–"
            }
            Readout { label: "Clock"; value: root.svc && root.svc.cpuMhz > 0 ? (root.svc.cpuMhz / 1000).toFixed(1) + "G" : "–" }
        }

        // ---- thermal profile ----
        Column {
            visible: root.svc !== null && root.svc.ok && root.svc.profilesAvailable
            width: root.cw
            spacing: 6 * root.s
            Head { label: "Thermal mode" }
            Flow {
                width: root.cw
                spacing: 6 * root.s
                Repeater {
                    model: root.svc ? root.svc.profile.choices || [] : []
                    delegate: Chip {
                        required property string modelData
                        text: root.profileLabel(modelData)
                        selected: root.svc.profile.current === modelData
                        allowed: root.svc.profile.writable !== false
                        onClicked: root.svc.setProfile(modelData)
                    }
                }
            }
        }

        // ---- fans ----
        Column {
            visible: root.svc !== null && root.svc.ok && root.svc.fans.length > 0 && root.svc.boostAvailable
            width: root.cw
            spacing: 6 * root.s
            Head { label: "Fan boost" }
            Repeater {
                model: root.svc ? root.svc.fans : []
                delegate: Flow {
                    id: fanRow
                    required property var modelData
                    width: root.cw
                    spacing: 6 * root.s
                    Text {
                        width: 44 * root.s
                        height: 26 * root.s
                        verticalAlignment: Text.AlignVCenter
                        text: fanRow.modelData.id.toUpperCase()
                        color: Theme.dim
                        font.family: Theme.mono
                        font.pixelSize: 10 * root.s
                    }
                    Repeater {
                        model: root.boostSteps
                        delegate: Chip {
                            required property var modelData
                            text: modelData.label
                            selected: (fanRow.modelData.boost || 0) === modelData.value
                            onClicked: root.svc.setBoost(fanRow.modelData.id, modelData.value)
                        }
                    }
                }
            }
        }

        // ---- power ----
        Column {
            visible: root.showPower && root.svc !== null && root.svc.ok
            width: root.cw
            spacing: 6 * root.s
            Head { label: "Power" }
            Flow {
                width: root.cw
                spacing: 6 * root.s
                Chip {
                    visible: root.svc && root.svc.turbo.available
                    text: root.svc && root.svc.turbo.enabled ? "Turbo on" : "Turbo off"
                    selected: root.svc ? root.svc.turbo.enabled : false
                    onClicked: root.svc.setTurbo(!root.svc.turbo.enabled)
                }
                Text {
                    height: 26 * root.s
                    verticalAlignment: Text.AlignVCenter
                    visible: root.gpuText !== ""
                    text: root.gpuText
                    color: Theme.bright
                    font.family: Theme.mono
                    font.pixelSize: 10 * root.s
                }
                Text {
                    height: 26 * root.s
                    verticalAlignment: Text.AlignVCenter
                    visible: root.svc && root.svc.power.available
                    text: root.svc && root.svc.power.constraints
                        ? "CPU " + root.svc.power.constraints.map(c => c.watts + "W").join(" · ") : ""
                    color: Theme.dim
                    font.family: Theme.mono
                    font.pixelSize: 10 * root.s
                }
            }
        }

        // ---- lighting ----
        Column {
            visible: root.svc !== null && (root.svc.rgbReady || root.svc.kbdReady)
            width: root.cw
            spacing: 6 * root.s
            Head { label: "Lighting" }
            Flow {
                visible: root.svc && root.svc.rgbReady && root.svc.kbdReady
                width: root.cw
                spacing: 6 * root.s
                Repeater {
                    model: [{ id: "all", label: "All" }, { id: "chassis", label: "Chassis" }, { id: "keys", label: "Keys" }]
                    delegate: Chip {
                        required property var modelData
                        text: modelData.label
                        selected: root.lightTarget === modelData.id
                        onClicked: if (root.pluginApi) root.pluginApi.saveSetting("lightTarget", modelData.id)
                    }
                }
            }
            Flow {
                width: root.cw
                spacing: 6 * root.s
                Chip {
                    text: "Theme"
                    onClicked: root.svc.paint(root.lightTarget, root.accentHex, root.accentHex)
                }
                Repeater {
                    model: root.presetColors
                    delegate: Chip {
                        required property string modelData
                        isSwatch: true
                        swatch: "#" + modelData
                        onClicked: root.svc.paint(root.lightTarget, modelData, root.accentHex)
                    }
                }
                Chip {
                    text: "Off"
                    onClicked: root.svc.blank(root.lightTarget, root.accentHex)
                }
            }
            Flow {
                visible: root.svc && root.svc.kbdReady && root.lightTarget !== "chassis"
                width: root.cw
                spacing: 6 * root.s
                Text {
                    width: 44 * root.s
                    height: 26 * root.s
                    verticalAlignment: Text.AlignVCenter
                    text: "KEYS"
                    color: Theme.dim
                    font.family: Theme.mono
                    font.pixelSize: 9 * root.s
                }
                Chip {
                    text: "WASD"
                    allowed: root.svc ? root.svc.kbdEffect === "none" : true
                    selected: root.svc ? root.svc.hlWasd : false
                    onClicked: root.svc.setZone("wasd", !root.svc.hlWasd, root.accentHex)
                }
                Chip {
                    visible: root.svc ? root.svc.hasNumpad : false
                    text: "Numpad"
                    allowed: root.svc ? root.svc.kbdEffect === "none" : true
                    selected: root.svc ? root.svc.hlNumpad : false
                    onClicked: root.svc.setZone("numpad", !root.svc.hlNumpad, root.accentHex)
                }
            }
            Flow {
                visible: root.svc && root.svc.kbdReady && root.lightTarget !== "chassis"
                width: root.cw
                spacing: 6 * root.s
                Text {
                    width: 44 * root.s
                    height: 26 * root.s
                    verticalAlignment: Text.AlignVCenter
                    text: "EFFECT"
                    color: Theme.dim
                    font.family: Theme.mono
                    font.pixelSize: 9 * root.s
                }
                Repeater {
                    model: [
                        { id: "none", label: "Static" }, { id: "breathing", label: "Breathe" },
                        { id: "wave", label: "Wave" }, { id: "pulse", label: "Pulse" },
                        { id: "mixed-pulse", label: "Mix pulse" }, { id: "night-rider", label: "Rider" },
                        { id: "rainbow", label: "Rainbow" }
                    ]
                    delegate: Chip {
                        required property var modelData
                        text: modelData.label
                        selected: root.svc ? root.svc.kbdEffect === modelData.id : false
                        onClicked: root.svc.setEffect(modelData.id, root.accentHex)
                    }
                }
            }
            Flow {
                visible: root.svc && root.svc.kbdReady && root.lightTarget !== "chassis" && root.svc.kbdEffect !== "none"
                width: root.cw
                spacing: 6 * root.s
                Text {
                    width: 44 * root.s
                    height: 26 * root.s
                    verticalAlignment: Text.AlignVCenter
                    text: "SPEED"
                    color: Theme.dim
                    font.family: Theme.mono
                    font.pixelSize: 9 * root.s
                }
                Repeater {
                    model: [{ id: "slow", label: "Slow" }, { id: "medium", label: "Medium" }, { id: "fast", label: "Fast" }]
                    delegate: Chip {
                        required property var modelData
                        text: modelData.label
                        selected: root.svc ? root.svc.kbdSpeed === modelData.id : false
                        onClicked: root.svc.setSpeed(modelData.id, root.accentHex)
                    }
                }
            }
            Flow {
                visible: root.svc && root.svc.rgbReady && root.lightTarget !== "keys"
                width: root.cw
                spacing: 6 * root.s
                Text {
                    width: 64 * root.s
                    height: 26 * root.s
                    verticalAlignment: Text.AlignVCenter
                    text: "BRIGHTNESS"
                    color: Theme.dim
                    font.family: Theme.mono
                    font.pixelSize: 9 * root.s
                }
                Repeater {
                    model: [25, 50, 75, 100]
                    delegate: Chip {
                        required property int modelData
                        text: modelData + "%"
                        onClicked: root.svc.lightBrightness(modelData)
                    }
                }
            }
        }

        // ---- footer ----
        Text {
            visible: root.svc !== null && (root.svc.lastAction !== "" || (root.svc.ok && root.svc.error !== ""))
            width: root.cw
            elide: Text.ElideRight
            text: root.svc ? (root.svc.error !== "" ? root.svc.error : "✓ " + root.svc.lastAction) : ""
            color: root.svc && root.svc.error !== "" ? Theme.accent : Theme.dim
            font.family: Theme.mono
            font.pixelSize: 10 * root.s
        }
    }
}
