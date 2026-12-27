import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "mac-appmenu"

  property string openMenu: "" // "", "app", "file", "edit", "view", "go", "window", "help"
  readonly property bool hasOpenMenu: openMenu !== ""
  property Item activeAnchorItem: null
  property real popupAnchorX: 0
  property bool focusPrimed: false
  property int selectedIndex: -1
  readonly property var menuOrder: ["app", "file", "edit", "view", "go", "window", "help"]

  readonly property string homeDir: Quickshell.env("HOME")
  readonly property string configDir: homeDir + "/.config/omarchy/plugins/omarchy-undercover"
  readonly property bool isLight: (0.299 * Commons.Color.background.r + 0.587 * Commons.Color.background.g + 0.114 * Commons.Color.background.b) > 0.55
  readonly property color popupBg: isLight ? Qt.rgba(0.97, 0.97, 0.98, 0.96) : Qt.rgba(0.12, 0.12, 0.14, 0.95)
  readonly property color popupBorder: isLight ? Qt.rgba(0, 0, 0, 0.14) : Qt.rgba(1, 1, 1, 0.16)
  readonly property color separatorColor: isLight ? Qt.rgba(0, 0, 0, 0.10) : Qt.rgba(1, 1, 1, 0.12)
  readonly property color popupFg: isLight ? "#1d1d1f" : "#f5f5f7"
  readonly property color mutedFg: isLight ? Qt.rgba(0.11, 0.11, 0.12, 0.52) : Qt.rgba(0.96, 0.96, 0.97, 0.52)

  Timer {
    id: focusPrimeTimer
    interval: 80
    repeat: false
    onTriggered: {
      root.focusPrimed = false
      if (root.hasOpenMenu) keyCatcher.forceActiveFocus()
    }
  }

  function itemForMenuKey(key) {
    if (key === "app") return appTitleBtn
    for (var i = 0; i < menuRepeater.count; i++) {
      var it = menuRepeater.itemAt(i)
      if (it && it.menuKey === key) return it
    }
    return appTitleBtn
  }

  function menuModelFor(key) {
    if (key === "app") {
      return [
        { text: "About " + root.activeAppName, shortcut: "", cmd: "omarchy-mac-applemenu" },
        { isSeparator: true },
        { text: "Settings…", shortcut: "⌘,", cmd: "omarchy-mac-settings" },
        { isSeparator: true },
        { text: "Hide " + root.activeAppName, shortcut: "⌘H", cmd: "omarchy-undercover-minimize" },
        { text: "Hide Others", shortcut: "⌥⌘H", cmd: "", disabled: true },
        { text: "Show All", shortcut: "", cmd: "", disabled: true },
        { isSeparator: true },
        { text: "Quit " + root.activeAppName, shortcut: "⌘Q", cmd: "hyprctl dispatch killactive" }
      ]
    } else if (key === "file") {
      return [
        { text: "New Window", shortcut: "⌘N", cmd: "xdg-terminal-exec || alacritty" },
        { text: "New Finder Window", shortcut: "⇧⌘N", cmd: "omarchy-undercover-filemanager ~" },
        { text: "Open…", shortcut: "⌘O", cmd: "omarchy-undercover-filemanager ~" },
        { isSeparator: true },
        { text: "Close Window", shortcut: "⌘W", cmd: "hyprctl dispatch killactive" }
      ]
    } else if (key === "edit") {
      return [
        { text: "Undo", shortcut: "⌘Z", cmd: "wtype -M ctrl -k z -m ctrl" },
        { text: "Redo", shortcut: "⇧⌘Z", cmd: "wtype -M ctrl -M shift -k z -m shift -m ctrl" },
        { isSeparator: true },
        { text: "Cut", shortcut: "⌘X", cmd: "wtype -M ctrl -k x -m ctrl" },
        { text: "Copy", shortcut: "⌘C", cmd: "wtype -M ctrl -k c -m ctrl" },
        { text: "Paste", shortcut: "⌘V", cmd: "wtype -M ctrl -k v -m ctrl" },
        { text: "Select All", shortcut: "⌘A", cmd: "wtype -M ctrl -k a -m ctrl" }
      ]
    } else if (key === "view") {
      return [
        { text: "Enter Full Screen", shortcut: "⌃⌘F", cmd: "hyprctl dispatch fullscreen" },
        { isSeparator: true },
        { text: "Notification Center & Widgets", shortcut: "", cmd: "omarchy-mac-widgets" },
        { text: "Control Center", shortcut: "", cmd: "omarchy-mac-controlcenter" },
        { isSeparator: true },
        { text: "Cycle Camouflage Mode", shortcut: "⌥⌘U", cmd: "omarchy-undercover --toggle" }
      ]
    } else if (key === "go") {
      return [
        { text: "Home", shortcut: "⇧⌘H", cmd: "omarchy-undercover-filemanager ~" },
        { text: "Documents", shortcut: "⇧⌘O", cmd: "omarchy-undercover-filemanager ~/Documents" },
        { text: "Downloads", shortcut: "⌥⌘L", cmd: "omarchy-undercover-filemanager ~/Downloads" },
        { text: "Pictures", shortcut: "", cmd: "omarchy-undercover-filemanager ~/Pictures" },
        { text: "Applications", shortcut: "⇧⌘A", cmd: "omarchy-undercover-launcher" },
        { text: "Computer", shortcut: "⇧⌘C", cmd: "omarchy-undercover-filemanager /" }
      ]
    } else if (key === "window") {
      return [
        { text: "Minimize", shortcut: "⌘M", cmd: "omarchy-undercover-minimize" },
        { text: "Zoom / Maximize", shortcut: "", cmd: "hyprctl dispatch fullscreen" },
        { isSeparator: true },
        { text: "Next Window", shortcut: "⌘`", cmd: "hyprctl dispatch cyclenext" },
        { text: "Mission Control", shortcut: "", cmd: "rofi -show window -theme ~/.config/rofi/mac.rasi" }
      ]
    } else if (key === "help") {
      return [
        { text: "Omarchy Undercover Help", shortcut: "", cmd: "omarchy-undercover-settings -s" },
        { text: "System Settings…", shortcut: "", cmd: "omarchy-mac-settings" },
        { isSeparator: true },
        { text: "About This Mac", shortcut: "", cmd: "omarchy-mac-applemenu" }
      ]
    }
    return []
  }

  readonly property var activeItems: root.menuModelFor(root.openMenu)

  function isSelectable(entry) {
    return !!entry && !entry.isSeparator && !entry.disabled && !!entry.cmd
  }

  function moveSelection(delta) {
    var items = root.activeItems
    if (!items || items.length === 0) return
    var idx = root.selectedIndex
    for (var step = 0; step < items.length; step++) {
      if (idx < 0) idx = delta > 0 ? 0 : items.length - 1
      else idx = (idx + delta + items.length) % items.length
      if (root.isSelectable(items[idx])) {
        root.selectedIndex = idx
        return
      }
    }
  }

  function cycleMenu(delta) {
    var cur = root.menuOrder.indexOf(root.openMenu)
    if (cur === -1) cur = 0
    var nextKey = root.menuOrder[(cur + delta + root.menuOrder.length) % root.menuOrder.length]
    root.openMenuFor(nextKey, root.itemForMenuKey(nextKey))
  }

  function openMenuFor(key, item) {
    var wasOpen = root.hasOpenMenu
    root.activeAnchorItem = item
    if (item && item.QsWindow && item.QsWindow.window) {
      root.popupAnchorX = item.mapToItem(item.QsWindow.window.contentItem, 0, 0).x
    } else if (item) {
      root.popupAnchorX = item.mapToItem(root, 0, 0).x
    }
    root.selectedIndex = -1
    root.openMenu = key
    if (!wasOpen) {
      root.focusPrimed = true
      focusPrimeTimer.restart()
    }
    Qt.callLater(function() {
      if (root.hasOpenMenu) keyCatcher.forceActiveFocus()
    })
  }

  function close() {
    root.openMenu = ""
    root.selectedIndex = -1
    root.focusPrimed = false
    focusPrimeTimer.stop()
  }

  function resolveCmd(cmd) {
    if (!cmd) return ""
    var pluginScripts = root.configDir + "/scripts"
    var devScripts = root.homeDir + "/omarchy-undercover/scripts"
    return cmd.replace(/\b(omarchy-[a-zA-Z0-9_-]+)\b/g, function(match) {
      return pluginScripts + "/" + match
    })
  }

  function runCmd(cmd) {
    root.close()
    if (!cmd) return
    var pluginScripts = root.configDir + "/scripts"
    var devScripts = root.homeDir + "/omarchy-undercover/scripts"
    var wrapped = "export PATH=\"" + pluginScripts + ":" + devScripts + ":$PATH\"; " + root.resolveCmd(cmd)
    if (root.bar && typeof root.bar.run === "function") {
      root.bar.run(wrapped)
    } else {
      Quickshell.execDetached(["bash", "-c", wrapped])
    }
  }

  // Active Application Name Resolver
  readonly property string activeAppName: {
    var tl = ToplevelManager.activeToplevel
    if (!tl) return "Finder"
    var title = tl.title || ""
    var appId = tl.appId || ""

    if (appId) {
      var aid = appId.toLowerCase()
      if (aid.indexOf("folio") !== -1 || aid.indexOf("nautilus") !== -1 || aid.indexOf("thunar") !== -1 || aid.indexOf("dolphin") !== -1 || aid.indexOf("nemo") !== -1 || aid.indexOf("pcmanfm") !== -1) return "Finder"
      if (aid.indexOf("alacritty") !== -1 || aid.indexOf("kitty") !== -1 || aid.indexOf("terminal") !== -1 || aid.indexOf("foot") !== -1) return "Terminal"
      if (aid.indexOf("code") !== -1 || aid.indexOf("vscodium") !== -1) return "Visual Studio Code"
      if (aid.indexOf("antigravity") !== -1) return "Antigravity IDE"
      if (aid.indexOf("firefox") !== -1) return "Firefox"
      if (aid.indexOf("chrome") !== -1 || aid.indexOf("chromium") !== -1) return "Google Chrome"
      if (aid.indexOf("edge") !== -1) return "Microsoft Edge"
      if (aid.indexOf("discord") !== -1 || aid.indexOf("vesktop") !== -1) return "Discord"
      if (aid.indexOf("spotify") !== -1) return "Spotify"
      if (aid.indexOf("settings") !== -1) return "System Settings"
      var segs = appId.split(".")
      var last = segs[segs.length - 1]
      return last.charAt(0).toUpperCase() + last.slice(1)
    }

    if (title) {
      var p = title.split(" — ")
      if (p.length > 1) return p[p.length - 1].trim()
      var dash = title.split(" - ")
      if (dash.length > 1) return dash[dash.length - 1].trim()
      return title.length > 22 ? title.substring(0, 20) + "…" : title
    }

    return "Finder"
  }

  implicitWidth: menuRow.implicitWidth + 8
  implicitHeight: root.bar ? root.bar.barSize : 28

  component MenuBarItem: Item {
    id: itemBtn
    property string menuKey: ""
    property string menuTitle: ""
    property bool isBold: false
    property var registeredBar: null

    implicitWidth: btnLabel.implicitWidth + 14
    implicitHeight: root.bar ? root.bar.barSize - 4 : 24

    function triggerPress(button) {
      if (root.openMenu === itemBtn.menuKey) {
        root.close()
      } else {
        root.openMenuFor(itemBtn.menuKey, itemBtn)
      }
    }

    function syncClickRegistration() {
      if (registeredBar && registeredBar.unregisterClickTarget) registeredBar.unregisterClickTarget(itemBtn)
      registeredBar = root.bar
      if (registeredBar && registeredBar.registerClickTarget) registeredBar.registerClickTarget(itemBtn)
    }

    onBarChanged: syncClickRegistration()
    Component.onCompleted: syncClickRegistration()
    Component.onDestruction: if (registeredBar && registeredBar.unregisterClickTarget) registeredBar.unregisterClickTarget(itemBtn)

    Rectangle {
      anchors.fill: parent
      radius: 5
      color: root.openMenu === itemBtn.menuKey
        ? (root.bar ? root.bar.hoverBackground : Qt.rgba(1, 1, 1, 0.18))
        : (itemMouse.containsMouse ? (root.bar ? root.bar.widgetBackground : Qt.rgba(1, 1, 1, 0.09)) : "transparent")
      border.width: root.openMenu === itemBtn.menuKey ? 1 : 0
      border.color: root.isLight ? Qt.rgba(0, 0, 0, 0.08) : Qt.rgba(1, 1, 1, 0.12)

      Text {
        id: btnLabel
        textFormat: Text.PlainText
        anchors.centerIn: parent
        text: itemBtn.menuTitle
        font.family: "SF Pro Text, -apple-system, sans-serif"
        font.pixelSize: 13
        font.weight: itemBtn.isBold ? Font.Bold : Font.Normal
        color: root.bar ? root.bar.foreground : root.popupFg
      }

      MouseArea {
        id: itemMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onEntered: {
          if (root.hasOpenMenu && root.openMenu !== itemBtn.menuKey) {
            root.openMenuFor(itemBtn.menuKey, itemBtn)
          }
        }
        onClicked: itemBtn.triggerPress(Qt.LeftButton)
      }
    }
  }

  RowLayout {
    id: menuRow
    anchors.verticalCenter: parent.verticalCenter
    anchors.left: parent.left
    anchors.leftMargin: 2
    spacing: 1

    // 1. Active App Title (Bold)
    Item {
      id: appTitleBtn
      implicitWidth: appTitleText.implicitWidth + 14
      implicitHeight: root.bar ? root.bar.barSize - 4 : 24
      property var registeredBar: null

      function triggerPress(button) {
        if (root.openMenu === "app") {
          root.close()
        } else {
          root.openMenuFor("app", appTitleBtn)
        }
      }

      function syncClickRegistration() {
        if (registeredBar && registeredBar.unregisterClickTarget) registeredBar.unregisterClickTarget(appTitleBtn)
        registeredBar = root.bar
        if (registeredBar && registeredBar.registerClickTarget) registeredBar.registerClickTarget(appTitleBtn)
      }

      onBarChanged: syncClickRegistration()
      Component.onCompleted: syncClickRegistration()
      Component.onDestruction: if (registeredBar && registeredBar.unregisterClickTarget) registeredBar.unregisterClickTarget(appTitleBtn)

      Rectangle {
        anchors.fill: parent
        radius: 5
        color: root.openMenu === "app"
          ? (root.bar ? root.bar.hoverBackground : Qt.rgba(1, 1, 1, 0.18))
          : (appMouse.containsMouse ? (root.bar ? root.bar.widgetBackground : Qt.rgba(1, 1, 1, 0.09)) : "transparent")
        border.width: root.openMenu === "app" ? 1 : 0
        border.color: root.isLight ? Qt.rgba(0, 0, 0, 0.08) : Qt.rgba(1, 1, 1, 0.12)

        Text {
          id: appTitleText
          textFormat: Text.PlainText
          anchors.centerIn: parent
          text: root.activeAppName
          font.family: "SF Pro Text, -apple-system, sans-serif"
          font.pixelSize: 13
          font.weight: Font.Bold
          color: root.bar ? root.bar.foreground : root.popupFg
        }

        MouseArea {
          id: appMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onEntered: {
            if (root.hasOpenMenu && root.openMenu !== "app") {
              root.openMenuFor("app", appTitleBtn)
            }
          }
          onClicked: appTitleBtn.triggerPress(Qt.LeftButton)
        }
      }
    }

    // Standard macOS Menus: File, Edit, View, Go, Window, Help
    Repeater {
      id: menuRepeater
      model: [
        { id: "file", title: "File" },
        { id: "edit", title: "Edit" },
        { id: "view", title: "View" },
        { id: "go", title: "Go" },
        { id: "window", title: "Window" },
        { id: "help", title: "Help" }
      ]

      MenuBarItem {
        menuKey: modelData.id
        menuTitle: modelData.title
        isBold: false
      }
    }
  }

  // Authentic macOS Popover Dropdown anchored beneath the active menu label
  PanelWindow {
    id: dropdownPanel
    visible: root.hasOpenMenu
    color: "transparent"
    screen: root.QsWindow && root.QsWindow.window ? root.QsWindow.window.screen : Quickshell.screens[0]

    anchors {
      top: true
      bottom: true
      left: true
      right: true
    }

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "mac-appmenu-dropdown"
    WlrLayershell.keyboardFocus: !root.hasOpenMenu
      ? WlrKeyboardFocus.None
      : (root.focusPrimed ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand)
    exclusionMode: ExclusionMode.Ignore

    readonly property int edgeMargin: Math.max(8, Style.gapsOut)
    readonly property int barThickness: root.bar && root.bar.barSize > 0 ? root.bar.barSize : 28
    readonly property int screenW: dropdownPanel.screen ? dropdownPanel.screen.width : 1920
    readonly property int screenH: dropdownPanel.screen ? dropdownPanel.screen.height : 1080
    readonly property int preferredCardWidth: (root.openMenu === "view" || root.openMenu === "app" || root.openMenu === "help") ? 262 : 238
    readonly property int cardWidth: Math.min(preferredCardWidth, Math.max(200, screenW - edgeMargin * 2))
    readonly property int clampedX: Math.round(Math.max(edgeMargin, Math.min(root.popupAnchorX, screenW - cardWidth - edgeMargin)))
    readonly property int cardY: barThickness + Math.max(4, Style.space(4))
    readonly property int maxCardHeight: Math.max(120, screenH - cardY - edgeMargin)

    mask: Region {
      item: dismissArea
    }

    MouseArea {
      id: dismissArea
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.bottom: parent.bottom
      anchors.top: parent.top
      anchors.topMargin: dropdownPanel.barThickness
      onClicked: root.close()
    }

    Item {
      id: keyCatcher
      anchors.fill: parent
      focus: root.hasOpenMenu

      Keys.onPressed: function(event) {
        if (!root.hasOpenMenu) return
        if (event.key === Qt.Key_Escape) {
          root.close()
          event.accepted = true
        } else if (event.key === Qt.Key_Down) {
          root.moveSelection(1)
          event.accepted = true
        } else if (event.key === Qt.Key_Up) {
          root.moveSelection(-1)
          event.accepted = true
        } else if (event.key === Qt.Key_Right) {
          root.cycleMenu(1)
          event.accepted = true
        } else if (event.key === Qt.Key_Left) {
          root.cycleMenu(-1)
          event.accepted = true
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
          var items = root.activeItems
          if (root.selectedIndex >= 0 && root.selectedIndex < items.length && root.isSelectable(items[root.selectedIndex])) {
            root.runCmd(items[root.selectedIndex].cmd)
          }
          event.accepted = true
        }
      }
    }

    Rectangle {
      id: dropdownCard
      x: dropdownPanel.clampedX
      y: dropdownPanel.cardY
      width: dropdownPanel.cardWidth
      height: Math.min(menuItemsCol.implicitHeight + 12, dropdownPanel.maxCardHeight)
      color: root.popupBg
      radius: 10
      border.color: root.popupBorder
      border.width: 1
      clip: true
      opacity: root.hasOpenMenu ? 1.0 : 0.0

      Behavior on opacity {
        NumberAnimation { duration: 110; easing.type: Easing.OutCubic }
      }

      MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onClicked: {}
      }

      Flickable {
        anchors.fill: parent
        anchors.margins: 6
        contentWidth: width
        contentHeight: menuItemsCol.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        clip: true

        ColumnLayout {
          id: menuItemsCol
          width: parent.width
          spacing: 2

          Repeater {
            model: root.activeItems

            delegate: Item {
              required property var modelData
              required property int index

              Layout.fillWidth: true
              implicitHeight: modelData.isSeparator ? 9 : 26
              readonly property bool isDisabled: modelData.disabled === true || (!modelData.isSeparator && !modelData.cmd)
              readonly property bool isHighlighted: !modelData.isSeparator && !isDisabled && (itemRowMouse.containsMouse || root.selectedIndex === index)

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
                border.color: (root.selectedIndex === index && !itemRowMouse.containsMouse && !isDisabled)
                  ? (root.isLight ? Qt.rgba(0, 0, 0, 0.14) : Qt.rgba(1, 1, 1, 0.25))
                  : "transparent"
                border.width: (root.selectedIndex === index && !isDisabled) ? 2 : 0
                opacity: isDisabled ? 0.45 : 1.0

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
                  id: itemRowMouse
                  anchors.fill: parent
                  hoverEnabled: !isDisabled
                  enabled: !isDisabled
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
