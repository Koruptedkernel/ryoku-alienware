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
    property bool busy: svc.running

    readonly property bool ok: svc.status !== null && svc.status.ok === true
    readonly property string model: svc.ok ? (svc.status.model || "") : ""
    readonly property var temps: svc.ok && svc.status.temps ? svc.status.temps : ({})
    readonly property var fans: svc.ok && svc.status.fans ? svc.status.fans : []
    readonly property var profile: svc.ok && svc.status.profile ? svc.status.profile : ({ current: "", choices: [] })
    // Thermal modes and fan boost need alienware_wmi's platform profile and
    // hwmon; some models (Alienware x14) have neither, so the card hides them.
    readonly property bool profilesAvailable: (svc.profile.choices || []).length > 0
    readonly property bool boostAvailable: svc.ok && (svc.status.hwmon || "") !== ""
    readonly property var turbo: svc.ok && svc.status.turbo ? svc.status.turbo : ({ available: false, enabled: false })
    readonly property var power: svc.ok && svc.status.power ? svc.status.power : ({ available: false, constraints: [] })
    readonly property var gpu: svc.ok && svc.status.gpu ? svc.status.gpu : ({ available: false, asleep: false })
    readonly property int cpuMhz: svc.ok && svc.status.cpu && svc.status.cpu.mhz ? svc.status.cpu.mhz : 0
    readonly property bool rgbReady: svc.rgb !== null && svc.rgb.ok === true
    readonly property var rgbRegions: svc.rgbReady && svc.rgb.regions ? svc.rgb.regions : []
    property var kbd: null
    readonly property bool kbdReady: svc.kbd !== null && svc.kbd.ok === true && svc.kbd.present === true

    // Kept for views that report visibility; polling no longer depends on it.
    function setActive(on) {
        if (on)
            svc.refresh();
    }

    Component.onCompleted: {
        svc.rainbowOn = svc.setting("kbdEffect", "none") === "rainbow";
        svc.refresh();
        svc.run(["alienwarectl", "rgb", "status"], "");
        svc.run(["alienwarectl", "kbd", "status"], "");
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
        if (svc.rainbowOn && argv[0] === "alienwarectl" && argv[1] === "kbd" && argv[2] !== "status") {
            svc.rainbowOn = false;
            svc.queue = svc.queue.concat([{ argv: svc.rainbowStop, label: "" }]);
        }
        svc.remember(argv);
        svc.queue = svc.queue.concat([{ argv: argv, label: label }]);
        svc.pump();
    }
    // ---- restore after boot and resume ----
    // The last keyboard and chassis lighting commands, saved as JSON argv so
    // bin/alienware-lighting-restore (the user service from the NixOS module)
    // replays exactly what the card last did.
    function remember(argv) {
        if (argv.length < 3 || argv[0] !== "alienwarectl")
            return;
        const dev = argv[1], verb = argv[2];
        if (dev === "kbd" && ["set-all", "set-map", "off"].indexOf(verb) >= 0)
            svc.save("restoreKbd", JSON.stringify(argv.slice(1)));
        else if (dev === "kbd" && verb === "effect" && argv[3] !== "none")
            svc.save("restoreKbd", JSON.stringify(argv.slice(1)));
        else if (dev === "rgb" && ["set-all", "off"].indexOf(verb) >= 0)
            svc.save("restoreRgb", JSON.stringify(argv.slice(1)));
        else if (dev === "rgb" && verb === "brightness")
            svc.save("restoreRgbBrightness", JSON.stringify(argv.slice(1)));
    }

    property bool running: false
    function pump() {
        if (svc.running || svc.queue.length === 0)
            return;
        const next = svc.queue[0];
        svc.queue = svc.queue.slice(1);
        svc.running = true;
        actor.label = next.label;
        actor.verb = next.argv.length > 2 ? next.argv[1] + " " + next.argv[2] : "";
        actor.output = "";
        actor.streamDone = false;
        actor.exitedDone = false;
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
    function kbdAll(hex) { svc.run(["alienwarectl", "kbd", "set-all", hex.replace("#", "")], "Keyboard " + hex); }
    function kbdOff() { svc.run(["alienwarectl", "kbd", "off"], "Keyboard off"); }

    // ---- keyboard zones ----
    // Wire indices: WASD is the same on the x15 R2 and the m18 R2; the numpad
    // is m18 R2 only (docs/KEYMAP-m18r2.txt; + and Enter carry two leds).
    readonly property var zoneKeys: ({
        wasd: [43, 62, 63, 64],
        numpad: [36, 37, 38, 39, 56, 57, 58, 59, 79, 76, 77, 78, 96, 97, 98, 99, 119, 117, 118]
    })
    readonly property bool hasNumpad: svc.model.indexOf("m18") >= 0
    function setting(key, fallback) {
        if (svc.pending[key] !== undefined)
            return svc.pending[key];
        const v = svc.settings ? svc.settings[key] : undefined;
        return v === undefined || v === null ? fallback : v;
    }
    function hexOk(v) { return typeof v === "string" && /^[0-9a-fA-F]{6}$/.test(v.replace("#", "")); }
    readonly property string kbdBase: svc.hexOk(svc.setting("kbdBase", "")) ? svc.setting("kbdBase", "").replace("#", "").toLowerCase() : ""
    readonly property bool hlWasd: svc.setting("hlWasd", false) === true
    readonly property bool hlNumpad: svc.setting("hlNumpad", false) === true
    // The sidebar host writes each saveSetting with one shared Process, so a
    // second save while the first is still running is dropped. Queue saves,
    // write one key per tick, and read pending values first.
    property var pending: ({})
    property var saveOrder: []
    function save(key, value) {
        const p = Object.assign({}, svc.pending);
        p[key] = value;
        svc.pending = p;
        if (svc.saveOrder.indexOf(key) < 0)
            svc.saveOrder = svc.saveOrder.concat([key]);
        saveTimer.start();
    }
    Timer {
        id: saveTimer
        interval: 400
        repeat: true
        onTriggered: {
            if (svc.saveOrder.length === 0) {
                stop();
                return;
            }
            const key = svc.saveOrder[0];
            svc.saveOrder = svc.saveOrder.slice(1);
            if (svc.pluginApi && svc.pluginApi.saveSetting)
                svc.pluginApi.saveSetting(key, svc.pending[key]);
        }
    }
    // Drop a pending value once the host reflects it.
    onSettingsChanged: {
        if (!svc.settings)
            return;
        const p = Object.assign({}, svc.pending);
        let changed = false;
        for (const k in p) {
            if (svc.saveOrder.indexOf(k) < 0 && JSON.stringify(svc.settings[k]) === JSON.stringify(p[k])) {
                delete p[k];
                changed = true;
            }
        }
        if (changed)
            svc.pending = p;
    }
    // accent: the theme accent hex, from the view (the service has no Theme).
    function highlightFor(base, accent) {
        const custom = svc.setting("highlightColor", "");
        if (svc.hexOk(custom))
            return custom.replace("#", "").toLowerCase();
        // The accent unless it's too close to the base to read; then the first
        // clearly contrasting fallback.
        const a = (accent || "ffffff").replace("#", "").toLowerCase();
        const candidates = [a, "ffffff", "ff0000", "ff00ff", "ffff00"];
        for (let i = 0; i < candidates.length; i++)
            if (svc.colourDistance(candidates[i], base) >= 220)
                return candidates[i];
        return "ffffff";
    }
    function colourDistance(x, y) {
        let d = 0;
        for (let i = 0; i < 6; i += 2) {
            const c = parseInt(x.substr(i, 2), 16) - parseInt(y.substr(i, 2), 16);
            d += c * c;
        }
        return Math.sqrt(d);
    }
    // Paint the keyboard: base everywhere, highlighted zones on top.
    function kbdApply(base, wasd, numpad, accent) {
        const zones = [];
        if (wasd)
            zones.push("wasd");
        if (numpad && svc.hasNumpad)
            zones.push("numpad");
        if (zones.length === 0) {
            if (base === "000000")
                svc.kbdOff();
            else
                svc.kbdAll(base);
            return;
        }
        const hl = svc.highlightFor(base, accent);
        const lit = {};
        for (let z = 0; z < zones.length; z++)
            for (let k = 0; k < svc.zoneKeys[zones[z]].length; k++)
                lit[svc.zoneKeys[zones[z]][k]] = true;
        const pairs = [];
        for (let i = 0; i <= 135; i++)
            pairs.push(i + "=" + (lit[i] ? hl : base));
        svc.run(["alienwarectl", "kbd", "set-map", pairs.join(",")],
            "Keyboard " + base + " + " + zones.join("/") + " " + hl);
    }
    // ---- firmware effects (alienwarectl kbd effect, AlienFX APIv5) ----
    // Tested on the m18 R2 2026-12-21: breathing, wave, pulse, night-rider and
    // mixed-pulse animate; dual-wave and laser freeze the animation (left out).
    // Tempo: higher is faster; per-effect values picked by eye.
    readonly property var effectTempo: ({
        "breathing": { slow: 10, medium: 64, fast: 160 },
        "wave": { slow: 24, medium: 64, fast: 160 },
        "pulse": { slow: 5, medium: 16, fast: 48 },
        "night-rider": { slow: 24, medium: 64, fast: 160 },
        "mixed-pulse": { slow: 5, medium: 16, fast: 48 },
        // Software: bin/alienware-kbd-rainbow via a systemd user unit.
        "rainbow": { slow: 0, medium: 0, fast: 0 }
    })
    readonly property string kbdEffect: {
        const v = svc.setting("kbdEffect", "none");
        return svc.effectTempo[v] !== undefined ? v : "none";
    }
    readonly property string kbdSpeed: {
        const v = svc.setting("kbdSpeed", "slow");
        return (v === "medium" || v === "fast") ? v : "slow";
    }
    // The rainbow animator runs as alienware-kbd-rainbow@<speed>.service (it
    // outlives the panel). Any other keyboard command stops it first.
    property bool rainbowOn: false
    readonly property var rainbowStop: ["systemctl", "--user", "stop", "alienware-kbd-rainbow@*.service"]
    function kbdEffectRun(effect, speed, base, accent) {
        if (effect === "rainbow") {
            svc.run(svc.rainbowStop, "");
            svc.run(["systemctl", "--user", "start", "alienware-kbd-rainbow@" + speed + ".service"],
                "Keyboard rainbow (" + speed + ")");
            svc.rainbowOn = true;
            svc.save("restoreKbd", JSON.stringify(["rainbow", speed]));
            return;
        }
        if (effect === "none" || svc.effectTempo[effect] === undefined) {
            svc.run(["alienwarectl", "kbd", "effect", "none", "0"], "");
            svc.kbdApply(base, svc.hlWasd, svc.hlNumpad, accent);
            return;
        }
        const c1 = base !== "000000" ? base : (accent || "ffffff").replace("#", "").toLowerCase();
        const argv = ["alienwarectl", "kbd", "effect", effect, String(svc.effectTempo[effect][speed])];
        argv.push(c1);
        if (effect === "mixed-pulse")
            argv.push(svc.highlightFor(c1, accent));
        svc.run(argv, "Keyboard " + effect + " (" + speed + ")");
    }
    function setEffect(effect, accent) {
        svc.save("kbdEffect", effect);
        svc.kbdEffectRun(effect, svc.kbdSpeed, svc.kbdBase !== "" ? svc.kbdBase : "00ffff", accent);
    }
    function setSpeed(speed, accent) {
        svc.save("kbdSpeed", speed);
        svc.kbdEffectRun(svc.kbdEffect, speed, svc.kbdBase !== "" ? svc.kbdBase : "00ffff", accent);
    }

    function kbdPaint(hex, accent) {
        const base = hex.replace("#", "").toLowerCase();
        svc.save("kbdBase", base);
        // Off stops any effect; a colour restarts the running effect in it.
        if (base === "000000" && svc.kbdEffect !== "none") {
            svc.save("kbdEffect", "none");
            svc.kbdEffectRun("none", svc.kbdSpeed, base, accent);
        } else if (svc.kbdEffect === "rainbow") {
            return; // the rainbow has no colour; the pick applies with Static
        } else if (svc.kbdEffect !== "none") {
            svc.kbdEffectRun(svc.kbdEffect, svc.kbdSpeed, base, accent);
        } else {
            svc.kbdApply(base, svc.hlWasd, svc.hlNumpad, accent);
        }
    }
    function setZone(zone, on, accent) {
        const wasd = zone === "wasd" ? on : svc.hlWasd;
        const numpad = zone === "numpad" ? on : svc.hlNumpad;
        svc.save(zone === "wasd" ? "hlWasd" : "hlNumpad", on);
        // A firmware effect covers the whole keyboard; highlights apply when
        // it's back to Static.
        if (svc.kbdEffect === "none")
            svc.kbdApply(svc.kbdBase !== "" ? svc.kbdBase : "000000", wasd, numpad, accent);
    }

    // target: "all" | "chassis" | "keys"
    function paint(target, hex, accent) {
        if (target !== "keys" && svc.rgbReady)
            svc.lightAll(hex);
        if (target !== "chassis" && svc.kbdReady)
            svc.kbdPaint(hex, accent);
    }
    function blank(target, accent) {
        if (target !== "keys" && svc.rgbReady)
            svc.lightOff();
        if (target !== "chassis" && svc.kbdReady)
            svc.kbdPaint("000000", accent);
    }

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
        // The job this run belongs to, fixed at launch; the next job starts
        // only after this one's output is handled AND the process has exited,
        // so a late stream can never be filed under the following command.
        property string label: ""
        property string verb: ""
        property bool streamDone: false
        property bool exitedDone: false
        property string output: ""
        stdout: StdioCollector {
            onStreamFinished: {
                actor.output = this.text;
                actor.streamDone = true;
                actor.settle();
            }
        }
        onExited: {
            actor.exitedDone = true;
            actor.settle();
        }
        function settle() {
            if (!actor.streamDone || !actor.exitedDone)
                return;
            actor.streamDone = false;
            actor.exitedDone = false;
            const d = svc.parse(actor.output);
            if (actor.verb === "rgb status") {
                svc.rgb = d;
            } else if (actor.verb === "kbd status") {
                svc.kbd = d;
            } else if (d && d.ok === false) {
                svc.error = d.error || "alienwarectl error";
            } else if (actor.label !== "") {
                svc.error = "";
                svc.lastAction = actor.label;
            }
            svc.running = false;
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
