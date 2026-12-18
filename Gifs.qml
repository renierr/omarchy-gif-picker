import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "GifModel.js" as GifModel

// GIF search overlay. Opened with `omarchy-shell shell toggle cody.gifs`.
// All network access and pasting happens in bin/gif-picker; this file only
// shows what that script returns, after GifModel.parseResults validated it.
Item {
  id: root

  property var shell: null
  property var manifest: null

  readonly property string backend: decodeURIComponent(Qt.resolvedUrl("bin/gif-picker").toString().replace(/^file:\/\//, ""))

  property bool opened: false
  property string filterText: ""
  property int selectedIndex: 0
  property bool cursorActive: false
  property var results: []
  property bool loading: false
  property string errorCode: ""
  property var status: GifModel.parseStatus("{}")
  property bool statusLoaded: false
  property string notice: ""
  property bool pickReadySource: false

  readonly property string provider: status.provider
  readonly property bool providerReady: status.ready[provider] === true

  property color background: Commons.Color.menu.background
  property color foreground: Commons.Color.menu.text
  property color border: Commons.Color.menu.border
  property var borderSpec: Border.surfaceSpec("menu", "border", border, Math.max(1, Style.space(2)))
  property color scrim: Commons.Color.menu.scrim
  property color selectedBackground: Commons.Color.menu.selectedBackground
  property color selectedText: Commons.Color.menu.selectedText
  readonly property int cornerRadius: Style.cornerRadius
  property string fontFamily: Style.font.menuFamily
  property int contentMargin: Style.spacing.panelPadding
  property int headerHeight: Math.max(Style.space(34), Style.font.title + Style.spacing.controlPaddingY * 2)
  property int footerHeight: Style.font.caption + Style.spacing.md
  property int contentSpacing: Style.spacing.md
  property int cardWidth: Math.min(Style.space(680), panel.width - Style.gapsOut * 2)
  property int cardHeight: Math.min(Style.space(600), panel.height - Style.gapsOut * 2)

  property int columns: 4
  property int cellWidth: Math.max(1, Math.floor(resultGrid.width / columns))
  property int cellHeight: Math.round(cellWidth * 0.75)

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  function open(payloadJson) {
    root.opened = true
    root.filterText = ""
    root.selectedIndex = 0
    root.cursorActive = false
    root.notice = ""
    root.pickReadySource = true
    root.refreshStatus()
    Qt.callLater(function() { keyCatcher.forceActiveFocus() })
  }

  function close() {
    root.opened = false
    searchDelay.stop()
  }

  function dismiss() {
    root.close()
    if (root.shell && typeof root.shell.hide === "function")
      root.shell.hide((root.manifest && root.manifest.id) || "cody.gifs")
  }

  function toggle() {
    if (root.opened) root.dismiss()
    else root.open("{}")
  }

  function run(proc, args) {
    proc.running = false
    proc.command = [root.backend].concat(args)
    Qt.callLater(function() { proc.running = true })
  }

  function refreshStatus() { run(statusProc, ["status"]) }

  function search() {
    if (!root.opened) return
    if (!root.providerReady) { root.results = []; root.loading = false; return }
    root.loading = true
    run(searchProc, ["search", root.filterText])
  }

  function onStatus(raw) {
    var providerChanged = root.status.provider !== GifModel.parseStatus(raw).provider
    root.status = GifModel.parseStatus(raw)
    root.statusLoaded = true
    // On open, skip a source that isn't set up yet when another one is.
    if (root.pickReadySource) {
      root.pickReadySource = false
      var ready = GifModel.firstReady(root.status)
      if (ready && ready !== root.provider) { root.setOption("provider", ready); return }
    }
    if (providerChanged || root.results.length === 0) { root.results = []; root.search() }
  }

  function onResults(raw) {
    var r = GifModel.parseResults(raw)
    // A slower, older search finishing late must not replace the current one.
    if (r.query !== root.filterText.slice(0, 100) || r.provider !== root.provider) return
    root.loading = false
    root.errorCode = r.error
    root.results = r.items
    root.selectedIndex = 0
    root.cursorActive = r.items.length > 0
    pointerGate.reset()
    if (r.items.length > 0) Qt.callLater(function() { resultGrid.positionViewAtBeginning() })
  }

  function setFilter(next) {
    root.filterText = next.slice(0, 100)
    searchDelay.restart()
  }

  function setOption(key, value) {
    run(setProc, ["set", key, String(value)])
  }

  function switchProvider(delta) {
    root.results = []
    root.errorCode = ""
    setOption("provider", GifModel.nextProvider(root.provider, delta))
  }

  function select(delta) {
    var count = root.results.length
    if (count === 0) return
    pointerGate.reset()
    if (!cursorActive) { cursorActive = true; selectedIndex = delta < 0 ? count - 1 : 0 }
    else selectedIndex = Math.max(0, Math.min(count - 1, selectedIndex + delta))
    resultGrid.positionViewAtIndex(selectedIndex, GridView.Contain)
  }

  // Opens (or copies) the page where the current source's key is made, or
  // the local GIF folder. The targets are fixed in bin/gif-picker.
  function openSignup(copy) {
    var args = ["signup", root.provider]
    if (copy) args.push("--copy")
    else root.dismiss()
    Quickshell.execDetached([root.backend].concat(args))
  }

  function activateIndex(index) {
    if (index < 0 || index >= root.results.length) return
    var url = root.results[index].url
    root.dismiss()
    Quickshell.execDetached([root.backend, "insert", url])
  }

  Timer {
    id: searchDelay
    interval: 400
    onTriggered: root.search()
  }

  Process {
    id: statusProc
    stdout: StdioCollector { onStreamFinished: root.onStatus(text) }
  }

  Process {
    id: searchProc
    stdout: StdioCollector { onStreamFinished: root.onResults(text) }
  }

  Process {
    id: setProc
    onExited: function(exitCode) {
      if (exitCode === 0 && root.notice === "saving-key") root.notice = "key-saved"
      else if (exitCode !== 0 && root.notice === "saving-key") root.notice = "key-invalid"
      root.refreshStatus()
    }
  }

  PointerMoveGate {
    id: pointerGate
    referenceItem: card
  }

  component Label: Text {
    textFormat: Text.PlainText
    color: root.foreground
    font.family: root.fontFamily
    font.pixelSize: Style.font.body
    wrapMode: Text.WordWrap
  }

  OverlayWindow {
    id: panel
    shown: root.opened
    WlrLayershell.namespace: "cody-gifs"

    Rectangle { anchors.fill: parent; color: root.scrim }

    MouseArea { anchors.fill: parent; onClicked: root.dismiss() }

    BorderSurface {
      id: card
      width: root.cardWidth
      height: root.cardHeight
      radius: root.cornerRadius
      anchors.centerIn: parent
      color: root.background
      borderSpec: root.borderSpec
      padding: root.contentMargin

      MouseArea { anchors.fill: parent; onClicked: {} }

      Item {
        id: keyCatcher
        anchors.fill: parent
        focus: true

        Keys.priority: Keys.BeforeItem
        Keys.onPressed: function(event) {
          var ctrl = (event.modifiers & Qt.ControlModifier) !== 0
          if (event.key === Qt.Key_Escape) {
            if (root.filterText) root.setFilter("")
            else root.dismiss()
          } else if (event.key === Qt.Key_Tab) {
            root.switchProvider(1)
          } else if (event.key === Qt.Key_Backtab) {
            root.switchProvider(-1)
          } else if (ctrl && event.key === Qt.Key_L) {
            root.setOption("mode", root.status.mode === "link" ? "file" : "link")
          } else if (ctrl && event.key === Qt.Key_E) {
            root.setOption("enter", !root.status.enter)
          } else if (ctrl && event.key === Qt.Key_O && !root.providerReady) {
            root.openSignup(false)
          } else if (ctrl && event.key === Qt.Key_C && !root.providerReady) {
            root.openSignup(true)
            root.notice = "copied"
          } else if (ctrl && event.key === Qt.Key_V && !root.providerReady && root.provider !== "local") {
            root.notice = "saving-key"
            root.run(setProc, ["key-from-clipboard", root.provider])
          } else if (Util.editsFilter(event, root.filterText)) {
            root.setFilter(Util.editedFilter(event, root.filterText))
          } else if (Util.readingKey(event) === Qt.Key_Left) {
            root.select(-1)
          } else if (Util.readingKey(event) === Qt.Key_Right) {
            root.select(1)
          } else if (event.key === Qt.Key_Up) {
            root.select(-root.columns)
          } else if (event.key === Qt.Key_Down) {
            root.select(root.columns)
          } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            if (searchDelay.running) { searchDelay.stop(); root.search() }
            else if (root.cursorActive) root.activateIndex(root.selectedIndex)
          } else if (!ctrl && event.text && event.text.length === 1 && event.text.charCodeAt(0) >= 32 && event.text.charCodeAt(0) !== 127) {
            root.setFilter(root.filterText + event.text)
          } else {
            return
          }
          event.accepted = true
        }
      }

      Column {
        anchors.fill: parent
        anchors.topMargin: card.contentTopInset
        anchors.rightMargin: card.contentRightInset
        anchors.bottomMargin: card.contentBottomInset
        anchors.leftMargin: card.contentLeftInset
        spacing: root.contentSpacing

        Item {
          width: parent.width
          height: root.headerHeight

          Label {
            anchors.left: parent.left
            anchors.right: providerTag.left
            anchors.rightMargin: root.contentSpacing
            anchors.verticalCenter: parent.verticalCenter
            text: root.filterText || strings.t("search").arg(GifModel.providerLabel(root.provider))
            opacity: root.filterText ? 1 : 0.58
            font.pixelSize: Style.font.heading
            wrapMode: Text.NoWrap
            elide: Text.ElideRight
          }

          Label {
            id: providerTag
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: GifModel.providerLabel(root.provider)
            font.bold: true
            wrapMode: Text.NoWrap
          }
        }

        Item {
          id: body
          width: parent.width
          height: parent.height - root.headerHeight - root.footerHeight - root.contentSpacing * 2

          GridView {
            id: resultGrid
            anchors.fill: parent
            visible: root.providerReady
            model: root.results
            clip: true
            cellWidth: root.cellWidth
            cellHeight: root.cellHeight
            boundsBehavior: Flickable.StopAtBounds

            delegate: Item {
              required property int index
              required property var modelData
              readonly property bool hasCursor: root.cursorActive && index === root.selectedIndex

              width: root.cellWidth
              height: root.cellHeight

              Rectangle {
                anchors.fill: parent
                anchors.margins: Style.space(3)
                radius: root.cornerRadius
                color: Qt.alpha(root.foreground, 0.06)
                border.width: parent.hasCursor ? Math.max(2, Style.space(3)) : 0
                border.color: root.selectedBackground
                clip: true

                AnimatedImage {
                  anchors.fill: parent
                  anchors.margins: parent.border.width
                  source: modelData.preview
                  asynchronous: true
                  cache: true
                  fillMode: Image.PreserveAspectCrop
                  playing: root.opened && status === AnimatedImage.Ready
                }
              }

              MouseArea {
                id: cellMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onPositionChanged: function(mouse) {
                  if (!pointerGate.moved(cellMouse, mouse)) return
                  root.cursorActive = true
                  root.selectedIndex = index
                }
                onClicked: root.activateIndex(index)
              }
            }
          }

          // Empty, loading and error states.
          Label {
            anchors.centerIn: parent
            width: parent.width - root.contentMargin * 2
            horizontalAlignment: Text.AlignHCenter
            visible: root.providerReady && root.results.length === 0
            opacity: 0.7
            font.pixelSize: Style.font.title
            text: root.loading ? strings.t("loading")
              : root.errorCode === "request-failed" ? strings.t("error")
              : strings.t("noMatches").arg(root.filterText)
          }

          // Setup guide for a source that isn't ready yet.
          Flickable {
            anchors.fill: parent
            visible: root.statusLoaded && !root.providerReady
            contentHeight: guide.implicitHeight
            clip: true

            Column {
              id: guide
              width: parent.width
              spacing: Style.spacing.md

              Label {
                width: parent.width
                visible: root.filterText !== ""
                font.bold: true
                color: root.selectedText
                text: strings.t("setup.needsKey").arg(root.filterText).arg(GifModel.providerLabel(root.provider))
              }

              Label {
                width: parent.width
                font.pixelSize: Style.font.title
                font.bold: true
                text: root.provider === "local" ? strings.t("setup.local.title") : strings.t("setup.title").arg(GifModel.providerLabel(root.provider))
              }
              Rectangle {
                id: signupLink
                width: Math.min(parent.width, linkText.implicitWidth + Style.spacing.md * 2)
                height: linkText.implicitHeight + Style.spacing.controlPaddingY * 2
                radius: root.cornerRadius
                color: linkMouse.containsMouse ? root.selectedBackground : Qt.alpha(root.selectedBackground, 0.25)

                Label {
                  id: linkText
                  anchors.centerIn: parent
                  width: Math.min(implicitWidth, parent.parent.width - Style.spacing.md * 2)
                  wrapMode: Text.NoWrap
                  elide: Text.ElideRight
                  font.bold: true
                  color: linkMouse.containsMouse ? root.selectedText : root.foreground
                  text: (root.provider === "giphy" ? strings.t("setup.open").arg("developers.giphy.com")
                    : root.provider === "klipy" ? strings.t("setup.open").arg("partner.klipy.com")
                    : strings.t("setup.openFolder"))
                }

                MouseArea {
                  id: linkMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  acceptedButtons: Qt.LeftButton | Qt.RightButton
                  cursorShape: Qt.PointingHandCursor
                  onClicked: function(mouse) {
                    if (mouse.button === Qt.RightButton) { root.openSignup(true); root.notice = "copied" }
                    else root.openSignup(false)
                  }
                }
              }
              Label {
                width: parent.width
                opacity: 0.6
                text: root.notice === "copied" ? strings.t("setup.copied") : strings.t("setup.linkHint")
              }
              Label {
                width: parent.width
                text: root.provider === "giphy" ? strings.t("setup.giphy")
                  : root.provider === "klipy" ? strings.t("setup.klipy")
                  : strings.t("setup.local").arg(root.status.localDir)
              }
              Label {
                width: parent.width
                visible: root.provider !== "local"
                opacity: 0.75
                text: strings.t("setup.terminal").arg(root.provider)
              }
              Label {
                width: parent.width
                visible: root.notice === "key-invalid"
                color: Commons.Color.menu.selectedText
                font.bold: true
                text: strings.t("setup.invalid")
              }
              Label {
                width: parent.width
                opacity: 0.6
                text: strings.t("setup.other")
              }
            }
          }
        }

        Label {
          width: parent.width
          height: root.footerHeight
          font.pixelSize: Style.font.caption
          opacity: 0.6
          wrapMode: Text.NoWrap
          elide: Text.ElideRight
          verticalAlignment: Text.AlignVCenter
          text: strings.t("footer")
            .arg(root.provider === "local" || root.status.mode === "file" ? strings.t("mode.file") : strings.t("mode.link"))
            .arg(root.status.enter ? strings.t("on") : strings.t("off"))
            + (root.provider === "local" ? "" : "  ·  Powered by " + GifModel.providerLabel(root.provider))
        }
      }
    }
  }
}
