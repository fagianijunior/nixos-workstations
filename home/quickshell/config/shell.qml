import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "./monitors"
import "./calendar"
import "./notifications"
import "./battery"
import "./taskwarrior"
import "./github"
import "./pomodoro"


PanelWindow {
    id: rootPanel
    anchors {
        top: true
        bottom: true
        right: true
    }

    property int minWidth: 200
    property int preferredWidth: 200
    property bool sensitiveData: false

    implicitWidth: 200
    exclusiveZone: 200
    color: Qt.rgba(36/255, 39/255, 58/255, 0.7) // Catppuccin Macchiato Base color with transparency

    // Módulos habilitados/desabilitados via ~/.config/quickshell-settings/config.json
    // Formato: { "modules": { "pomodoro": false, "github": false, "time": false } }
    // Módulos ausentes (ou arquivo inexistente/inválido) ficam habilitados.
    // Opcional: "gpuName": "AMD Radeon RX 7800 XT" (nome da placa de vídeo)
    // Nomes: cpu, gpu, memory, battery, disk, network, calendar, tasks, time,
    //        pomodoro, github, notifications
    property var moduleSettings: ({})
    // Nome da placa de vídeo exibido no módulo gpu (campo "gpuName" do config.json).
    // Vazio = exibe apenas "GPU".
    property string gpuName: ""

    function moduleEnabled(name) {
        return rootPanel.moduleSettings[name] !== false
    }

    FileView {
        id: userConfigFile
        path: Quickshell.env("HOME") + "/.config/quickshell-settings/config.json"
        blockLoading: true
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                let cfg = JSON.parse(userConfigFile.text())
                rootPanel.moduleSettings = (cfg && cfg.modules && typeof cfg.modules === "object") ? cfg.modules : {}
                rootPanel.gpuName = (cfg && typeof cfg.gpuName === "string") ? cfg.gpuName.trim() : ""
            } catch (e) {
                console.warn("config.json inválido, usando padrão:", e.toString())
                rootPanel.moduleSettings = {}
                rootPanel.gpuName = ""
            }
        }
        onLoadFailed: {
            rootPanel.moduleSettings = {}
            rootPanel.gpuName = ""
        }
    }

    Component.onCompleted: {
        checksensitiveDataProcess.running = true
    }

    Process {
        id: checksensitiveDataProcess
        command: ["dunstctl", "is-paused"]
        stdout: StdioCollector {
            onStreamFinished: {
                rootPanel.sensitiveData = (this.text.trim() === "true")
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                // Ignora erros, pode ser que o dunst não esteja rodando
            }
        }
    }

    Process {
        id: dunstPauseToggleProcess
        command: ["dunstctl", "set-paused", "toggle"]
        stdout: StdioCollector {
            onStreamFinished: {
                checksensitiveDataProcess.running = true
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                checksensitiveDataProcess.running = true
            }
        }
    }

    Row {
        anchors.right: parent.right
        spacing: 4
        z: 1

        Button {
            id: inhibitButton
            text: inhibitActive ? "☕" : "💤"
            property bool inhibitActive: false
            implicitWidth: 24
            implicitHeight: 24

            onClicked: {
                if (inhibitActive) {
                    cancelInhibitProcess.running = true
                } else {
                    // Inibe sleep indefinidamente (999h ~ 41 dias)
                    inhibitProcess.command = ["systemd-inhibit", "--what=sleep", "sleep", "3596400"]
                    inhibitProcess.running = true
                    inhibitActive = true
                }
            }
            contentItem: Text {
                text: inhibitButton.text
                color: "#cad3f5"
                font.pixelSize: 16
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }
            background: Rectangle {
                color: parent.pressed ? "#585b70" : "#313244"
                border.color: inhibitButton.inhibitActive ? "#a6e3a1" : "#6c7086"
                border.width: 1
                radius: 5
            }
        }

        Button {
            id: pauseButton
            text: rootPanel.sensitiveData ? "⊙" : "⊘"
            implicitWidth: 24
            implicitHeight: 24
            onClicked: {
                dunstPauseToggleProcess.running = true
            }
            contentItem: Text {
                text: pauseButton.text
                color: "#cad3f5"
                font.pixelSize: 16
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }
            background: Rectangle {
                color: parent.pressed ? "#585b70" : "#312444"
                border.color: "#6c7086"
                border.width: 1
                radius: 5
            }
        }
    }

    Process {
        id: inhibitProcess
        // command setado dinamicamente antes de rodar
        stdout: StdioCollector {
            onStreamFinished: {
                // sleep terminou (improvável, mas trata)
                inhibitButton.inhibitActive = false
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                if (this.text.trim() !== "") {
                    console.error("Inhibit error:", this.text.trim())
                }
                inhibitButton.inhibitActive = false
            }
        }
    }

    Process {
        id: cancelInhibitProcess
        command: ["pkill", "-f", "systemd-inhibit --what=sleep"]
        stdout: StdioCollector {
            onStreamFinished: {
                inhibitButton.inhibitActive = false
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                inhibitButton.inhibitActive = false
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 5
        clip: true

        // HOSTNAME
        Text {
            id: hostname
            text: "carregando..."
            font.pixelSize: 12
            font.bold: true
            color: "#cad3f5"
            horizontalAlignment: Text.AlignHLeft
            Layout.alignment: Qt.AlignHCenter
            Layout.fillWidth: true
            elide: Text.ElideRight
            wrapMode: Text.WordWrap
        }
        Process {
            id: hostProcess
            command: ["uname", "-rn"]
            running: true
            stdout: StdioCollector {
                onStreamFinished: {
                    hostname.text = this.text.trim()
                    hostProcess.running = false
                }
            }
        }

        // DATA E HORA
        Text {
            id: clock
            font.pixelSize: 10
            font.bold: true
            color: "#cad3f5"
            horizontalAlignment: Text.AlignHLeft
            Layout.alignment: Qt.AlignHCenter
            Layout.fillWidth: true

            Timer {
                interval: 60000
                running: true
                repeat: true
                triggeredOnStart: true
                onTriggered: {
                    clock.text = Qt.formatDateTime(new Date(), "HH:mm - dd/MMM/yyyy")
                }
            }
        }

        // SCROLLVIEW PRINCIPAL - Todo conteúdo a partir de Agenda
        ScrollView {
            id: mainScrollView
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true

            contentWidth: availableWidth
            ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
            ScrollBar.vertical.policy: ScrollBar.AsNeeded

            ColumnLayout {
                width: mainScrollView.availableWidth
                implicitWidth: mainScrollView.availableWidth
                spacing: 5

                // MONITORES DE SISTEMA
                Loader {
                    active: rootPanel.moduleEnabled("cpu")
                    visible: active
                    Layout.fillWidth: true
                    sourceComponent: CpuMonitor {
                        graphHeight: Math.max(20, rootPanel.width * 0.2)
                    }
                }
                Loader {
                    active: rootPanel.moduleEnabled("gpu")
                    visible: active
                    Layout.fillWidth: true
                    sourceComponent: GpuMonitor {
                        gpuNameOverride: rootPanel.gpuName
                        graphHeight: Math.max(20, rootPanel.width * 0.2)
                    }
                }
                Loader {
                    active: rootPanel.moduleEnabled("memory")
                    visible: active
                    Layout.fillWidth: true
                    sourceComponent: MemoryMonitor {
                        graphHeight: Math.max(20, rootPanel.width * 0.2)
                    }
                }

                // BATTERY MONITORING
                Loader {
                    active: rootPanel.moduleEnabled("battery")
                    visible: active
                    Layout.fillWidth: true
                    Layout.preferredHeight: (item && item.visible) ? Math.max(60, width * 0.3) : 0
                    sourceComponent: BatteryGraph {}
                }

                // DISCO
                Loader {
                    active: rootPanel.moduleEnabled("disk")
                    visible: active
                    Layout.fillWidth: true
                    sourceComponent: DiskMonitor {}
                }

                // REDE
                Loader {
                    active: rootPanel.moduleEnabled("network")
                    visible: active
                    Layout.fillWidth: true
                    sourceComponent: NetworkMonitor {
                        graphHeight: Math.max(20, rootPanel.width * 0.2)
                    }
                }

                // AGENDA
                Loader {
                    active: rootPanel.moduleEnabled("calendar")
                    visible: active && !rootPanel.sensitiveData
                    Layout.fillWidth: true
                    sourceComponent: CalendarPanel {
                        panelWidth: rootPanel.width
                    }
                }

                // TASKWARRIOR PANEL
                Loader {
                    active: rootPanel.moduleEnabled("tasks")
                    visible: active && !rootPanel.sensitiveData
                    Layout.fillWidth: true
                    sourceComponent: TaskPanel {}
                }

                // TIME TRACKING PANEL
                Loader {
                    active: rootPanel.moduleEnabled("time")
                    visible: active && !rootPanel.sensitiveData
                    Layout.fillWidth: true
                    sourceComponent: TimePanel {}
                }

                // POMODORO
                Loader {
                    active: rootPanel.moduleEnabled("pomodoro")
                    visible: active
                    Layout.fillWidth: true
                    sourceComponent: PomodoroPanel {}
                }

                // GITHUB
                Loader {
                    active: rootPanel.moduleEnabled("github")
                    visible: active
                    Layout.fillWidth: true
                    sourceComponent: GitHubPanel {}
                }

                // NOTIFICAÇÕES
                Loader {
                    active: rootPanel.moduleEnabled("notifications")
                    visible: active
                    Layout.fillWidth: true
                    sourceComponent: NotificationPanel {
                        panelWidth: rootPanel.width
                        sensitiveData: rootPanel.sensitiveData
                    }
                }
            }
        }
    }
}

