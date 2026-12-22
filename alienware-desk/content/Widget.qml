pragma ComponentBehavior: Bound
import QtQuick
import Ryoku.PluginKit.Singletons

// Alienware desktop tile: CPU and GPU temperature at a glance, and in the
// full layout a static heat bar each plus fans, clock and GPU power. Read
// only; the host draws the plate, pads and positions it. Nothing animates,
// so the tile asks for no frames at rest.
//
// The desktop host always passes density "compact" and s 1, and scales a
// resized tile as a picture. So layout and size are the plugin's own settings,
// and the tile lays itself out at the chosen size (`k`): text is drawn at its
// real pixel size, which stays sharp. Distance-field text (QtRendering) keeps
// it sharp while the stage's spatial effect shifts the tile by fractions.
Item {
    id: root

    property var pluginApi
    property var screen
    property bool active: false
    property string density: "full"
    property real s: 1
    property real widthBudget: 0

    readonly property var svc: pluginApi ? pluginApi.mainInstance : null
    readonly property bool full: root.svc ? root.svc.setting("layout", "full") !== "compact" : true
    readonly property real k: root.s * ({ small: 1.0, medium: 1.3, large: 1.6, xlarge: 2.0 })[root.svc ? root.svc.setting("size", "large") : "large"] || 1.6
    readonly property bool showFans: root.svc ? root.svc.setting("showFans", true) === true : true
    readonly property bool showPower: root.svc ? root.svc.setting("showPower", true) === true : true

    function tempText(v) { return v === undefined ? "–" : v + "°"; }
    // Heat colour: dim below 60, the accent up to 85, the warning role above.
    function heat(v) {
        if (v === undefined || v < 60)
            return Theme.dim;
        return v < 85 ? Theme.accent : Theme.sun;
    }
    readonly property string fansText: {
        const f = root.svc ? root.svc.fans : [];
        if (f.length === 0)
            return "";
        return "FANS " + f.map(x => x.rpm >= 1000 ? (x.rpm / 1000).toFixed(1) + "k" : String(x.rpm)).join(" / ");
    }
    readonly property string clockText: root.svc && root.svc.cpuMhz > 0 ? (root.svc.cpuMhz / 1000).toFixed(1) + " GHz" : ""
    readonly property string gpuText: {
        const g = root.svc ? root.svc.gpu : null;
        if (!g || !g.available)
            return "";
        if (g.asleep)
            return "GPU asleep";
        return typeof g.draw === "number" ? "GPU " + Math.round(g.draw) + " W" : "";
    }
    readonly property string statsText: [root.showFans ? root.fansText : "", root.clockText, root.showPower ? root.gpuText : ""]
        .filter(t => t !== "").join("  ·  ")

    implicitWidth: col.implicitWidth
    implicitHeight: col.implicitHeight

    Column {
        id: col
        spacing: 10 * root.k

        // Eyebrow, the PluginKit MicroLabel idiom (brand dot, faint mono
        // uppercase), drawn here so its text uses the same crisp rendering.
        Row {
            spacing: 8 * root.k
            Rectangle {
                width: 5 * root.k
                height: 5 * root.k
                radius: 1 * root.k
                color: Theme.brand
                anchors.verticalCenter: parent.verticalCenter
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: root.svc && root.svc.model !== "" ? root.svc.model : "Alienware"
                renderType: Text.QtRendering
                color: Theme.faint
                font.family: Theme.mono
                font.pixelSize: 10 * root.k
                font.weight: Font.DemiBold
                font.letterSpacing: 2.4 * root.k
                font.capitalization: Font.AllUppercase
            }
        }

        Text {

            renderType: Text.QtRendering
            visible: !root.svc || !root.svc.ok
            width: 200 * root.k
            wrapMode: Text.WordWrap
            text: root.svc && root.svc.error !== "" ? root.svc.error : "Reading alienwarectl…"
            color: Theme.dim
            font.family: Theme.font
            font.pixelSize: 12 * root.k
        }

        Row {
            visible: root.svc !== null && root.svc.ok
            spacing: 22 * root.k
            Repeater {
                model: [{ key: "cpu", label: "CPU" }, { key: "gpu", label: "GPU" }]
                delegate: Column {
                    id: reading
                    required property var modelData
                    readonly property var value: root.svc ? root.svc.temps[reading.modelData.key] : undefined
                    spacing: 4 * root.k
                    Text {
                        renderType: Text.QtRendering
                        text: reading.modelData.label
                        color: Theme.faint
                        font.family: Theme.mono
                        font.pixelSize: 9.5 * root.k
                        font.letterSpacing: 1.4 * root.k
                    }
                    Text {
                        renderType: Text.QtRendering
                        text: root.tempText(reading.value)
                        color: Theme.bright
                        font.family: Theme.display
                        font.pixelSize: (root.full ? 34 : 26) * root.k
                    }
                    // Static heat bar: track in the hairline role, fill to
                    // value/100 in the heat colour. Square, like the plate.
                    Item {
                        visible: root.full
                        width: 64 * root.k
                        height: 3 * root.k
                        Rectangle {
                            anchors.fill: parent
                            color: Theme.hair
                        }
                        Rectangle {
                            width: parent.width * Math.max(0, Math.min(1, (reading.value || 0) / 100))
                            height: parent.height
                            color: root.heat(reading.value)
                        }
                    }
                }
            }
        }

        Text {

            renderType: Text.QtRendering
            visible: root.full && root.svc !== null && root.svc.ok && root.statsText !== ""
            text: root.statsText
            color: Theme.dim
            font.family: Theme.mono
            font.pixelSize: 10 * root.k
        }
    }
}
