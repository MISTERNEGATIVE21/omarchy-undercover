import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import qs.Commons
import qs.Commons as Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "mac-apple"

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  property bool menuOpen: false
  property int selectedIndex: -1

  readonly property bool isLight: (0.299 * Commons.Color.background.r + 0.587 * Commons.Color.background.g + 0.114 * Commons.Color.background.b) > 0.55
  readonly property color popupFg: isLight ? "#1d1d1f" : "#f5f5f7"
  readonly property color mutedFg: isLight ? Qt.rgba(0.11, 0.11, 0.12, 0.52) : Qt.rgba(0.96, 0.96, 0.97, 0.52)
  readonly property color separatorColor: isLight ? Qt.rgba(0, 0, 0, 0.10) : Qt.rgba(1, 1, 1, 0.12)
  readonly property color borderColor: isLight ? Qt.rgba(0, 0, 0, 0.14) : Qt.rgba(1, 1, 1, 0.16)

  readonly property var menuItems: [
    { text: "About This Mac", shortcut: "", cmd: "omarchy-mac-applemenu" },
    { isSeparator: true },
    { text: "System Settings…", shortcut: "⌘,", cmd: "omarchy-mac-settings" },
    { text: "Activity Monitor…", shortcut: "", cmd: "omarchy-mac-activitymonitor" },
    { text: "App Store…", shortcut: "", cmd: "pamac-manager || gnome-software || discover" },
    { isSeparator: true },
    { text: "Restore Original Omarchy…", shortcut: "⌥⌘U", cmd: "omarchy-undercover --disable" },
    { isSeparator: true },
    { text: "Force Quit Applications…", shortcut: "⌥⌘⎋", cmd: "omarchy-mac-activitymonitor" },
    { isSeparator: true },
    { text: "Sleep", shortcut: "", cmd: "loginctl suspend" },
    { text: "Restart…", shortcut: "", cmd: "loginctl reboot" },
    { text: "Shut Down…", shortcut: "", cmd: "loginctl poweroff" },
    { isSeparator: true },
    { text: "Lock Screen", shortcut: "⌃⌘Q", cmd: "out=$(qs -p /usr/share/omarchy/shell ipc call omarchy-undercover-service lock 2>/dev/null || true); if [ \"$out\" != \"ok\" ]; then omarchy-mac-screensaver --lock || omarchy-system-lock || hyprlock || loginctl lock-session; fi" }
  ]

  function close() {
    root.menuOpen = false
    root.selectedIndex = -1
  }

  function moveSelection(delta) {
    var items = root.menuItems
    var idx = root.selectedIndex
    for (var step = 0; step < items.length; step++) {
      if (idx < 0) idx = delta > 0 ? 0 : items.length - 1
      else idx = (idx + delta + items.length) % items.length
      if (!items[idx].isSeparator && items[idx].cmd) {
        root.selectedIndex = idx
        return
      }
    }
  }

  property string homeDir: Quickshell.env("HOME")
  property string configDir: homeDir + "/.config/omarchy/plugins/omarchy-undercover"

  function resolveCmd(cmd) {
    if (!cmd) return ""
    var pluginScripts = root.configDir + "/scripts"
    return cmd.replace(/\b(omarchy-[a-zA-Z0-9_-]+)\b/g, function(match) {
      return pluginScripts + "/" + match
    })
  }

  function runCmd(cmd) {
    root.close()
    if (!cmd) return
    var pluginScripts = root.configDir + "/scripts"
    var devScripts = root.homeDir + "/omarchy-undercover/scripts"
    var fullCmd = root.resolveCmd(cmd)
    var wrapped = "export PATH=\"" + pluginScripts + ":" + devScripts + ":$PATH\"; " + fullCmd
    Quickshell.execDetached(["bash", "-c", wrapped])
  }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: " "
    labelVisible: false
    fixedWidth: Style.bar.iconSlot > 0 ? Style.bar.iconSlot : 28
    tooltipText: "Apple Menu"
    active: root.menuOpen

    onPressed: function(btn) {
      if (btn === Qt.RightButton) {
        root.runCmd("omarchy-undercover-settings")
      } else {
        root.selectedIndex = -1
        root.menuOpen = !root.menuOpen
      }
    }

    Item {
      anchors.centerIn: parent
      width: 16
      height: 16

      Shape {
        anchors.centerIn: parent
        width: 24
        height: 24
        scale: 15 / 24
        layer.enabled: true
        layer.samples: 4

        ShapePath {
          fillColor: button.active ? Commons.Color.accent : (root.bar ? root.bar.foreground : root.popupFg)
          strokeWidth: 0
          PathSvg {
            path: "M18.71 19.5c-.83 1.24-1.71 2.45-3.05 2.47-1.34.03-1.77-.79-3.29-.79-1.53 0-2 .77-3.27.82-1.31.05-2.3-1.32-3.14-2.53C4.25 17 2.94 12.45 4.7 9.39c.87-1.52 2.43-2.48 4.12-2.51 1.28-.02 2.5.87 3.29.87.78 0 2.26-1.07 3.81-.91.65.03 2.47.26 3.64 1.98-.09.06-2.17 1.28-2.15 3.81.03 3.02 2.65 4.03 2.68 4.04-.03.07-.42 1.44-1.38 2.83M15.97 4.15c.66-.8 1.11-1.92.99-3.04-1 .04-2.2.67-2.92 1.5-.64.74-1.2 1.92-1.05 3.03 1.12.09 2.26-.59 2.98-1.49z"
          }
        }
      }
    }
  }

  // Authentic macOS Apple Menu Dropdown
  KeyboardPanel {
    id: menuPanel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.menuOpen
    focusTarget: menuKeyCatcher
    padding: Style.space(6)
    gap: Math.max(4, Style.space(4))
    borderSpec: Border.surfaceSpec("popups", "border", root.borderColor, 1)
    contentWidth: typeof menuPanel.fittedContentWidth === "function" ? menuPanel.fittedContentWidth(252) : 252
    contentHeight: typeof menuPanel.fittedContentHeight === "function" ? menuPanel.fittedContentHeight(menuCol.implicitHeight + Style.space(12)) : (menuCol.implicitHeight + Style.space(12))

    Item {
      id: menuKeyCatcher
      anchors.fill: parent
      clip: true
      focus: root.menuOpen

      Keys.onPressed: function(event) {
        if (!root.menuOpen) return
        if (event.key === Qt.Key_Escape) {
          root.close()
          event.accepted = true
        } else if (event.key === Qt.Key_Down) {
          root.moveSelection(1)
          event.accepted = true
        } else if (event.key === Qt.Key_Up) {
          root.moveSelection(-1)
          event.accepted = true
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
          if (root.selectedIndex >= 0 && root.selectedIndex < root.menuItems.length && root.menuItems[root.selectedIndex].cmd) {
            root.runCmd(root.menuItems[root.selectedIndex].cmd)
          }
          event.accepted = true
        }
      }

      Flickable {
        anchors.fill: parent
        contentWidth: width
        contentHeight: menuCol.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        clip: true

        ColumnLayout {
          id: menuCol
          width: parent.width
          spacing: 2

          Repeater {
            model: root.menuItems

            delegate: Item {
              required property var modelData
              required property int index

              Layout.fillWidth: true
              implicitHeight: modelData.isSeparator ? 9 : 26
              readonly property bool isHighlighted: !modelData.isSeparator && (itemMouse.containsMouse || root.selectedIndex === index)

              Rectangle {
                visible: modelData.isSeparator === true
                anchors.centerIn: parent
                width: parent.width - 10
                height: 1
                color: root.separatorColor
              }

              Rectangle {
                visible: !modelData.isSeparator
                anchors.fill: parent
                radius: 6
                color: isHighlighted ? Commons.Color.accent : "transparent"
                border.color: (root.selectedIndex === index && !itemMouse.containsMouse)
                  ? (root.isLight ? Qt.rgba(0, 0, 0, 0.14) : Qt.rgba(1, 1, 1, 0.25))
                  : "transparent"
                border.width: root.selectedIndex === index ? 2 : 0

                RowLayout {
                  anchors.fill: parent
                  anchors.leftMargin: 10
                  anchors.rightMargin: 10
                  spacing: 12

                  Text {
                    textFormat: Text.PlainText
                    text: modelData.text || ""
                    font.family: "SF Pro Text, -apple-system, sans-serif"
                    font.pixelSize: 12
                    color: isHighlighted ? "#ffffff" : root.popupFg
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                  }

                  Text {
                    textFormat: Text.PlainText
                    text: modelData.shortcut || ""
                    font.family: "SF Pro Text, -apple-system, sans-serif"
                    font.pixelSize: 11
                    color: isHighlighted ? Qt.rgba(1, 1, 1, 0.85) : root.mutedFg
                  }
                }

                MouseArea {
                  id: itemMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onEntered: root.selectedIndex = index
                  onExited: if (root.selectedIndex === index) root.selectedIndex = -1
                  onClicked: root.runCmd(modelData.cmd)
                }
              }
            }
          }
        }
      }
    }
  }
}
