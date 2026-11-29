import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Cloudflare WARP bar widget.
//   Left click   connect / disconnect (or run setup when WARP isn't ready)
//   Right click  run setup: install, update, or repair the WARP client
BarWidget {
  id: root
  moduleName: "io.github.shubham-0-0-7.cloudflare-warp"

  readonly property string helperPath: localPath("warp")
  readonly property string setupPath: localPath("setup")
  readonly property int refreshIntervalSec: {
    var value = Math.round(Number(setting("refreshIntervalSec", 5)))
    return isNaN(value) ? 5 : Math.max(2, Math.min(3600, value))
  }
  readonly property int outputLimit: 4096

  // Last status reported by the helper; see the header of ./warp.
  property string warpStatus: "Unknown"
  property string warpReason: ""
  property bool actionRunning: false
  property string pendingAction: ""

  readonly property bool connected: warpStatus === "Connected"
  readonly property bool connecting: warpStatus === "Connecting" || pendingAction === "connect"
  readonly property bool disconnecting: pendingAction === "disconnect"
  readonly property bool ready: warpStatus === "Connected" || warpStatus === "Connecting" || warpStatus === "Disconnected"
  readonly property bool needsSetup: warpStatus === "NotInstalled" || warpStatus === "ServiceStopped" || warpStatus === "Unregistered"

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  function localPath(name) {
    return decodeURIComponent(String(Qt.resolvedUrl(name)).replace(/^file:\/\//, ""))
  }

  function shellQuote(value) {
    return "'" + String(value).replace(/'/g, "'\\''") + "'"
  }

  function applyStatus(text) {
    try {
      var parsed = JSON.parse(String(text || "").slice(0, root.outputLimit).trim())
      if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) throw new Error("not an object")
      var status = String(parsed.status || "Unknown")
      root.warpStatus = /^[A-Za-z]{1,40}$/.test(status) ? status : "Unknown"
      root.warpReason = String(parsed.reason || "").slice(0, 200)
    } catch (error) {
      root.warpStatus = "Error"
      root.warpReason = ""
    }
  }

  function refresh() {
    if (root.actionRunning || statusProc.running) return
    statusProc.running = true
  }

  function runAction(action) {
    if (root.actionRunning) return
    root.actionRunning = true
    root.pendingAction = action
    actionProc.command = [root.helperPath, action]
    actionProc.running = true
  }

  function runSetup() {
    if (root.bar)
      root.bar.run("omarchy-launch-floating-terminal-with-presentation " + root.shellQuote(root.setupPath))
  }

  function activate() {
    if (root.actionRunning) return
    if (root.needsSetup) root.runSetup()
    else if (root.connected || root.warpStatus === "Connecting") root.runAction("disconnect")
    else if (root.warpStatus === "Disconnected") root.runAction("connect")
    else root.refresh()
  }

  function glyph() {
    if (root.connecting || root.disconnecting) return String.fromCodePoint(0xF063F)  // cloud-sync
    if (root.connected) return String.fromCodePoint(0xF015F)                          // cloud
    if (root.warpStatus === "Disconnected") return String.fromCodePoint(0xF0163)      // cloud-outline
    if (root.needsSetup) return String.fromCodePoint(0xF0164)                         // cloud-off-outline
    if (root.warpStatus === "Error") return String.fromCodePoint(0xF09E0)             // cloud-alert
    return String.fromCodePoint(0xF0A39)                                              // cloud-question
  }

  function tooltip() {
    if (root.connecting) return strings.t("tooltip.connecting")
    if (root.disconnecting) return strings.t("tooltip.disconnecting")
    switch (root.warpStatus) {
    case "Connected": return strings.t("tooltip.connected")
    case "Disconnected": return strings.t("tooltip.disconnected")
    case "NotInstalled": return strings.t("tooltip.notInstalled")
    case "ServiceStopped": return strings.t("tooltip.serviceStopped")
    case "Unregistered": return strings.t("tooltip.unregistered")
    case "Error": return strings.t("tooltip.error")
    case "Unknown": return strings.t("tooltip.checking")
    default: return strings.t("tooltip.other").arg(root.warpStatus)
    }
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  ShellIpc {
    target: "io.github.shubham-0-0-7.cloudflare-warp"

    function refresh(): void { root.broadcast("refresh") }
    function toggle(): void { root.activate() }
    function setup(): void { root.runSetup() }
  }

  Process {
    id: statusProc
    command: [root.helperPath, "status"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.applyStatus(text)
    }
  }

  Process {
    id: actionProc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.applyStatus(text)
    }
    onExited: {
      root.actionRunning = false
      root.pendingAction = ""
    }
  }

  Timer {
    interval: root.refreshIntervalSec * 1000
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: root.refresh()
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.glyph()
    dimmed: !root.connected && !root.connecting
    tooltipText: root.tooltip()
    onPressed: function(buttonCode) {
      if (buttonCode === Qt.RightButton) root.runSetup()
      else if (buttonCode === Qt.LeftButton) root.activate()
    }
  }
}
