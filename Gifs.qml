import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "GifModel.js" as GifModel

// GIF search overlay. Opened with `omarchy-shell shell toggle cody.gifs`.
// All network access, settings and pasting happen in bin/gif-picker; this
// file only shows what that script returns, after GifModel validated it.
Item {
  id: root

  property var shell: null
  property var manifest: null

  readonly property string backend: decodeURIComponent(Qt.resolvedUrl("bin/gif-picker").toString().replace(/^file:\/\//, ""))

  property bool opened: false
  property string view: "main"          // "main" or "settings"
  property string zone: "grid"          // where the keyboard cursor is: "fav", "recent" or "grid"
  property string filterText: ""
  property int selectedIndex: 0
  property int recentIndex: 0
  property int favIndex: 0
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
  readonly property var recent: status.recent
  readonly property bool recentVisible: view === "main" && status.showRecent && filterText === "" && recent.length > 0
  readonly property var favorites: status.favorites
  readonly property var favoriteSet: GifModel.urlSet(favorites)
  readonly property bool favVisible: view === "main" && filterText === "" && favorites.length > 0
  // Local folders have no stickers, so they always search GIFs.
  readonly property string kind: provider === "local" ? "gifs" : status.kind

  property color background: Commons.Color.menu.background
  property color foreground: Commons.Color.menu.text
  property color border: Commons.Color.menu.border
  property var borderSpec: Border.surfaceSpec("menu", "border", border, Math.max(1, Style.space(2)))
  property color scrim: Commons.Color.menu.scrim
  property color selectedBackground: Commons.Color.menu.selectedBackground
  property color selectedText: Commons.Color.menu.selectedText
  // The theme accent, as the image picker uses for its selected frame.
  property color accent: Commons.Color.accent
  readonly property int cornerRadius: Style.cornerRadius
  property string fontFamily: Style.font.menuFamily
  property int contentMargin: Style.spacing.panelPadding
  property int headerHeight: Math.max(Style.space(34), Style.font.title + Style.spacing.controlPaddingY * 2)
  property int footerHeight: Style.font.caption + Style.spacing.md
  property int contentSpacing: Style.spacing.md
  property int cardWidth: Math.min(Style.space(720), panel.width - Style.gapsOut * 2)
  property int cardHeight: Math.min(Style.space(640), panel.height - Style.gapsOut * 2)

  property int columns: 4
  property int cellWidth: Math.max(1, Math.floor(resultGrid.width / columns))
  property int cellHeight: Math.round(cellWidth * 0.75)
  property int recentHeight: Math.round(cellHeight * 0.6)

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  // Shared with SettingsView, which has no catalog of its own.
  function tr(key) { return strings.t(key) }
  function trn(key, n) { return strings.tn(key, n).arg(Commons.I18n.formatNumber(n)) }
  function optionLabel(key, value) {
    if (key === "provider") return GifModel.providerLabel(value)
    if (key === "mode") return strings.t("mode." + value)
    if (key === "kind") return strings.t("kind." + value)
    return String(value).toUpperCase()
  }

  // ── lifecycle ────────────────────────────────────────────────────────────

  function open(payloadJson) {
    root.opened = true
    root.view = "main"
    root.zone = "grid"
    root.filterText = ""
    root.selectedIndex = 0
    root.recentIndex = 0
    root.favIndex = 0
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

  // ── backend ──────────────────────────────────────────────────────────────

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
    var next = GifModel.parseStatus(raw)
    var providerChanged = root.status.provider !== next.provider
    var searchChanged = providerChanged || root.status.rating !== next.rating || root.status.kind !== next.kind
    root.status = next
    root.statusLoaded = true
    if (root.recentIndex >= root.recent.length) root.recentIndex = Math.max(0, root.recent.length - 1)
    if (root.favIndex >= root.favorites.length) root.favIndex = Math.max(0, root.favorites.length - 1)
    if (root.zone !== "grid" && root.visibleStrips().indexOf(root.zone) < 0) root.zone = "grid"
    // On open, skip a source that isn't set up yet when another one is.
    if (root.pickReadySource) {
      root.pickReadySource = false
      var ready = GifModel.firstReady(root.status)
      if (ready && ready !== root.provider) { root.setOption("provider", ready); return }
    }
    if (searchChanged || root.results.length === 0) { root.results = []; root.search() }
  }

  function onResults(raw) {
    var r = GifModel.parseResults(raw)
    // A slower, older search finishing late must not replace the current one.
    if (r.query !== root.filterText.slice(0, 100) || r.provider !== root.provider || r.kind !== root.kind) return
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
    root.zone = "grid"
    searchDelay.restart()
  }

  function setOption(key, value) { run(setProc, ["set", key, String(value)]) }

  function switchProvider(delta) {
    root.results = []
    root.errorCode = ""
    setOption("provider", GifModel.nextProvider(root.provider, delta))
  }

  function pasteKey(provider) {
    root.notice = "saving-key"
    run(setProc, ["key-from-clipboard", provider])
  }

  function removeKey(provider) {
    root.notice = ""
    run(setProc, ["key-remove", provider])
  }

  function clearFavorites() {
    root.notice = ""
    run(setProc, ["fav", "clear"])
  }

  function toggleKind() {
    if (root.provider === "local") return
    root.results = []
    setOption("kind", root.status.kind === "stickers" ? "gifs" : "stickers")
  }

  function toggleFavorite(item) {
    if (!item) return
    root.notice = root.favoriteSet[item.url] ? "fav-removed" : "fav-added"
    run(setProc, ["fav", "toggle", item.url, item.provider || root.provider, item.preview, item.title || "", item.webp || ""])
  }

  function clearRecent() {
    root.notice = ""
    run(setProc, ["recent", "clear"])
  }

  // Opens (or copies) the page where a source's key is made, or the local
  // GIF folder. The targets are fixed in bin/gif-picker.
  function openSignup(provider, copy) {
    var args = ["signup", provider]
    if (copy) { args.push("--copy"); root.notice = "copied" }
    else root.dismiss()
    Quickshell.execDetached([root.backend].concat(args))
  }

  function changeSetting(row, delta) {
    if (row.kind === "choice") setOption(row.key, GifModel.cycle(row.options, root.status[row.key], delta))
    else if (row.kind === "toggle") setOption(row.key, !root.status[row.key])
  }

  function activateSetting(row) {
    if (row.kind === "choice" || row.kind === "toggle") changeSetting(row, 1)
    else if (row.kind === "key") pasteKey(row.provider)
    else if (row.kind === "folder") openSignup("local", false)
    else if (row.key === "clearRecent") clearRecent()
    else if (row.key === "clearFavorites") clearFavorites()
  }

  function showSettings(show) {
    root.view = show ? "settings" : "main"
    root.notice = ""
    if (!show) { root.results = []; root.search() }
  }

  // ── selection ────────────────────────────────────────────────────────────

  function select(delta) {
    var count = root.results.length
    if (count === 0) return
    pointerGate.reset()
    if (!cursorActive) { cursorActive = true; selectedIndex = delta < 0 ? count - 1 : 0 }
    else selectedIndex = Math.max(0, Math.min(count - 1, selectedIndex + delta))
    resultGrid.positionViewAtIndex(selectedIndex, GridView.Contain)
  }

  // Strips above the grid that are showing, top to bottom.
  function visibleStrips() {
    var out = []
    if (root.favVisible) out.push("fav")
    if (root.recentVisible) out.push("recent")
    return out
  }

  function stripItems(z) { return z === "fav" ? root.favorites : root.recent }
  function stripIndex(z) { return z === "fav" ? root.favIndex : root.recentIndex }
  function stripView(z) { return z === "fav" ? favStrip : recentStrip }

  function enterStrip(z, index) {
    var n = stripItems(z).length
    var i = Math.max(0, Math.min(n - 1, index))
    root.zone = z
    if (z === "fav") root.favIndex = i
    else root.recentIndex = i
    stripView(z).ensure(i)
  }

  function moveUp() {
    var strips = visibleStrips()
    if (root.zone === "grid") {
      if (strips.length > 0 && (!root.cursorActive || root.selectedIndex < root.columns))
        enterStrip(strips[strips.length - 1], root.cursorActive ? root.selectedIndex : 0)
      else select(-root.columns)
    } else {
      var pos = strips.indexOf(root.zone)
      if (pos > 0) enterStrip(strips[pos - 1], stripIndex(root.zone))
    }
  }

  function moveDown() {
    if (root.zone === "grid") { select(root.columns); return }
    var strips = visibleStrips()
    var pos = strips.indexOf(root.zone)
    if (pos >= 0 && pos < strips.length - 1) { enterStrip(strips[pos + 1], stripIndex(root.zone)); return }
    var from = stripIndex(root.zone)
    root.zone = "grid"
    root.cursorActive = root.results.length > 0
    root.selectedIndex = Math.min(root.results.length - 1, Math.max(0, from))
  }

  function moveSide(delta) {
    if (root.zone === "grid") select(delta)
    else enterStrip(root.zone, stripIndex(root.zone) + delta)
  }

  function currentItem() {
    if (root.zone === "grid") return root.cursorActive ? root.results[root.selectedIndex] : null
    return stripItems(root.zone)[stripIndex(root.zone)]
  }

  // swap: send the other way than configured (Shift+Enter, Shift+click).
  function activateItem(item, swap) {
    if (!item) return
    root.dismiss()
    var args = [root.backend, "insert"]
    if (swap) args.push("--swap")
    if (item.webp) args.push("--webp", item.webp)
    Quickshell.execDetached(args.concat([item.url, item.provider || root.provider, item.preview, item.title || ""]))
  }

  function activateCurrent(swap) { activateItem(currentItem(), swap) }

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
      if (root.notice === "saving-key") root.notice = exitCode === 0 ? "key-saved" : "key-invalid"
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

  // One animated preview tile, used by the grid and the recent row.
  component GifTile: Item {
    id: tile
    property string source: ""
    property bool hasCursor: false
    property bool dimmed: false
    property bool favorite: false
    property bool fit: false
    signal hovered()
    signal activated(bool swap)
    signal favoriteToggled()

    readonly property int frame: Math.max(3, Style.space(5))

    Rectangle {
      id: tileFrame
      anchors.fill: parent
      anchors.margins: Style.space(3)
      radius: root.cornerRadius
      color: tile.hasCursor ? root.accent : Qt.alpha(root.foreground, 0.06)
      clip: true

      AnimatedImage {
        id: tileImage
        anchors.fill: parent
        anchors.margins: tile.hasCursor ? tile.frame : 0
        opacity: tile.hasCursor || !tile.dimmed ? 1 : 0.55
        source: tile.source
        asynchronous: true
        cache: true
        fillMode: tile.fit ? Image.PreserveAspectFit : Image.PreserveAspectCrop
        playing: root.opened && status === AnimatedImage.Ready
      }

      // Thin light line between frame and picture so the frame reads on any GIF.
      Rectangle {
        anchors.fill: parent
        anchors.margins: tile.frame - Math.max(1, Style.space(2))
        visible: tile.hasCursor
        color: "transparent"
        radius: Math.max(0, root.cornerRadius - tile.frame)
        border.width: Math.max(1, Style.space(2))
        border.color: root.background
      }

      // Star on favorites.
      Rectangle {
        visible: tile.favorite
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.margins: (tile.hasCursor ? tile.frame : 0) + Style.space(4)
        width: starText.implicitHeight + Style.space(4)
        height: width
        radius: width / 2
        color: Qt.alpha(root.background, 0.75)

        Text {
          id: starText
          anchors.centerIn: parent
          text: "󰓎"
          color: root.accent
          font.family: root.fontFamily
          font.pixelSize: Style.font.body
        }
      }
    }

    MouseArea {
      id: tileMouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      acceptedButtons: Qt.LeftButton | Qt.RightButton
      onPositionChanged: function(mouse) { if (pointerGate.moved(tileMouse, mouse)) tile.hovered() }
      onClicked: function(mouse) {
        if (mouse.button === Qt.RightButton) tile.favoriteToggled()
        else tile.activated((mouse.modifiers & Qt.ShiftModifier) !== 0)
      }
    }
  }

  // A titled horizontal row of tiles: favorites or recently used.
  component Strip: Column {
    id: strip
    property string zoneName: ""
    property string title: ""
    property var items: []
    property int current: 0

    function ensure(i) { stripList.positionViewAtIndex(i, ListView.Contain) }

    width: parent ? parent.width : 0
    spacing: Style.space(4)

    Label {
      text: strip.title
      opacity: 0.6
      font.pixelSize: Style.font.caption
      font.bold: true
    }

    ListView {
      id: stripList
      width: parent.width
      height: root.recentHeight
      orientation: ListView.Horizontal
      model: strip.items
      clip: true
      boundsBehavior: Flickable.StopAtBounds

      delegate: GifTile {
        required property int index
        required property var modelData
        width: Math.round(root.recentHeight * 4 / 3)
        height: root.recentHeight
        source: modelData.preview
        hasCursor: root.zone === strip.zoneName && index === strip.current
        dimmed: root.zone === strip.zoneName
        favorite: root.favoriteSet[modelData.url] === true
        onHovered: { root.zone = strip.zoneName; if (strip.zoneName === "fav") root.favIndex = index; else root.recentIndex = index }
        onActivated: function(swap) { root.activateItem(modelData, swap) }
        onFavoriteToggled: root.toggleFavorite(modelData)
      }

      WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: function(event) {
          var delta = event.angleDelta.y || event.angleDelta.x
          stripList.contentX = Math.max(0, Math.min(stripList.contentWidth - stripList.width, stripList.contentX - delta))
        }
      }
    }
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
          if (ctrl && (event.key === Qt.Key_Comma || event.key === Qt.Key_S)) {
            root.showSettings(root.view !== "settings")
          } else if (root.view === "settings") {
            if (!root.handleSettingsKey(event, ctrl)) return
          } else if (!root.handleMainKey(event, ctrl)) {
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

        // Header: query (or settings title), source, gear.
        Item {
          width: parent.width
          height: root.headerHeight

          Label {
            anchors.left: parent.left
            anchors.right: kindTabs.visible ? kindTabs.left : providerTag.left
            anchors.rightMargin: root.contentSpacing
            anchors.verticalCenter: parent.verticalCenter
            text: root.view === "settings" ? strings.t("settings.heading")
              : (root.filterText || strings.t(root.kind === "stickers" ? "search.stickers" : "search").arg(GifModel.providerLabel(root.provider)))
            opacity: root.view === "settings" || root.filterText ? 1 : 0.58
            font.pixelSize: Style.font.heading
            wrapMode: Text.NoWrap
            elide: Text.ElideRight
          }

          Row {
            id: kindTabs
            anchors.right: providerTag.left
            anchors.rightMargin: root.contentSpacing
            anchors.verticalCenter: parent.verticalCenter
            visible: root.view === "main" && root.provider !== "local"
            spacing: Style.space(2)

            Repeater {
              model: ["gifs", "stickers"]
              delegate: Rectangle {
                required property string modelData
                readonly property bool on: root.status.kind === modelData
                width: kindText.implicitWidth + Style.spacing.md * 2
                height: kindText.implicitHeight + Style.spacing.controlPaddingY * 2
                radius: root.cornerRadius
                color: on ? root.accent : kindMouse.containsMouse ? Qt.alpha(root.accent, 0.3) : Qt.alpha(root.foreground, 0.07)

                Text {
                  id: kindText
                  anchors.centerIn: parent
                  textFormat: Text.PlainText
                  text: strings.t("kind." + parent.modelData)
                  color: parent.on ? root.background : root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.body
                  font.bold: parent.on
                }

                MouseArea {
                  id: kindMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: if (!parent.on) root.toggleKind()
                }
              }
            }
          }

          Label {
            id: providerTag
            anchors.right: gear.left
            anchors.rightMargin: root.contentSpacing
            anchors.verticalCenter: parent.verticalCenter
            visible: root.view === "main"
            text: GifModel.providerLabel(root.provider)
            font.bold: true
            wrapMode: Text.NoWrap
          }

          Rectangle {
            id: gear
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: root.headerHeight
            height: root.headerHeight
            radius: root.cornerRadius
            color: root.view === "settings" ? root.selectedBackground
              : gearMouse.containsMouse ? Qt.alpha(root.selectedBackground, 0.4) : "transparent"

            Label {
              anchors.centerIn: parent
              text: root.view === "settings" ? "󰅖" : "󰒓"
              color: root.view === "settings" ? root.selectedText : root.foreground
              font.pixelSize: Style.font.heading
            }

            MouseArea {
              id: gearMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.showSettings(root.view !== "settings")
            }
          }
        }

        // Favorites, then recently sent GIFs, while nothing is typed.
        Strip {
          id: favStrip
          visible: root.favVisible
          zoneName: "fav"
          title: strings.t("favorites")
          items: root.favorites
          current: root.favIndex
        }

        Strip {
          id: recentStrip
          visible: root.recentVisible
          zoneName: "recent"
          title: strings.t("recent")
          items: root.recent
          current: root.recentIndex
        }

        Item {
          id: body
          width: parent.width
          height: parent.height - root.headerHeight - root.footerHeight - root.contentSpacing * 2
            - (favStrip.visible ? favStrip.height + root.contentSpacing : 0)
            - (recentStrip.visible ? recentStrip.height + root.contentSpacing : 0)

          SettingsView {
            id: settingsView
            anchors.fill: parent
            visible: root.view === "settings"
            host: root
          }

          GridView {
            id: resultGrid
            anchors.fill: parent
            visible: root.view === "main" && root.providerReady
            model: root.results
            clip: true
            cellWidth: root.cellWidth
            cellHeight: root.cellHeight
            boundsBehavior: Flickable.StopAtBounds

            delegate: GifTile {
              required property int index
              required property var modelData
              width: root.cellWidth
              height: root.cellHeight
              source: modelData.preview
              hasCursor: root.zone === "grid" && root.cursorActive && index === root.selectedIndex
              dimmed: root.zone === "grid" && root.cursorActive
              favorite: root.favoriteSet[modelData.url] === true
              fit: root.kind === "stickers"
              onHovered: { root.zone = "grid"; root.cursorActive = true; root.selectedIndex = index }
              onFavoriteToggled: root.toggleFavorite(modelData)
              onActivated: function(swap) { root.activateItem(modelData, swap) }
            }
          }

          // Empty, loading and error states.
          Label {
            anchors.centerIn: parent
            width: parent.width - root.contentMargin * 2
            horizontalAlignment: Text.AlignHCenter
            visible: root.view === "main" && root.providerReady && root.results.length === 0
            opacity: 0.7
            font.pixelSize: Style.font.title
            text: root.loading ? strings.t("loading")
              : root.errorCode === "request-failed" ? strings.t("error")
              : strings.t("noMatches").arg(root.filterText)
          }

          // Setup guide for a source that isn't ready yet.
          Flickable {
            anchors.fill: parent
            visible: root.view === "main" && root.statusLoaded && !root.providerReady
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
                width: Math.min(parent.width, linkText.implicitWidth + Style.spacing.md * 2)
                height: linkText.implicitHeight + Style.spacing.controlPaddingY * 2
                radius: root.cornerRadius
                color: linkMouse.containsMouse ? root.selectedBackground : Qt.alpha(root.selectedBackground, 0.25)

                Label {
                  id: linkText
                  anchors.centerIn: parent
                  wrapMode: Text.NoWrap
                  font.bold: true
                  color: linkMouse.containsMouse ? root.selectedText : root.foreground
                  text: root.provider === "giphy" ? strings.t("setup.open").arg("developers.giphy.com")
                    : root.provider === "klipy" ? strings.t("setup.open").arg("partner.klipy.com")
                    : strings.t("setup.openFolder")
                }

                MouseArea {
                  id: linkMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  acceptedButtons: Qt.LeftButton | Qt.RightButton
                  cursorShape: Qt.PointingHandCursor
                  onClicked: function(mouse) { root.openSignup(root.provider, mouse.button === Qt.RightButton) }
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
                color: root.selectedText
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

        Item {
          width: parent.width
          height: root.footerHeight

        Label {
          anchors.left: parent.left
          anchors.right: poweredBy.left
          anchors.rightMargin: root.contentSpacing
          height: root.footerHeight
          font.pixelSize: Style.font.caption
          opacity: root.notice !== "" && root.notice !== "saving-key" ? 1 : 0.6
          font.bold: opacity === 1
          wrapMode: Text.NoWrap
          elide: Text.ElideRight
          verticalAlignment: Text.AlignVCenter
          text: root.notice === "fav-added" ? strings.t("notice.favAdded")
            : root.notice === "fav-removed" ? strings.t("notice.favRemoved")
            : root.notice === "key-saved" ? strings.t("notice.keySaved")
            : root.notice === "key-invalid" ? strings.t("setup.invalid")
            : root.notice === "copied" ? strings.t("setup.copied")
            : root.view === "settings" ? strings.t("settings.footer")
            : root.provider === "local" ? strings.t("footer.local")
            : strings.t("footer")
                .arg(strings.t("mode." + root.status.mode))
                .arg(strings.t(root.status.mode === "link" ? "mode.file" : "mode.link"))
        }

        Label {
          id: poweredBy
          anchors.right: parent.right
          height: root.footerHeight
          visible: root.view === "main" && root.provider !== "local"
          width: visible ? implicitWidth : 0
          font.pixelSize: Style.font.caption
          opacity: 0.45
          wrapMode: Text.NoWrap
          verticalAlignment: Text.AlignVCenter
          text: "Powered by " + GifModel.providerLabel(root.provider)
        }
        }
      }
    }
  }

  function handleSettingsKey(event, ctrl) {
    var row = settingsView.currentRow()
    if (event.key === Qt.Key_Escape) root.showSettings(false)
    else if (event.key === Qt.Key_Up || event.key === Qt.Key_Backtab) settingsView.move(-1)
    else if (event.key === Qt.Key_Down || event.key === Qt.Key_Tab) settingsView.move(1)
    else if (Util.readingKey(event) === Qt.Key_Left) settingsView.change(-1)
    else if (Util.readingKey(event) === Qt.Key_Right) settingsView.change(1)
    else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) settingsView.activate()
    else if (ctrl && event.key === Qt.Key_V && row.kind === "key") root.pasteKey(row.provider)
    else if (ctrl && event.key === Qt.Key_O && (row.kind === "key" || row.kind === "folder")) root.openSignup(row.provider || "local", false)
    else if (event.key === Qt.Key_Delete && row.kind === "key") root.removeKey(row.provider)
    else return false
    return true
  }

  function handleMainKey(event, ctrl) {
    if (event.key === Qt.Key_Escape) {
      if (root.filterText) root.setFilter("")
      else root.dismiss()
    } else if (event.key === Qt.Key_Tab) {
      root.switchProvider(1)
    } else if (event.key === Qt.Key_Backtab) {
      root.switchProvider(-1)
    } else if (ctrl && event.key === Qt.Key_L) {
      root.setOption("mode", root.status.mode === "link" ? "file" : "link")
      root.notice = ""
    } else if (ctrl && event.key === Qt.Key_E) {
      root.setOption("enter", !root.status.enter)
    } else if (ctrl && event.key === Qt.Key_D) {
      root.toggleFavorite(root.currentItem())
    } else if (ctrl && event.key === Qt.Key_T) {
      root.toggleKind()
    } else if (ctrl && event.key === Qt.Key_O && !root.providerReady) {
      root.openSignup(root.provider, false)
    } else if (ctrl && event.key === Qt.Key_C && !root.providerReady) {
      root.openSignup(root.provider, true)
    } else if (ctrl && event.key === Qt.Key_V && !root.providerReady && root.provider !== "local") {
      root.pasteKey(root.provider)
    } else if (Util.editsFilter(event, root.filterText)) {
      root.setFilter(Util.editedFilter(event, root.filterText))
    } else if (Util.readingKey(event) === Qt.Key_Left) {
      root.moveSide(-1)
    } else if (Util.readingKey(event) === Qt.Key_Right) {
      root.moveSide(1)
    } else if (event.key === Qt.Key_Up) {
      root.moveUp()
    } else if (event.key === Qt.Key_Down) {
      root.moveDown()
    } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
      if (searchDelay.running) { searchDelay.stop(); root.search() }
      else root.activateCurrent((event.modifiers & Qt.ShiftModifier) !== 0)
    } else if (!ctrl && event.text && event.text.length === 1 && event.text.charCodeAt(0) >= 32 && event.text.charCodeAt(0) !== 127) {
      root.setFilter(root.filterText + event.text)
    } else {
      return false
    }
    return true
  }
}
