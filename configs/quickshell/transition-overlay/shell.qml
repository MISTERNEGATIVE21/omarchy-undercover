import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

ShellRoot {
  id: root

  readonly property string statePath: Quickshell.env("UNDERCOVER_TRANSITION_FILE")
    || ((Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/omarchy-undercover-transition.json")

  property string mode: "win11"      // "win11" | "mac" | "omarchy"
  property string variant: "dark"    // "dark" | "light"
  property string phase: "active"    // "active" | "done"
  property string statusText: ""
  property string doneTitle: ""
  property string doneSubtitle: ""
  property int phraseIndex: 0
  property real surfaceOpacity: 0.0
  property real headlineOpacity: 1.0
  property bool closing: false
  property bool readyWritten: false

  readonly property bool isMac: root.mode === "mac"
  readonly property bool isWin: root.mode === "win11" || root.mode === "windows"
  readonly property bool isLight: root.isMac && root.variant === "light"

  readonly property color bgTop: root.isWin
    ? "#063b78"
    : (root.isMac ? (root.isLight ? "#f4f4f7" : "#0b0c10") : "#11131b")
  readonly property color bgMid: root.isWin
    ? "#052d5c"
    : (root.isMac ? (root.isLight ? "#e8e8ee" : "#121319") : "#151926")
  readonly property color bgBot: root.isWin
    ? "#031b38"
    : (root.isMac ? (root.isLight ? "#dcdce4" : "#07080b") : "#0c0e14")
  readonly property color fgPrimary: root.isLight ? "#1d1d1f" : "#ffffff"
  readonly property color fgSecondary: root.isLight ? Qt.rgba(0.11, 0.11, 0.12, 0.68) : Qt.rgba(1, 1, 1, 0.72)
  readonly property color accentGlow: root.isWin
    ? Qt.rgba(0.24, 0.62, 1.0, 0.24)
    : (root.isMac ? (root.isLight ? Qt.rgba(0.0, 0.48, 1.0, 0.10) : Qt.rgba(0.32, 0.56, 1.0, 0.14)) : Qt.rgba(0.45, 0.72, 0.96, 0.14))
  readonly property string fontFamily: root.isWin
    ? "Segoe UI, Inter, sans-serif"
    : (root.isMac ? "SF Pro Display, SF Pro Text, Inter, sans-serif" : "Inter, sans-serif")

  readonly property var phrases: root.isWin
    ? [
        "Hi",
        "Getting things ready for you",
        "This might take a moment",
        "Almost there"
      ]
    : (root.isMac
        ? [
            "Setting up your Mac",
            "Preparing your desktop",
            "Polishing the details",
            "Almost ready"
          ]
        : [
            "Returning to Omarchy",
            "Restoring your workspace",
            "Bringing everything back",
            "Almost back"
          ])

  readonly property string activeHeadline: {
    if (root.phase === "done") {
      if (root.doneTitle !== "") return root.doneTitle
      if (root.isWin) return "Welcome"
      if (root.isMac) return "Ready"
      return "Welcome back"
    }
    var list = root.phrases
    return list[root.phraseIndex % list.length]
  }

  readonly property string activeSubtitle: {
    if (root.phase === "done") {
      if (root.doneSubtitle !== "") return root.doneSubtitle
      if (root.isWin) return "Windows 11 is ready"
      if (root.isMac) return "macOS is ready"
      return "Your original desktop is restored"
    }
    if (root.statusText !== "") return root.statusText
    if (root.isWin) return "Preparing Windows 11 desktop..."
    if (root.isMac) return "Applying macOS appearance..."
    return "Restoring your Omarchy desktop..."
  }

  function applyStateText(raw) {
    var txt = String(raw || "").trim()
    if (!txt) return
    try {
      var data = JSON.parse(txt)
      if (data.mode) {
        var m = String(data.mode).toLowerCase()
        if (m.indexOf("win") !== -1) root.mode = "win11"
        else if (m.indexOf("mac") !== -1 || m.indexOf("ios") !== -1) root.mode = "mac"
        else root.mode = "omarchy"
      }
      if (data.variant) root.variant = String(data.variant).toLowerCase()
      if (data.status !== undefined) root.statusText = String(data.status || "")
      if (data.doneTitle !== undefined) root.doneTitle = String(data.doneTitle || "")
      if (data.doneSubtitle !== undefined) root.doneSubtitle = String(data.doneSubtitle || "")
      if (data.phase === "done" && !root.closing) {
        root.finish()
      }
    } catch (e) {}
  }

  function finish() {
    if (root.closing) return
    root.closing = true
    phraseTimer.stop()
    watchdogTimer.stop()
    root.phase = "done"
    root.headlineOpacity = 1.0
    holdDoneTimer.restart()
  }

  Component.onCompleted: {
    // Trigger initial fade-in on next frame
    fadeInTimer.start()
  }

  Timer {
    id: fadeInTimer
    interval: 16
    repeat: false
    onTriggered: {
      root.surfaceOpacity = 1.0
      if (!root.readyWritten) {
        root.readyWritten = true
        readyTimer.start()
      }
    }
  }

  // Signal caller once fade-in completes so desktop teardown happens strictly behind the opaque veil
  Timer {
    id: readyTimer
    interval: 280
    repeat: false
    onTriggered: {
      var readyFile = root.statePath + ".ready"
      Quickshell.execDetached(["touch", readyFile])
    }
  }

  Timer {
    id: holdDoneTimer
    interval: 520
    repeat: false
    onTriggered: {
      root.surfaceOpacity = 0.0
      quitTimer.restart()
    }
  }

  Timer {
    id: quitTimer
    interval: 420
    repeat: false
    onTriggered: Qt.quit()
  }

  // Safety watchdog so a crashed switch script can never trap the screen behind the overlay
  Timer {
    id: watchdogTimer
    interval: 35000
    running: true
    repeat: false
    onTriggered: root.finish()
  }

  // Cross-fade soothing headline phrases while waiting
  Timer {
    id: phraseTimer
    interval: 2300
    running: !root.closing
    repeat: true
    onTriggered: phraseSwapOut.restart()
  }

  SequentialAnimation {
    id: phraseSwapOut
    NumberAnimation { target: root; property: "headlineOpacity"; to: 0.0; duration: 220; easing.type: Easing.InOutQuad }
    ScriptAction { script: root.phraseIndex = root.phraseIndex + 1 }
    NumberAnimation { target: root; property: "headlineOpacity"; to: 1.0; duration: 360; easing.type: Easing.OutCubic }
  }

  // Watch state JSON for live status updates and phase="done"
  FileView {
    id: stateWatcher
    path: root.statePath
    watchChanges: true
    printErrors: false
    onLoaded: root.applyStateText(text())
    onFileChanged: {
      reload()
      root.applyStateText(text())
    }
    onLoadFailed: {}
  }

  // Backup poll covers atomic rename replacements where filesystem watchers may drop an event
  Timer {
    interval: 200
    running: !root.closing
    repeat: true
    onTriggered: stateWatcher.reload()
  }

  Variants {
    model: Quickshell.screens

    PanelWindow {
      id: overlayWin
      required property var modelData

      screen: modelData
      visible: true
      color: "transparent"
      exclusionMode: ExclusionMode.Ignore

      WlrLayershell.namespace: "omarchy-undercover-transition"
      WlrLayershell.layer: WlrLayer.Overlay
      WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

      anchors {
        top: true
        bottom: true
        left: true
        right: true
      }

      Item {
        id: backdrop
        anchors.fill: parent
        opacity: root.surfaceOpacity

        Behavior on opacity {
          NumberAnimation {
            duration: root.closing ? 380 : 260
            easing.type: Easing.InOutCubic
          }
        }

        // Calm vertical gradient backdrop
        Rectangle {
          anchors.fill: parent
          gradient: Gradient {
            GradientStop { position: 0.0; color: root.bgTop }
            GradientStop { position: 0.55; color: root.bgMid }
            GradientStop { position: 1.0; color: root.bgBot }
          }
        }

        // Subtle breathing ambient aura
        Rectangle {
          id: aura
          width: Math.max(overlayWin.width, overlayWin.height) * 0.72
          height: width
          radius: width / 2
          anchors.centerIn: parent
          color: root.accentGlow
          opacity: 0.65

          SequentialAnimation on scale {
            running: true
            loops: Animation.Infinite
            NumberAnimation { from: 0.92; to: 1.08; duration: 3200; easing.type: Easing.InOutSine }
            NumberAnimation { from: 1.08; to: 0.92; duration: 3200; easing.type: Easing.InOutSine }
          }
          SequentialAnimation on opacity {
            running: true
            loops: Animation.Infinite
            NumberAnimation { from: 0.45; to: 0.85; duration: 3200; easing.type: Easing.InOutSine }
            NumberAnimation { from: 0.85; to: 0.45; duration: 3200; easing.type: Easing.InOutSine }
          }
        }

        // Center content stack
        ColumnLayout {
          anchors.centerIn: parent
          spacing: 22
          width: Math.min(parent.width - 96, 680)

          // Soothing headline
          Text {
            Layout.alignment: Qt.AlignHCenter
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            text: root.activeHeadline
            color: root.fgPrimary
            font.family: root.fontFamily
            font.pixelSize: root.isMac ? 38 : 42
            font.weight: root.isMac ? Font.Light : Font.Normal
            opacity: root.headlineOpacity
          }

          // Mode-specific loader indicator / completion checkmark
          Item {
            Layout.alignment: Qt.AlignHCenter
            width: 56
            height: 56

            // Completion checkmark
            Rectangle {
              anchors.centerIn: parent
              width: 44
              height: 44
              radius: 22
              visible: root.phase === "done"
              color: root.isLight ? Qt.rgba(0.16, 0.78, 0.25, 0.16) : Qt.rgba(1, 1, 1, 0.14)
              border.color: root.isLight ? "#28c840" : Qt.rgba(1, 1, 1, 0.45)
              border.width: 1.5

              Text {
                anchors.centerIn: parent
                text: "✓"
                color: root.isLight ? "#1b8a2f" : "#ffffff"
                font.pixelSize: 22
                font.weight: Font.Medium
              }
            }

            // Windows 11 orbiting fluent dots
            Item {
              id: winSpinner
              anchors.centerIn: parent
              width: 46
              height: 46
              visible: root.phase !== "done" && root.isWin

              property real angle: 0
              NumberAnimation on angle {
                running: winSpinner.visible
                from: 0
                to: 360
                duration: 2100
                loops: Animation.Infinite
              }

              Repeater {
                model: 6
                Item {
                  required property int index
                  anchors.centerIn: parent
                  width: 46
                  height: 46
                  rotation: winSpinner.angle - index * 28

                  Rectangle {
                    width: 6
                    height: 6
                    radius: 3
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: parent.top
                    color: "#ffffff"
                    opacity: Math.max(0.18, 1.0 - index * 0.14)
                  }
                }
              }
            }

            // macOS 12-tick radial spinner
            Item {
              id: macSpinner
              anchors.centerIn: parent
              width: 42
              height: 42
              visible: root.phase !== "done" && root.isMac

              property int tickStep: 0
              Timer {
                interval: 75
                running: macSpinner.visible
                repeat: true
                onTriggered: macSpinner.tickStep = (macSpinner.tickStep + 1) % 12
              }

              Repeater {
                model: 12
                Item {
                  required property int index
                  anchors.centerIn: parent
                  width: 42
                  height: 42
                  rotation: index * 30

                  Rectangle {
                    width: 3.2
                    height: 10
                    radius: 1.6
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: parent.top
                    color: root.fgPrimary
                    opacity: {
                      var dist = (macSpinner.tickStep - index + 12) % 12
                      return Math.max(0.16, 1.0 - dist * 0.08)
                    }
                  }
                }
              }
            }

            // Omarchy minimal rotating ring
            Item {
              id: omarchySpinner
              anchors.centerIn: parent
              width: 44
              height: 44
              visible: root.phase !== "done" && !root.isWin && !root.isMac

              RotationAnimator on rotation {
                running: omarchySpinner.visible
                from: 0
                to: 360
                duration: 1200
                loops: Animation.Infinite
              }

              Canvas {
                anchors.fill: parent
                onPaint: {
                  var ctx = getContext("2d")
                  ctx.reset()
                  ctx.lineWidth = 3
                  ctx.lineCap = "round"
                  ctx.strokeStyle = "rgba(255, 255, 255, 0.16)"
                  ctx.beginPath()
                  ctx.arc(22, 22, 18, 0, Math.PI * 2)
                  ctx.stroke()

                  ctx.strokeStyle = "rgba(130, 185, 245, 0.95)"
                  ctx.beginPath()
                  ctx.arc(22, 22, 18, -Math.PI / 2, Math.PI / 5)
                  ctx.stroke()
                }
              }
            }
          }

          // Live soothing status line
          Text {
            Layout.alignment: Qt.AlignHCenter
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            text: root.activeSubtitle
            color: root.fgSecondary
            font.family: root.fontFamily
            font.pixelSize: 15
            font.weight: Font.Normal
          }

          // Gentle reassurance note
          Text {
            visible: root.phase !== "done"
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 8
            horizontalAlignment: Text.AlignHCenter
            text: root.isWin
              ? "Please keep your screen on while we finish setting up"
              : (root.isMac ? "Please wait a moment while your desktop adjusts" : "Your open windows will be right where you left them")
            color: root.isLight ? Qt.rgba(0.11, 0.11, 0.12, 0.45) : Qt.rgba(1, 1, 1, 0.45)
            font.family: root.fontFamily
            font.pixelSize: 12
          }
        }
      }
    }
  }
}
