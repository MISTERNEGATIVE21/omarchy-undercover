import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Io
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls

ShellRoot {
  PanelWindow {
    id: startWindow
    screen: Quickshell.screens[0]

    anchors {
      bottom: true
    }
    margins {
      bottom: 58
    }

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "omarchy-menu"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
    exclusiveZone: 0
    color: "transparent"

    implicitWidth: Math.min(620, (screen ? screen.width : 1280) - 24)
    implicitHeight: Math.min(600, (screen ? screen.height : 720) - 70)

    property bool isDark: true
    property bool isTransparent: true
    property string searchFilter: ""
    property int currentView: 0 // 0: Pinned + Recommended, 1: All Apps, 2: Search Results
    property bool showPowerPopup: false
    property bool showUserPopup: false
    property string homeDir: Quickshell.env("HOME")
    property string pluginDir: Quickshell.env("OMARCHY_PLUGIN_DIR") || (startWindow.homeDir + "/.config/omarchy/plugins/omarchy-undercover")
    property string userName: Quickshell.env("USER") || "User"
    property bool hasEntered: false

    function closeMenu() {
      startWindow.visible = false
      var pidFile = (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/omarchy-win11-start.pid"
      Quickshell.execDetached(["rm", "-f", pidFile])
      Quickshell.execDetached(["kill", String(Quickshell.processId)])
    }

    Shortcut {
      sequence: "Escape"
      onActivated: {
        if (startWindow.showPowerPopup) {
          startWindow.showPowerPopup = false
        } else if (startWindow.showUserPopup) {
          startWindow.showUserPopup = false
        } else if (startWindow.currentView !== 0) {
          startWindow.currentView = 0
          searchInput.text = ""
        } else {
          startWindow.closeMenu()
        }
      }
    }

    function runCmd(cmd) {
      startWindow.closeMenu()
      var pluginScripts = startWindow.pluginDir + "/scripts"
      var devScripts = startWindow.homeDir + "/omarchy-undercover/scripts"
      var wrapped = "export PATH=\"" + pluginScripts + ":" + devScripts + ":$PATH\"; " + cmd
      Quickshell.execDetached(["bash", "-c", wrapped])
    }

    // Reactive Theme State Poller via FileView
    FileView {
      id: stateWatcher
      path: startWindow.pluginDir + "/state"
      watchChanges: true
      onLoaded: {
        var s = text().trim()
        startWindow.isDark = (s.indexOf("light") === -1)
      }
      onFileChanged: {
        reload()
        var s = text().trim()
        startWindow.isDark = (s.indexOf("light") === -1)
      }
    }

    FileView {
      id: settingsWatcher
      path: startWindow.pluginDir + "/settings.conf"
      watchChanges: true
      onLoaded: {
        var s = text()
        startWindow.isTransparent = (s.indexOf("BAR_TRANSPARENT=false") === -1 && s.indexOf("WIN11_TRANSPARENCY=false") === -1)
      }
      onFileChanged: {
        reload()
        var s = text()
        startWindow.isTransparent = (s.indexOf("BAR_TRANSPARENT=false") === -1 && s.indexOf("WIN11_TRANSPARENCY=false") === -1)
      }
    }

    // Pinned Applications (6x3 grid with authentic Fluent SVGs)
    property var pinnedApps: [
      { name: "Edge", iconUrl: "file://" + startWindow.pluginDir + "/assets/icons/win11/microsoft-edge.svg", exec: "omarchy-browser" },
      { name: "Word", iconUrl: "file://" + startWindow.pluginDir + "/assets/icons/win11/word.svg", exec: "libreoffice --writer || abiword || omarchy-browser https://office.com" },
      { name: "Excel", iconUrl: "file://" + startWindow.pluginDir + "/assets/icons/win11/excel.svg", exec: "libreoffice --calc || gnumeric || xdg-open https://office.com" },
      { name: "PowerPoint", iconUrl: "file://" + startWindow.pluginDir + "/assets/icons/win11/powerpoint.svg", exec: "libreoffice --impress || xdg-open https://office.com" },
      { name: "Store", iconUrl: "file://" + startWindow.pluginDir + "/assets/icons/win11/store.svg", exec: "pamac-manager || gnome-software || discover" },
      { name: "Photos", iconUrl: "file://" + startWindow.pluginDir + "/assets/icons/win11/photos.svg", exec: "eog || gwenview || loupe" },
      { name: "Settings", iconUrl: "file://" + startWindow.pluginDir + "/assets/icons/win11/settings.svg", exec: "omarchy-undercover-settings" },
      { name: "Terminal", iconUrl: "file://" + startWindow.pluginDir + "/assets/icons/win11/terminal.svg", exec: "xdg-terminal-exec" },
      { name: "Explorer", iconUrl: "file://" + startWindow.pluginDir + "/assets/icons/win11/explorer.svg", exec: "omarchy-undercover-filemanager || folio" },
      { name: "Calculator", iconUrl: "file://" + startWindow.pluginDir + "/assets/icons/win11/calculator.svg", exec: "gnome-calculator || kcalc || galculator" },
      { name: "Spotify", iconUrl: "file://" + startWindow.pluginDir + "/assets/icons/win11/spotify.svg", exec: "spotify || omarchy-win11-widgets" },
      { name: "Antigravity", iconUrl: "file://" + startWindow.pluginDir + "/assets/icons/win11/antigravity-ide.svg", exec: "antigravity-ide || code || vscodium" },
      { name: "VS Code", iconUrl: "file://" + startWindow.pluginDir + "/assets/icons/win11/vscode.svg", exec: "code || vscodium || cursor" },
      { name: "Discord", iconUrl: "file://" + startWindow.pluginDir + "/assets/icons/win11/discord.svg", exec: "discord || vesktop || telegram-desktop" },
      { name: "Notepad", iconUrl: "file://" + startWindow.pluginDir + "/assets/icons/win11/notepad.svg", exec: "omawrite || leafpad || gedit || kate || mousepad || gnome-text-editor" },
      { name: "Mail", iconUrl: "file://" + startWindow.pluginDir + "/assets/icons/win11/mail.svg", exec: "thunderbird || evolution || geary" },
      { name: "Paint", iconUrl: "file://" + startWindow.pluginDir + "/assets/icons/win11/paint.svg", exec: "drawing || gimp || inkscape || pinta" },
      { name: "Weather", iconUrl: "file://" + startWindow.pluginDir + "/assets/icons/win11/weather.svg", exec: "omarchy-win11-widgets" }
    ]

    // Dynamic System Applications Catalog (Discovered from XDG .desktop files)
    property var allAppsList: []

    // Background App Indexer (skips full scan if cache is <5 min old)
    Process {
      id: appIndexer
      command: [startWindow.pluginDir + "/scripts/omarchy-undercover-scan-apps", "--if-stale"]
      running: true
    }

    // Reactive Watcher on apps.json in XDG cache (outside watched plugin dir)
    FileView {
      id: appsWatcher
      path: (Quickshell.env("XDG_CACHE_HOME") || (startWindow.homeDir + "/.cache")) + "/omarchy-undercover/apps.json"
      watchChanges: true
      printErrors: false
      onLoaded: {
        try {
          var parsed = JSON.parse(text())
          if (Array.isArray(parsed) && parsed.length > 0) {
            startWindow.allAppsList = parsed
          }
        } catch(e) {}
      }
      onFileChanged: {
        reload()
        try {
          var parsed = JSON.parse(text())
          if (Array.isArray(parsed) && parsed.length > 0) {
            startWindow.allAppsList = parsed
          }
        } catch(e) {}
      }
      onLoadFailed: {
        fallbackAppsWatcher.reload()
      }
    }

    FileView {
      id: fallbackAppsWatcher
      path: startWindow.pluginDir + "/apps.json"
      watchChanges: false
      printErrors: false
      onLoaded: {
        if (!startWindow.allAppsList || startWindow.allAppsList.length === 0) {
          try {
            var parsed = JSON.parse(text())
            if (Array.isArray(parsed) && parsed.length > 0) {
              startWindow.allAppsList = parsed
            }
          } catch(e) {}
        }
      }
    }

    property var recommendedItems: [
      { name: "omarchy-undercover", time: "Just now", icon: "📄", exec: "omarchy-undercover-settings" },
      { name: "Windows-11-Fluent.pdf", time: "2h ago", icon: "📑", exec: "xdg-open ~/Documents" },
      { name: "Project-Roadmap-2026.docx", time: "Yesterday at 4:15 PM", icon: "📘", exec: "xdg-open ~/Documents" },
      { name: "hyprland-config.lua", time: "Yesterday at 11:30 AM", icon: "⚙️", exec: "xdg-open ~/.config/hypr" },
      { name: "system-diagnostics.log", time: "5 days ago", icon: "📝", exec: "omarchy-undercover --status" }
    ]

    function getFilteredApps() {
      if (!startWindow.searchFilter || startWindow.searchFilter.trim() === "") return []
      var q = startWindow.searchFilter.toLowerCase().trim()
      return startWindow.allAppsList.filter(function(app) {
        var n = (app.name || "").toLowerCase()
        var e = (app.exec || "").toLowerCase()
        var g = (app.genericName || "").toLowerCase()
        var k = (app.keywords || "").toLowerCase()
        var c = (app.comment || "").toLowerCase()
        return n.indexOf(q) !== -1 || e.indexOf(q) !== -1 || g.indexOf(q) !== -1 || k.indexOf(q) !== -1 || c.indexOf(q) !== -1
      })
    }

    // Windows 11 Fluent Acrylic / Mica Glass Container
    Rectangle {
      id: bg
      anchors.fill: parent
      radius: 12
      color: startWindow.isDark 
             ? (startWindow.isTransparent ? Qt.rgba(0.12, 0.13, 0.17, 0.94) : "#1c1d22")
             : (startWindow.isTransparent ? Qt.rgba(0.96, 0.96, 0.98, 0.96) : "#f0f2f5")
      border.color: startWindow.isDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.12)
      border.width: 1
      opacity: 0
      y: 14

      Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
      Behavior on y { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

      Component.onCompleted: {
        opacity = 1.0
        y = 0
      }

      HoverHandler {
        id: menuHover
        onHoveredChanged: {
          if (hovered) {
            startWindow.hasEntered = true
          }
        }
      }

      Timer {
        id: leaveTimer
        interval: 1200
        running: startWindow.hasEntered && !menuHover.hovered && !startWindow.showPowerPopup && !startWindow.showUserPopup && searchInput.text.trim().length === 0
        onTriggered: {
          startWindow.closeMenu()
        }
      }

      ColumnLayout {
        anchors.fill: parent
        anchors.margins: 18
        spacing: 12

        // 1. Top Search Bar with Fluent Focus Accent Glow
        Rectangle {
          Layout.fillWidth: true
          implicitHeight: 38
          radius: 19
          color: searchInput.activeFocus
                 ? (startWindow.isDark ? Qt.rgba(1, 1, 1, 0.12) : "#ffffff")
                 : (startWindow.isDark ? Qt.rgba(1, 1, 1, 0.08) : "#ffffff")
          border.color: searchInput.activeFocus ? (startWindow.isDark ? "#60cdff" : "#0067c0") : (startWindow.isDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.12))
          border.width: searchInput.activeFocus ? 2 : 1

          RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: 12
            spacing: 10

            Text {
              text: "󰍉"
              font.pixelSize: 14
              color: startWindow.isDark ? Qt.rgba(1, 1, 1, 0.6) : Qt.rgba(0, 0, 0, 0.6)
              Layout.alignment: Qt.AlignVCenter
            }

            Item {
              id: searchInput
              focus: true
              Layout.fillWidth: true
              Layout.fillHeight: true
              property string text: ""
              clip: true

              Text {
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.right: parent.right
                text: searchInput.text
                font.family: "Segoe UI"
                font.pixelSize: 12
                color: startWindow.isDark ? "#ffffff" : "#1a1a1a"
                elide: Text.ElideRight
                visible: searchInput.text.length > 0
              }

              Text {
                visible: searchInput.text.length === 0
                text: "Type here to search apps, settings, and documents..."
                color: startWindow.isDark ? Qt.rgba(1, 1, 1, 0.70) : Qt.rgba(0, 0, 0, 0.60)
                font.family: "Segoe UI"
                font.pixelSize: 12
                anchors.verticalCenter: parent.verticalCenter
              }

              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.IBeamCursor
                onClicked: searchInput.forceActiveFocus()
              }

              function updateSearch(val) {
                text = val
                startWindow.searchFilter = val
                if (val.trim().length > 0) startWindow.currentView = 2
                else startWindow.currentView = 0
              }

              Keys.onPressed: function(event) {
                if (event.key === Qt.Key_Backspace) {
                  if (text.length > 0) {
                    updateSearch(text.slice(0, -1))
                    event.accepted = true
                  }
                } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                  var res = startWindow.getFilteredApps()
                  if (res.length > 0) startWindow.runCmd(res[0].exec)
                  else if (text.trim().length > 0) startWindow.runCmd("omarchy-browser 'https://www.bing.com/search?q=" + encodeURIComponent(text.trim()) + "'")
                  event.accepted = true
                } else if (event.key === Qt.Key_Escape) {
                  updateSearch("")
                  event.accepted = true
                } else if (event.text && event.text.length > 0 && event.text >= ' ') {
                  if (text.length < 128) {
                    updateSearch(text + event.text)
                  }
                  event.accepted = true
                }
              }
            }

            Text {
              visible: searchInput.text.length > 0
              text: "✕"
              font.pixelSize: 11
              color: startWindow.isDark ? Qt.rgba(1, 1, 1, 0.70) : Qt.rgba(0, 0, 0, 0.60)
              Layout.alignment: Qt.AlignVCenter
              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  searchInput.text = ""
                  startWindow.currentView = 0
                }
              }
            }
          }
        }

        // 2. Main Body (Swappable between Pinned+Recommended, All Apps, and Search Results)
        Item {
          Layout.fillWidth: true
          Layout.fillHeight: true

          // VIEW 0: Pinned + Recommended View
          ColumnLayout {
            anchors.fill: parent
            visible: startWindow.currentView === 0
            spacing: 12

            // Pinned Header
            RowLayout {
              Layout.fillWidth: true
              Text {
                text: "Pinned"
                font.family: "Segoe UI"
                font.pixelSize: 13
                font.bold: true
                color: startWindow.isDark ? "#ffffff" : "#1a1a1a"
              }
              Item { Layout.fillWidth: true }
              Rectangle {
                implicitWidth: allAppsBtnText.implicitWidth + 16
                implicitHeight: 24
                radius: 4
                color: allAppsMouse.containsMouse ? (startWindow.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.05)) : "transparent"

                RowLayout {
                  anchors.centerIn: parent
                  spacing: 4
                  Text {
                    id: allAppsBtnText
                    text: "All apps"
                    font.family: "Segoe UI"
                    font.pixelSize: 11
                    color: startWindow.isDark ? Qt.rgba(1, 1, 1, 0.8) : Qt.rgba(0, 0, 0, 0.8)
                  }
                  Text {
                    text: "›"
                    font.pixelSize: 13
                    color: startWindow.isDark ? Qt.rgba(1, 1, 1, 0.6) : Qt.rgba(0, 0, 0, 0.6)
                  }
                }

                MouseArea {
                  id: allAppsMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: startWindow.currentView = 1
                }
              }
            }

            // 6-Column Pinned Apps Grid
            GridLayout {
              Layout.fillWidth: true
              columns: 6
              rowSpacing: 8
              columnSpacing: 4

              Repeater {
                model: startWindow.pinnedApps

                Rectangle {
                  implicitWidth: 92
                  implicitHeight: 74
                  radius: 6
                  color: tileMouse.containsMouse ? (startWindow.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.05)) : "transparent"
                  border.color: tileMouse.containsMouse ? (startWindow.isDark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.08)) : "transparent"
                  scale: tileMouse.containsMouse ? 1.02 : 1.0

                  Behavior on scale { NumberAnimation { duration: 100; easing.type: Easing.OutQuad } }

                  ColumnLayout {
                    anchors.centerIn: parent
                    spacing: 4

                    Item {
                      Layout.alignment: Qt.AlignHCenter
                      implicitWidth: 34
                      implicitHeight: 34

                      Image {
                        visible: modelData.iconUrl !== ""
                        anchors.fill: parent
                        source: modelData.iconUrl
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                        mipmap: true
                      }

                      Text {
                        visible: !modelData.iconUrl
                        anchors.centerIn: parent
                        text: modelData.icon || ""
                        font.pixelSize: 24
                      }
                    }

                    Text {
                      Layout.alignment: Qt.AlignHCenter
                      Layout.preferredWidth: 84
                      Layout.maximumWidth: 84
                      text: modelData.name
                      textFormat: Text.PlainText
                      font.family: "Segoe UI"
                      font.pixelSize: 11
                      color: startWindow.isDark ? "#ffffff" : "#1a1a1a"
                      elide: Text.ElideRight
                      horizontalAlignment: Text.AlignHCenter
                    }
                  }

                  MouseArea {
                    id: tileMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: startWindow.runCmd(modelData.exec)
                  }
                }
              }
            }

            // Recommended Header
            RowLayout {
              Layout.fillWidth: true
              Text {
                text: "Recommended"
                font.family: "Segoe UI"
                font.pixelSize: 13
                font.bold: true
                color: startWindow.isDark ? "#ffffff" : "#1a1a1a"
              }
              Item { Layout.fillWidth: true }
              Text {
                text: "More ›"
                font.family: "Segoe UI"
                font.pixelSize: 11
                color: startWindow.isDark ? Qt.rgba(1, 1, 1, 0.6) : Qt.rgba(0, 0, 0, 0.6)
              }
            }

            // Recommended Items (2 Columns)
            GridLayout {
              Layout.fillWidth: true
              columns: 2
              rowSpacing: 4
              columnSpacing: 12

              Repeater {
                model: startWindow.recommendedItems

                Rectangle {
                  Layout.fillWidth: true
                  implicitHeight: 38
                  radius: 5
                  color: recMouse.containsMouse ? (startWindow.isDark ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(0, 0, 0, 0.04)) : "transparent"

                  RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 8
                    spacing: 8

                    Text { text: modelData.icon; font.pixelSize: 18 }

                    ColumnLayout {
                      Layout.fillWidth: true
                      spacing: 0
                      Text {
                        text: modelData.name
                        textFormat: Text.PlainText
                        font.family: "Segoe UI"
                        font.pixelSize: 11
                        font.bold: true
                        color: startWindow.isDark ? "#ffffff" : "#1a1a1a"
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                      }
                      Text {
                        text: modelData.time
                        font.family: "Segoe UI"
                        font.pixelSize: 10
                        color: startWindow.isDark ? Qt.rgba(1, 1, 1, 0.5) : Qt.rgba(0, 0, 0, 0.5)
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                      }
                    }
                  }

                  MouseArea {
                    id: recMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: startWindow.runCmd(modelData.exec)
                  }
                }
              }
            }
          }

          // VIEW 1: All Apps A-Z Drawer
          ColumnLayout {
            anchors.fill: parent
            visible: startWindow.currentView === 1
            spacing: 8

            RowLayout {
              Layout.fillWidth: true
              Rectangle {
                implicitWidth: backBtnText.implicitWidth + 16
                implicitHeight: 24
                radius: 4
                color: backMouse.containsMouse ? (startWindow.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.05)) : "transparent"
                RowLayout {
                  anchors.centerIn: parent
                  spacing: 4
                  Text { text: "‹"; font.pixelSize: 13; color: startWindow.isDark ? "#ffffff" : "#1a1a1a" }
                  Text { id: backBtnText; text: "Back to Pinned"; font.family: "Segoe UI"; font.pixelSize: 11; color: startWindow.isDark ? "#ffffff" : "#1a1a1a" }
                }
                MouseArea {
                  id: backMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: startWindow.currentView = 0
                }
              }
              Item { Layout.fillWidth: true }
              Text { text: "All applications"; font.family: "Segoe UI"; font.pixelSize: 12; font.bold: true; color: startWindow.isDark ? Qt.rgba(1, 1, 1, 0.6) : Qt.rgba(0, 0, 0, 0.6) }
            }

            ListView {
              Layout.fillWidth: true
              Layout.fillHeight: true
              clip: true
              model: startWindow.allAppsList
              spacing: 2
              boundsBehavior: Flickable.StopAtBounds

              delegate: Rectangle {
                width: parent.width
                implicitHeight: 34
                radius: 4
                color: allAppItemMouse.containsMouse ? (startWindow.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.05)) : "transparent"

                RowLayout {
                  anchors.fill: parent
                  anchors.leftMargin: 8
                  anchors.rightMargin: 8
                  spacing: 10

                  Item {
                    implicitWidth: 20
                    implicitHeight: 20
                    Image {
                      visible: modelData.iconUrl !== ""
                      anchors.fill: parent
                      source: modelData.iconUrl
                      fillMode: Image.PreserveAspectFit
                      smooth: true
                    }
                    Text {
                      visible: modelData.iconUrl === ""
                      anchors.centerIn: parent
                      text: modelData.icon
                      font.pixelSize: 16
                    }
                  }

                  Text {
                    text: modelData.name
                    textFormat: Text.PlainText
                    font.family: "Segoe UI"
                    font.pixelSize: 11
                    color: startWindow.isDark ? "#ffffff" : "#1a1a1a"
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                  }
                }

                MouseArea {
                  id: allAppItemMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: startWindow.runCmd(modelData.exec)
                }
              }
            }
          }

          // VIEW 2: Search Results
          ColumnLayout {
            anchors.fill: parent
            visible: startWindow.currentView === 2
            spacing: 6

            Text {
              text: "Search Results (" + startWindow.getFilteredApps().length + ")"
              font.family: "Segoe UI"
              font.pixelSize: 12
              font.bold: true
              color: startWindow.isDark ? Qt.rgba(1, 1, 1, 0.6) : Qt.rgba(0, 0, 0, 0.6)
            }

            ListView {
              Layout.fillWidth: true
              Layout.fillHeight: true
              clip: true
              model: startWindow.getFilteredApps()
              spacing: 2

              delegate: Rectangle {
                width: parent.width
                implicitHeight: 36
                radius: 4
                color: searchResMouse.containsMouse ? (startWindow.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.05)) : "transparent"

                RowLayout {
                  anchors.fill: parent
                  anchors.leftMargin: 8
                  anchors.rightMargin: 8
                  spacing: 10

                  Item {
                    implicitWidth: 22
                    implicitHeight: 22
                    Image {
                      visible: modelData.iconUrl !== ""
                      anchors.fill: parent
                      source: modelData.iconUrl
                      fillMode: Image.PreserveAspectFit
                    }
                    Text {
                      visible: modelData.iconUrl === ""
                      anchors.centerIn: parent
                      text: modelData.icon
                      font.pixelSize: 16
                    }
                  }

                  ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    Text {
                      text: modelData.name
                      textFormat: Text.PlainText
                      font.family: "Segoe UI"
                      font.pixelSize: 11
                      font.bold: true
                      color: startWindow.isDark ? "#ffffff" : "#1a1a1a"
                      Layout.fillWidth: true
                      elide: Text.ElideRight
                    }
                    Text {
                      text: modelData.exec
                      font.family: "Segoe UI"
                      font.pixelSize: 9
                      color: startWindow.isDark ? Qt.rgba(1, 1, 1, 0.70) : Qt.rgba(0, 0, 0, 0.60)
                      Layout.fillWidth: true
                      elide: Text.ElideRight
                    }
                  }
                }

                MouseArea {
                  id: searchResMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: startWindow.runCmd(modelData.exec)
                }
              }
            }
          }
        }

        // 3. User Profile & Power Hub Footer Bar
        Rectangle {
          Layout.fillWidth: true
          implicitHeight: 52
          radius: 8
          color: startWindow.isDark ? Qt.rgba(0, 0, 0, 0.28) : Qt.rgba(0, 0, 0, 0.05)

          RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 12

            // User Info Pill
            Rectangle {
              id: userPill
              implicitHeight: 40
              implicitWidth: userRow.implicitWidth + 16
              radius: 6
              color: userMouse.containsMouse || startWindow.showUserPopup ? (startWindow.isDark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.06)) : "transparent"

              RowLayout {
                id: userRow
                anchors.centerIn: parent
                spacing: 10

                Rectangle {
                  width: 30
                  height: 30
                  radius: 15
                  color: "#0078d4"
                  Text {
                    anchors.centerIn: parent
                    text: startWindow.userName.charAt(0).toUpperCase()
                    font.family: "Segoe UI"
                    font.pixelSize: 13
                    font.bold: true
                    color: "#ffffff"
                  }
                }

                ColumnLayout {
                  spacing: 1
                  Text {
                    text: startWindow.userName
                    font.family: "Segoe UI"
                    font.pixelSize: 12
                    font.bold: true
                    color: startWindow.isDark ? "#ffffff" : "#1a1a1a"
                  }
                  Text {
                    text: "Local Account"
                    font.family: "Segoe UI"
                    font.pixelSize: 10
                    color: startWindow.isDark ? Qt.rgba(1, 1, 1, 0.55) : Qt.rgba(0, 0, 0, 0.55)
                  }
                }
              }

              MouseArea {
                id: userMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  startWindow.showUserPopup = !startWindow.showUserPopup
                  if (startWindow.showUserPopup) startWindow.showPowerPopup = false
                }
              }
            }

            Item { Layout.fillWidth: true }

            // Power Button
            Rectangle {
              implicitWidth: 36
              implicitHeight: 36
              radius: 6
              color: powerMouse.containsMouse || startWindow.showPowerPopup ? (startWindow.isDark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0, 0, 0, 0.08)) : "transparent"

              Text {
                anchors.centerIn: parent
                text: "⏻"
                font.pixelSize: 16
                color: startWindow.isDark ? "#ffffff" : "#1a1a1a"
              }

              MouseArea {
                id: powerMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  startWindow.showPowerPopup = !startWindow.showPowerPopup
                  if (startWindow.showPowerPopup) startWindow.showUserPopup = false
                }
              }
            }
          }
        }
      }

      // Windows 11 User Account Flyout Popup
      Rectangle {
        id: userFlyout
        visible: startWindow.showUserPopup
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 64
        anchors.left: parent.left
        anchors.leftMargin: 18
        implicitWidth: 200
        implicitHeight: userCol.implicitHeight + 16
        radius: 8
        color: startWindow.isDark ? Qt.rgba(0.16, 0.17, 0.22, 0.98) : Qt.rgba(0.98, 0.98, 1.0, 0.98)
        border.color: startWindow.isDark ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(0, 0, 0, 0.12)
        border.width: 1
        z: 99

        ColumnLayout {
          id: userCol
          anchors.fill: parent
          anchors.margins: 6
          spacing: 3

          Rectangle {
            Layout.fillWidth: true
            height: 34
            radius: 4
            color: u1.containsMouse ? (startWindow.isDark ? "#0078d4" : "#0067c0") : "transparent"
            RowLayout {
              anchors.fill: parent
              anchors.leftMargin: 8; anchors.rightMargin: 8
              spacing: 8
              Text { text: "🔒"; font.pixelSize: 13 }
              ColumnLayout {
                spacing: 0
                Text { text: "Lock"; font.family: "Segoe UI"; font.pixelSize: 11; font.bold: true; color: u1.containsMouse ? "#ffffff" : (startWindow.isDark ? "#ffffff" : "#111111") }
                Text { text: "Locks this PC"; font.family: "Segoe UI"; font.pixelSize: 9; color: u1.containsMouse ? Qt.rgba(1, 1, 1, 0.8) : (startWindow.isDark ? Qt.rgba(1, 1, 1, 0.5) : Qt.rgba(0, 0, 0, 0.5)) }
              }
            }
            MouseArea { id: u1; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: startWindow.runCmd("loginctl lock-session") }
          }

          Rectangle {
            Layout.fillWidth: true
            height: 34
            radius: 4
            color: u2.containsMouse ? (startWindow.isDark ? "#0078d4" : "#0067c0") : "transparent"
            RowLayout {
              anchors.fill: parent
              anchors.leftMargin: 8; anchors.rightMargin: 8
              spacing: 8
              Text { text: "⚙️"; font.pixelSize: 13 }
              ColumnLayout {
                spacing: 0
                Text { text: "Account settings"; font.family: "Segoe UI"; font.pixelSize: 11; font.bold: true; color: u2.containsMouse ? "#ffffff" : (startWindow.isDark ? "#ffffff" : "#111111") }
                Text { text: "Change account options"; font.family: "Segoe UI"; font.pixelSize: 9; color: u2.containsMouse ? Qt.rgba(1, 1, 1, 0.8) : (startWindow.isDark ? Qt.rgba(1, 1, 1, 0.5) : Qt.rgba(0, 0, 0, 0.5)) }
              }
            }
            MouseArea { id: u2; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: startWindow.runCmd("omarchy-undercover-settings") }
          }

          Rectangle {
            Layout.fillWidth: true
            height: 34
            radius: 4
            color: u3.containsMouse ? (startWindow.isDark ? "#0078d4" : "#0067c0") : "transparent"
            RowLayout {
              anchors.fill: parent
              anchors.leftMargin: 8; anchors.rightMargin: 8
              spacing: 8
              Text { text: "🚪"; font.pixelSize: 13 }
              ColumnLayout {
                spacing: 0
                Text { text: "Sign out"; font.family: "Segoe UI"; font.pixelSize: 11; font.bold: true; color: u3.containsMouse ? "#ffffff" : (startWindow.isDark ? "#ffffff" : "#111111") }
                Text { text: "Closes session"; font.family: "Segoe UI"; font.pixelSize: 9; color: u3.containsMouse ? Qt.rgba(1, 1, 1, 0.8) : (startWindow.isDark ? Qt.rgba(1, 1, 1, 0.5) : Qt.rgba(0, 0, 0, 0.5)) }
              }
            }
            MouseArea { id: u3; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: startWindow.runCmd("hyprctl dispatch exit") }
          }
        }
      }

      // Windows 11 Power Flyout Popup (Redesigned Fluent 2)
      Rectangle {
        id: powerFlyout
        visible: startWindow.showPowerPopup
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 64
        anchors.right: parent.right
        anchors.rightMargin: 18
        implicitWidth: 210
        implicitHeight: powerCol.implicitHeight + 16
        radius: 8
        color: startWindow.isDark ? Qt.rgba(0.16, 0.17, 0.22, 0.98) : Qt.rgba(0.98, 0.98, 1.0, 0.98)
        border.color: startWindow.isDark ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(0, 0, 0, 0.12)
        border.width: 1
        z: 99

        ColumnLayout {
          id: powerCol
          anchors.fill: parent
          anchors.margins: 6
          spacing: 3

          Rectangle {
            Layout.fillWidth: true
            height: 34
            radius: 4
            color: p1.containsMouse ? (startWindow.isDark ? "#0078d4" : "#0067c0") : "transparent"
            RowLayout {
              anchors.fill: parent
              anchors.leftMargin: 8; anchors.rightMargin: 8
              spacing: 8
              Text { text: "🌙"; font.pixelSize: 13 }
              ColumnLayout {
                spacing: 0
                Text { text: "Sleep"; font.family: "Segoe UI"; font.pixelSize: 11; font.bold: true; color: p1.containsMouse ? "#ffffff" : (startWindow.isDark ? "#ffffff" : "#111111") }
                Text { text: "Saves session & low-power"; font.family: "Segoe UI"; font.pixelSize: 9; color: p1.containsMouse ? Qt.rgba(1, 1, 1, 0.8) : (startWindow.isDark ? Qt.rgba(1, 1, 1, 0.5) : Qt.rgba(0, 0, 0, 0.5)) }
              }
            }
            MouseArea { id: p1; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: startWindow.runCmd("loginctl suspend") }
          }

          Rectangle {
            Layout.fillWidth: true
            height: 34
            radius: 4
            color: p2.containsMouse ? (startWindow.isDark ? "#0078d4" : "#0067c0") : "transparent"
            RowLayout {
              anchors.fill: parent
              anchors.leftMargin: 8; anchors.rightMargin: 8
              spacing: 8
              Text { text: "🔄"; font.pixelSize: 13 }
              ColumnLayout {
                spacing: 0
                Text { text: "Restart"; font.family: "Segoe UI"; font.pixelSize: 11; font.bold: true; color: p2.containsMouse ? "#ffffff" : (startWindow.isDark ? "#ffffff" : "#111111") }
                Text { text: "Closes apps and restarts PC"; font.family: "Segoe UI"; font.pixelSize: 9; color: p2.containsMouse ? Qt.rgba(1, 1, 1, 0.8) : (startWindow.isDark ? Qt.rgba(1, 1, 1, 0.5) : Qt.rgba(0, 0, 0, 0.5)) }
              }
            }
            MouseArea { id: p2; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: startWindow.runCmd("loginctl reboot") }
          }

          Rectangle {
            Layout.fillWidth: true
            height: 34
            radius: 4
            color: p3.containsMouse ? (startWindow.isDark ? "#0078d4" : "#0067c0") : "transparent"
            RowLayout {
              anchors.fill: parent
              anchors.leftMargin: 8; anchors.rightMargin: 8
              spacing: 8
              Text { text: "⏻"; font.pixelSize: 13; color: p3.containsMouse ? "#ffffff" : "#ff5555" }
              ColumnLayout {
                spacing: 0
                Text { text: "Shut down"; font.family: "Segoe UI"; font.pixelSize: 11; font.bold: true; color: p3.containsMouse ? "#ffffff" : (startWindow.isDark ? "#ffffff" : "#111111") }
                Text { text: "Closes apps and powers off"; font.family: "Segoe UI"; font.pixelSize: 9; color: p3.containsMouse ? Qt.rgba(1, 1, 1, 0.8) : (startWindow.isDark ? Qt.rgba(1, 1, 1, 0.5) : Qt.rgba(0, 0, 0, 0.5)) }
              }
            }
            MouseArea { id: p3; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: startWindow.runCmd("loginctl poweroff") }
          }

          Rectangle {
            Layout.fillWidth: true
            height: 34
            radius: 4
            color: p4.containsMouse ? (startWindow.isDark ? "#0078d4" : "#0067c0") : "transparent"
            RowLayout {
              anchors.fill: parent
              anchors.leftMargin: 8; anchors.rightMargin: 8
              spacing: 8
              Text { text: "🔒"; font.pixelSize: 13 }
              ColumnLayout {
                spacing: 0
                Text { text: "Lock"; font.family: "Segoe UI"; font.pixelSize: 11; font.bold: true; color: p4.containsMouse ? "#ffffff" : (startWindow.isDark ? "#ffffff" : "#111111") }
                Text { text: "Locks the workstation"; font.family: "Segoe UI"; font.pixelSize: 9; color: p4.containsMouse ? Qt.rgba(1, 1, 1, 0.8) : (startWindow.isDark ? Qt.rgba(1, 1, 1, 0.5) : Qt.rgba(0, 0, 0, 0.5)) }
              }
            }
            MouseArea { id: p4; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: startWindow.runCmd("loginctl lock-session") }
          }

          Rectangle {
            Layout.fillWidth: true
            height: 34
            radius: 4
            color: p5.containsMouse ? (startWindow.isDark ? "#0078d4" : "#0067c0") : "transparent"
            RowLayout {
              anchors.fill: parent
              anchors.leftMargin: 8; anchors.rightMargin: 8
              spacing: 8
              Text { text: "🚪"; font.pixelSize: 13 }
              ColumnLayout {
                spacing: 0
                Text { text: "Sign out"; font.family: "Segoe UI"; font.pixelSize: 11; font.bold: true; color: p5.containsMouse ? "#ffffff" : (startWindow.isDark ? "#ffffff" : "#111111") }
                Text { text: "Closes session"; font.family: "Segoe UI"; font.pixelSize: 9; color: p5.containsMouse ? Qt.rgba(1, 1, 1, 0.8) : (startWindow.isDark ? Qt.rgba(1, 1, 1, 0.5) : Qt.rgba(0, 0, 0, 0.5)) }
              }
            }
            MouseArea { id: p5; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: startWindow.runCmd("hyprctl dispatch exit") }
          }
        }
      }
    }
  }
}
