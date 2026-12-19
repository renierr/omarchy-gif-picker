import QtQuick
import qs.Commons
import qs.Commons as Commons
import "GifModel.js" as GifModel

// Settings page of the GIF overlay. Every change goes through `host`
// (Gifs.qml), which writes it with bin/gif-picker and reloads the status.
Item {
  id: view

  required property var host
  property int current: 0
  readonly property var rows: GifModel.SETTINGS
  readonly property var status: host.status

  function move(delta) {
    current = Math.max(0, Math.min(rows.length - 1, current + delta))
    list.positionViewAtIndex(current, ListView.Contain)
  }
  function change(delta) { host.changeSetting(rows[current], delta) }
  function activate() { host.activateSetting(rows[current]) }
  function currentRow() { return rows[current] }

  component Plain: Text {
    textFormat: Text.PlainText
    color: view.host.foreground
    font.family: view.host.fontFamily
    font.pixelSize: Style.font.body
    wrapMode: Text.NoWrap
    elide: Text.ElideRight
  }

  // A small pill: a segmented-choice option, a toggle, or a button.
  component Chip: Rectangle {
    id: chip
    property string label: ""
    property bool on: false
    property bool accent: false
    signal activated()

    implicitWidth: chipText.implicitWidth + Style.spacing.md * 2
    implicitHeight: chipText.implicitHeight + Style.spacing.controlPaddingY * 2
    radius: view.host.cornerRadius
    color: on ? view.host.accent
      : chipMouse.containsMouse ? Qt.alpha(view.host.accent, 0.3)
      : Qt.alpha(view.host.foreground, accent ? 0.14 : 0.07)

    Text {
      id: chipText
      anchors.centerIn: parent
      textFormat: Text.PlainText
      text: chip.label
      color: chip.on ? view.host.background : view.host.foreground
      font.family: view.host.fontFamily
      font.pixelSize: Style.font.body
      font.bold: chip.on
    }

    MouseArea {
      id: chipMouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: chip.activated()
    }
  }

  Column {
    anchors.fill: parent
    spacing: Style.spacing.md

    ListView {
      id: list
      width: parent.width
      height: parent.height
      model: view.rows
      clip: true
      spacing: Style.space(4)
      boundsBehavior: Flickable.StopAtBounds

      delegate: Rectangle {
        id: row
        required property int index
        required property var modelData
        readonly property bool selected: index === view.current
        readonly property string kind: modelData.kind

        width: list.width
        height: Math.max(controls.implicitHeight, texts.implicitHeight) + Style.spacing.md * 2
        radius: view.host.cornerRadius
        color: selected ? Qt.alpha(view.host.accent, 0.08) : "transparent"
        border.width: selected ? Math.max(2, Style.space(3)) : 0
        border.color: view.host.accent

        MouseArea {
          anchors.fill: parent
          onClicked: view.current = row.index
        }

        Column {
          id: texts
          anchors.left: parent.left
          anchors.leftMargin: Style.spacing.md
          anchors.right: controls.left
          anchors.rightMargin: Style.spacing.md
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(2)

          Plain {
            width: parent.width
            text: view.host.tr("settings." + row.modelData.key)
            font.bold: true
          }
          Plain {
            width: parent.width
            opacity: 0.6
            font.pixelSize: Style.font.caption
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
            text: row.kind === "key"
                ? (view.status.keys[row.modelData.provider] ? "✓ " + view.host.tr("key.saved") : view.host.tr("key.missing"))
              : row.kind === "folder" ? view.status.localDir + "\n" + view.host.tr("settings.localDir.desc")
              : row.kind === "action" ? view.host.trn("settings." + row.modelData.key + ".desc",
                  row.modelData.key === "clearFavorites" ? view.status.favorites.length : view.status.recent.length)
              : view.host.tr("settings." + row.modelData.key + ".desc")
          }
        }

        Row {
          id: controls
          anchors.right: parent.right
          anchors.rightMargin: Style.spacing.md
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(4)

          // Choice: one chip per option, the current one filled.
          Repeater {
            model: row.kind === "choice" ? row.modelData.options : []
            delegate: Chip {
              required property var modelData
              label: view.host.optionLabel(row.modelData.key, modelData)
              on: view.status[row.modelData.key] === modelData
              onActivated: { view.current = row.index; view.host.setOption(row.modelData.key, modelData) }
            }
          }

          Chip {
            visible: row.kind === "toggle"
            label: view.status[row.modelData.key] ? view.host.tr("on") : view.host.tr("off")
            on: view.status[row.modelData.key] === true
            onActivated: { view.current = row.index; view.host.setOption(row.modelData.key, !view.status[row.modelData.key]) }
          }

          Chip {
            visible: row.kind === "key"
            accent: true
            label: view.host.tr("key.paste")
            onActivated: { view.current = row.index; view.host.pasteKey(row.modelData.provider) }
          }
          Chip {
            visible: row.kind === "key"
            label: view.host.tr("key.get")
            onActivated: view.host.openSignup(row.modelData.provider, false)
          }
          Chip {
            visible: row.kind === "key" && view.status.keys[row.modelData.provider] === true
            label: view.host.tr("key.remove")
            onActivated: { view.current = row.index; view.host.removeKey(row.modelData.provider) }
          }

          Chip {
            visible: row.kind === "folder"
            label: view.host.tr("folder.open")
            onActivated: view.host.openSignup("local", false)
          }

          Chip {
            visible: row.kind === "action"
            accent: true
            label: view.host.tr("settings.clear.button")
            onActivated: { view.current = row.index; view.host.activateSetting(row.modelData) }
          }
        }
      }
    }
  }
}
