import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Cloudflare WARP bar widget and panel.
//   Left click   open the panel
//   Right click  connect / disconnect (or run setup when WARP isn't ready)
Panel {
  id: root
  moduleName: "io.github.shubham-0-0-7.cloudflare-warp"
  manageIpc: false

  readonly property string helperPath: localPath("warp")
  readonly property string setupPath: localPath("setup")
  readonly property string teamPath: localPath("team")
  readonly property int refreshIntervalSec: {
    var value = Math.round(Number(setting("refreshIntervalSec", 5)))
    return isNaN(value) ? 5 : Math.max(2, Math.min(3600, value))
  }
  readonly property int outputLimit: 65536
  readonly property int splitPreviewCount: 6

  // Last data reported by the helper; see the header of ./warp.
  property var info: ({})
  property string warpStatus: "Unknown"
  property string warpReason: ""
  property bool actionRunning: false
  property string pendingAction: ""
  property string pendingValue: ""
  property string errorMessage: ""
  property string actionError: ""
  property bool showAllSplit: false

  readonly property bool connected: warpStatus === "Connected"
  readonly property bool connecting: warpStatus === "Connecting" || pendingAction === "connect"
  readonly property bool disconnecting: pendingAction === "disconnect"
  readonly property bool switchOn: pendingAction === "connect" ? true : (pendingAction === "disconnect" ? false : (connected || warpStatus === "Connecting"))
  readonly property bool ready: warpStatus === "Connected" || warpStatus === "Connecting" || warpStatus === "Disconnected"
  readonly property bool needsSetup: warpStatus === "NotInstalled" || warpStatus === "ServiceStopped" || warpStatus === "Unregistered"

  readonly property var account: info && info.account ? info.account : ({})
  readonly property string organization: String(account.organization || "")
  readonly property bool zeroTrust: organization !== ""
  readonly property string mode: pendingAction === "mode" ? pendingValue : String(info.mode || "")
  readonly property var tunnel: info && info.tunnel ? info.tunnel : null
  readonly property var vnets: info && info.vnets instanceof Array ? info.vnets : []
  readonly property string activeVnet: pendingAction === "vnet" ? pendingValue : String(info.activeVnet || "")
  readonly property var localNetwork: info && info.localNetwork ? info.localNetwork : ({})
  readonly property var split: info && info.split ? info.split : ({})
  readonly property var splitEntries: split.entries instanceof Array ? split.entries : []
  readonly property var visibleSplitEntries: showAllSplit ? splitEntries : splitEntries.slice(0, splitPreviewCount)

  readonly property var modeChoices: {
    var list = ["warp", "warp+doh", "doh", "tunnel_only", "proxy"]
    if (root.mode !== "" && list.indexOf(root.mode) < 0 && modeNames[root.mode] !== undefined) list.push(root.mode)
    return list
  }
  readonly property var modeNames: ({
    "warp": "WARP",
    "warp+doh": "WARP + DoH",
    "warp+dot": "WARP + DoT",
    "doh": "DNS only (DoH)",
    "dot": "DNS only (DoT)",
    "tunnel_only": "Tunnel only",
    "proxy": "Local proxy"
  })

  readonly property color foreground: bar ? bar.foreground : Commons.Color.foreground
  readonly property color urgent: bar ? bar.urgent : Commons.Color.urgent
  readonly property color dim: Qt.darker(foreground, 1.55)
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family
  readonly property color hoverFill: bar ? Style.hoverFillFor(bar.foreground, Commons.Color.accent) : "transparent"
  readonly property color selectedFill: bar ? Style.selectedFillFor(bar.foreground, Commons.Color.accent) : "transparent"

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  // ---- helpers ---------------------------------------------------------------

  function localPath(name) {
    return decodeURIComponent(String(Qt.resolvedUrl(name)).replace(/^file:\/\//, ""))
  }

  function shellQuote(value) {
    return "'" + String(value).replace(/'/g, "'\\''") + "'"
  }

  function glyph(code) {
    return String.fromCodePoint(code)
  }

  function statusGlyph() {
    if (connecting || disconnecting) return glyph(0xF063F)          // cloud-sync
    if (connected) return glyph(0xF015F)                              // cloud
    if (warpStatus === "Disconnected") return glyph(0xF0163)          // cloud-outline
    if (needsSetup) return glyph(0xF0164)                             // cloud-off-outline
    if (warpStatus === "Error") return glyph(0xF09E0)                 // cloud-alert
    return glyph(0xF0A39)                                             // cloud-question
  }

  function statusLabel() {
    if (connecting) return strings.t("status.connecting")
    if (disconnecting) return strings.t("status.disconnecting")
    switch (warpStatus) {
    case "Connected": return strings.t("status.connected")
    case "Disconnected": return strings.t("status.disconnected")
    case "NotInstalled": return strings.t("status.notInstalled")
    case "ServiceStopped": return strings.t("status.serviceStopped")
    case "Unregistered": return strings.t("status.unregistered")
    case "Error": return strings.t("status.error")
    case "Unknown": return strings.t("status.checking")
    default: return humanize(warpStatus)
    }
  }

  function heroMeta() {
    var parts = [statusLabel()]
    if (connected && tunnel) {
      if (tunnel.colo) parts.push(String(tunnel.colo))
      if (typeof tunnel.latencyMs === "number")
        parts.push(strings.t("unit.ms").arg(Commons.I18n.formatNumber(tunnel.latencyMs, 0)))
    }
    return parts.join(" · ")
  }

  function barTooltip() {
    if (needsSetup) return strings.t("tooltip.setup")
    return "WARP · " + statusLabel() + "\n" + strings.t("tooltip.hint")
  }

  function humanize(value) {
    return String(value || "").replace(/([a-z])([A-Z])/g, "$1 $2").replace(/_/g, " ")
  }

  function accountLabel() {
    if (zeroTrust) return strings.t("account.zeroTrust").arg(organization)
    var type = String(account.type || "").toLowerCase()
    if (type === "free") return strings.t("account.free")
    if (type === "limited" || type === "unlimited" || type === "plus") return strings.t("account.plus")
    return humanize(account.type)
  }

  function networkLabel() {
    if (!connected) return "—"
    if (warpReason === "NetworkHealthy") return strings.t("network.healthy")
    if (warpReason === "NetworkDegraded") return strings.t("network.degraded")
    return warpReason ? humanize(warpReason) : "—"
  }

  function formatBytes(value) {
    if (typeof value !== "number" || value < 0) return "—"
    var units = ["B", "KB", "MB", "GB", "TB"]
    var i = 0
    while (value >= 1024 && i < units.length - 1) { value /= 1024; i++ }
    return Commons.I18n.formatNumber(value, i === 0 ? 0 : 1) + " " + units[i]
  }

  function modeDescription(name) {
    return strings.t("mode." + name)
  }

  // ---- processes ------------------------------------------------------------

  function parseJson(text) {
    var parsed = JSON.parse(String(text || "").slice(0, root.outputLimit).trim())
    if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) throw new Error("not an object")
    return parsed
  }

  function applyStatus(text, full) {
    try {
      var parsed = parseJson(text)
      var status = String(parsed.status || "Unknown")
      root.warpStatus = /^[A-Za-z]{1,40}$/.test(status) ? status : "Unknown"
      root.warpReason = String(parsed.reason || "").slice(0, 200)
      if (full) root.info = parsed
      else if (!parsed.registered) root.info = ({})
      root.errorMessage = ""
    } catch (error) {
      root.warpStatus = "Error"
      root.warpReason = ""
    }
  }

  function refresh() {
    if (root.actionRunning) return
    if (root.opened) {
      if (!infoProc.running) infoProc.running = true
    } else if (!statusProc.running) {
      statusProc.running = true
    }
  }

  function runAction(action, value) {
    if (root.actionRunning) return
    root.actionRunning = true
    root.pendingAction = action
    root.pendingValue = value || ""
    root.actionError = ""
    var args = [root.helperPath, action]
    if (value !== undefined && value !== "") args.push(value)
    actionProc.reset()
    actionProc.command = args
    actionProc.running = true
  }

  function runTerminal(path) {
    root.close()
    if (root.bar)
      root.bar.run("omarchy-launch-floating-terminal-with-presentation " + root.shellQuote(path))
  }

  function runSetup() { runTerminal(root.setupPath) }
  function runTeam() { runTerminal(root.teamPath) }

  function quickToggle() {
    if (root.actionRunning) return
    if (root.needsSetup) root.runSetup()
    else if (root.switchOn) root.runAction("disconnect")
    else if (root.warpStatus === "Disconnected") root.runAction("connect")
    else root.refresh()
  }

  function chooseMode(name) {
    if (name !== root.mode) root.runAction("mode", name)
  }

  function chooseVnet(id) {
    if (id !== root.activeVnet) root.runAction("vnet", id)
  }

  onOpenedChanged: if (opened) { showAllSplit = false; refresh() }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  ShellIpc {
    target: "io.github.shubham-0-0-7.cloudflare-warp"

    function refresh(): void { root.refresh() }
    function toggle(): void { root.quickToggle() }
    function open(): void { root.open() }
    function close(): void { root.close() }
    function setup(): void { root.runSetup() }
  }

  Process {
    id: statusProc
    command: [root.helperPath, "status"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.applyStatus(text, false)
    }
  }

  Process {
    id: infoProc
    command: [root.helperPath, "info"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.applyStatus(text, true)
    }
  }

  Process {
    id: actionProc
    property string out: ""
    property string err: ""
    property int exitCode: -1
    property bool outDone: false
    property bool errDone: false
    property bool exited: false

    function reset() {
      out = ""; err = ""; exitCode = -1
      outDone = false; errDone = false; exited = false
    }

    // Runs once the process has exited and both streams are collected.
    function finish() {
      if (!exited || !outDone || !errDone) return
      if (exitCode === 0) {
        var full = root.pendingAction === "mode" || root.pendingAction === "vnet" || root.pendingAction === "local-network"
        root.applyStatus(out, full)
      } else {
        root.actionError = err.trim().slice(0, 300) || strings.t("error.action")
      }
      reset()
      root.actionRunning = false
      root.pendingAction = ""
      root.pendingValue = ""
      root.refresh()
    }

    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: { actionProc.out = String(text || ""); actionProc.outDone = true; actionProc.finish() }
    }
    stderr: StdioCollector {
      waitForEnd: true
      onStreamFinished: { actionProc.err = String(text || ""); actionProc.errDone = true; actionProc.finish() }
    }
    onExited: function(code) {
      actionProc.exitCode = code
      actionProc.exited = true
      actionProc.finish()
    }
  }

  Timer {
    interval: root.opened ? 2000 : root.refreshIntervalSec * 1000
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: root.refresh()
  }

  // ---- bar icon -------------------------------------------------------------

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.statusGlyph()
    dimmed: !root.connected && !root.connecting
    tooltipText: root.opened ? "" : root.barTooltip()
    onPressed: function(buttonCode) {
      if (buttonCode === Qt.RightButton) root.quickToggle()
      else if (buttonCode === Qt.LeftButton) root.toggle()
    }
  }

  // ---- reusable rows --------------------------------------------------------

  component PlainText: Text {
    textFormat: Text.PlainText
    color: root.foreground
    font.family: root.fontFamily
    font.pixelSize: Style.font.body
    elide: Text.ElideRight
  }

  component InfoRow: Item {
    property string label: ""
    property string value: ""
    width: parent ? parent.width : 0
    implicitHeight: Math.max(labelText.implicitHeight, valueText.implicitHeight)

    PlainText {
      id: labelText
      anchors.left: parent.left
      anchors.leftMargin: Style.space(6)
      text: parent.label
      color: root.dim
      width: parent.width * 0.4
    }
    PlainText {
      id: valueText
      anchors.right: parent.right
      anchors.rightMargin: Style.space(6)
      horizontalAlignment: Text.AlignRight
      text: parent.value
      width: parent.width * 0.6 - Style.space(12)
    }
  }

  component ChoiceRow: CursorSurface {
    id: choice
    property string glyphText: ""
    property string title: ""
    property string subtitle: ""
    property bool selected: false
    property bool busy: false
    property bool clickable: true
    signal activated()

    width: parent ? parent.width : 0
    current: selected
    foreground: root.foreground
    fill: root.hoverFill
    currentFill: root.selectedFill
    implicitHeight: choiceInner.implicitHeight + Style.spacing.xl

    Row {
      id: choiceInner
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      anchors.leftMargin: Style.space(8)
      anchors.rightMargin: Style.space(8)
      spacing: Style.space(10)

      PlainText {
        id: choiceGlyph
        text: choice.glyphText
        color: choice.selected ? root.foreground : root.dim
        width: Style.space(20)
        horizontalAlignment: Text.AlignHCenter
        anchors.verticalCenter: parent.verticalCenter
        opacity: choice.busy ? 0.4 : 1
        Behavior on opacity { NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }
      }

      Column {
        width: parent.width - choiceGlyph.width - parent.spacing
        anchors.verticalCenter: parent.verticalCenter
        spacing: Style.space(2)

        PlainText {
          width: parent.width
          text: choice.title
          font.bold: choice.selected
        }
        PlainText {
          width: parent.width
          visible: text !== ""
          text: choice.subtitle
          color: root.dim
          font.pixelSize: Style.font.bodySmall
        }
      }
    }

    MouseArea {
      anchors.fill: parent
      enabled: choice.clickable
      hoverEnabled: true
      cursorShape: choice.clickable ? Qt.PointingHandCursor : Qt.ArrowCursor
      onClicked: choice.activated()
    }
  }

  component Section: Column {
    property string title: ""
    default property alias rows: rowsColumn.children
    width: parent ? parent.width : 0
    spacing: Style.space(8)

    PanelSectionHeader {
      text: parent.title
      foreground: root.foreground
      fontFamily: root.fontFamily
    }
    Column {
      id: rowsColumn
      width: parent.width
      spacing: Style.space(4)
    }
  }

  // ---- panel ----------------------------------------------------------------

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: panel.loadedContent
    contentWidth: panel.fittedContentWidth(Style.space(380))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight, Style.space(560))

    content: PanelKeyCatcher {
      id: keyCatcher
      implicitHeight: column.implicitHeight
      anchors.fill: parent
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }
      onMoveRequested: function(dx, dy) {
        panelFlick.contentY = Math.max(0, Math.min(panelFlick.contentHeight - panelFlick.height, panelFlick.contentY + dy * Style.space(40)))
      }
      onTextKey: function(t) {
        if (t === "t" || t === "T" || t === " ") root.quickToggle()
      }

      Flickable {
        id: panelFlick
        anchors.fill: parent
        contentWidth: width
        contentHeight: column.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        interactive: contentHeight > height
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        Column {
          id: column
          width: panelFlick.width
          spacing: Style.space(12)

          // Header: status and the on/off switch.
          PanelHero {
            id: hero
            width: parent.width
            title: root.zeroTrust ? root.organization : "Cloudflare WARP"
            meta: root.heroMeta()
            foreground: root.foreground
            fontFamily: root.fontFamily
            iconOpacity: root.connected ? 1.0 : 0.5
            iconComponent: Component {
              Text {
                textFormat: Text.PlainText
                text: root.statusGlyph()
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.display
              }
            }
            trailingControl: Component {
              ToggleSwitch {
                id: powerSwitch
                visible: root.ready
                checked: root.switchOn
                busy: root.actionRunning && (root.pendingAction === "connect" || root.pendingAction === "disconnect")
                foreground: root.foreground
                onToggled: root.quickToggle()

                PanelToolTip {
                  visible: powerSwitch.containsMouse
                  text: root.switchOn ? strings.t("action.disconnect") : strings.t("action.connect")
                  fontFamily: root.fontFamily
                }
              }
            }
          }

          PlainText {
            visible: root.actionError !== ""
            width: parent.width
            text: root.actionError
            color: root.urgent
            font.pixelSize: Style.font.bodySmall
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
          }

          // One-click setup when WARP isn't ready.
          Column {
            visible: root.needsSetup || root.warpStatus === "Error"
            width: parent.width
            spacing: Style.space(10)

            PlainText {
              width: parent.width
              text: strings.t("setup." + (root.needsSetup ? root.warpStatus : "Error"))
              color: root.dim
              wrapMode: Text.WordWrap
              elide: Text.ElideNone
            }

            Button {
              width: parent.width
              bordered: true
              iconText: root.glyph(0xF0162)   // cloud-download
              text: root.warpStatus === "Error" ? strings.t("setup.repairButton") : strings.t("setup.button")
              foreground: root.foreground
              fontFamily: root.fontFamily
              onClicked: root.runSetup()
            }
          }

          // Details.
          Column {
            visible: root.ready && root.info.registered === true
            width: parent.width
            spacing: Style.space(6)

            InfoRow { label: strings.t("info.account"); value: root.accountLabel() }
            InfoRow { label: strings.t("info.mode"); value: root.modeNames[root.mode] || root.humanize(root.mode) || "—" }
            InfoRow { label: strings.t("info.network"); value: root.networkLabel() }
            InfoRow {
              label: strings.t("info.protocol")
              value: root.tunnel && root.tunnel.protocol ? root.tunnel.protocol : "—"
            }
            InfoRow {
              label: strings.t("info.traffic")
              value: root.tunnel
                ? "↑ " + root.formatBytes(root.tunnel.sent) + "   ↓ " + root.formatBytes(root.tunnel.received)
                : "—"
            }
          }

          // Mode.
          Section {
            visible: root.ready && root.info.registered === true && root.info.modeSwitchAllowed !== false
            title: strings.t("section.mode")

            Repeater {
              model: root.modeChoices
              ChoiceRow {
                required property string modelData
                glyphText: root.glyph(modelData === root.mode ? 0xF043E : 0xF043D)   // radiobox marked / blank
                title: root.modeNames[modelData] || modelData
                subtitle: root.modeDescription(modelData)
                selected: modelData === root.mode
                busy: root.pendingAction === "mode" && root.pendingValue === modelData
                clickable: !root.actionRunning
                onActivated: root.chooseMode(modelData)
              }
            }
          }

          // Virtual networks (Zero Trust).
          Section {
            visible: root.ready && root.vnets.length > 0
            title: strings.t("section.vnets")

            Repeater {
              model: root.vnets
              ChoiceRow {
                required property var modelData
                readonly property string vnetId: String(modelData.id || "")
                glyphText: root.glyph(vnetId === root.activeVnet ? 0xF043E : 0xF043D)
                title: String(modelData.name || vnetId) + (modelData.default === true ? " " + strings.t("vnet.default") : "")
                subtitle: String(modelData.description || "")
                selected: vnetId === root.activeVnet
                clickable: !root.actionRunning
                onActivated: root.chooseVnet(vnetId)
              }
            }
          }

          // Local network access (Zero Trust).
          Section {
            visible: root.ready && root.localNetwork.available === true
            title: strings.t("section.localNetwork")

            ChoiceRow {
              glyphText: root.glyph(0xF0318)   // lan
              title: strings.t("local.title")
              subtitle: root.localNetwork.allowed === true ? strings.t("local.on") : strings.t("local.off")
              selected: root.localNetwork.allowed === true
              clickable: !root.actionRunning
              onActivated: root.runAction("local-network", root.localNetwork.allowed === true ? "off" : "on")
            }
          }

          // Split tunnel.
          Section {
            visible: root.ready && root.splitEntries.length > 0
            title: root.split.mode === "include" ? strings.t("section.splitInclude") : strings.t("section.splitExclude")

            Repeater {
              model: root.visibleSplitEntries
              ChoiceRow {
                required property var modelData
                glyphText: root.glyph(modelData.kind === "host" ? 0xF059F : 0xF0A60)   // web / ip-network
                title: String(modelData.value || "")
                subtitle: String(modelData.description || "")
                clickable: false
              }
            }

            Button {
              visible: root.splitEntries.length > root.splitPreviewCount
              width: parent.width
              text: root.showAllSplit
                ? strings.t("split.showLess")
                : strings.tn("split.showAll", root.splitEntries.length).arg(Commons.I18n.formatNumber(root.splitEntries.length))
              foreground: root.foreground
              fontFamily: root.fontFamily
              onClicked: root.showAllSplit = !root.showAllSplit
            }
          }

          PanelSeparator {
            visible: root.info.installed === true
            foreground: root.foreground
          }

          // Footer actions.
          Column {
            visible: root.info.installed === true || root.ready
            width: parent.width
            spacing: Style.space(6)

            Button {
              width: parent.width
              bordered: true
              leftAlign: true
              iconText: root.glyph(0xF0849)   // account-group
              text: root.zeroTrust ? strings.t("action.changeTeam") : strings.t("action.joinTeam")
              foreground: root.foreground
              fontFamily: root.fontFamily
              onClicked: root.runTeam()
            }

            Button {
              width: parent.width
              bordered: true
              leftAlign: true
              iconText: root.glyph(0xF06B0)   // update
              text: strings.t("action.update")
              foreground: root.foreground
              fontFamily: root.fontFamily
              onClicked: root.runSetup()
            }
          }
        }
      }
    }
  }
}
