// Wallpaper picker — Quickshell.  Run: qs -p ~/.config/hyprpanel/wallpaper-picker
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

ShellRoot {
    id: root

    readonly property string home: Quickshell.env("HOME")
    readonly property string favPath: home + "/.config/hyprpanel/wallpaper-favs"
    readonly property string thumbDir: home + "/.cache/wallpaper-thumbs"
    readonly property string poolA: home + "/Pictures/wallpapers/images"
    readonly property string poolB: home + "/Pictures/wallpapers"

    property var allPaths: []
    property var favNames: ({})
    property string tab: Quickshell.env("WP_TAB") === "favs" ? "favs" : "all"

    function baseName(p) { return p.substring(p.lastIndexOf("/") + 1) }
    function isFav(p) { return favNames[baseName(p)] === true }
    function thumbFor(p) { return "file://" + thumbDir + "/" + Qt.md5(p) + ".png" }

    // category = subfolder of the pool: <pool>/cinema/* -> Cinema, the rest -> Others
    function isCinema(p) { return p.indexOf("/cinema/") !== -1 }

    readonly property var shown: tab === "favs" ? allPaths.filter(p => isFav(p))
        : tab === "cinema" ? allPaths.filter(p => isCinema(p))
        : tab === "others" ? allPaths.filter(p => !isCinema(p))
        : allPaths

    // ---------- colours ----------
    // written by scripts/wallpaper-theme.py; {} (or no file) = Nord
    property var pal: ({})
    readonly property color cBg: pal.bg ?? "#2e3440"
    readonly property color cSurface: pal.surface ?? "#3b4252"
    readonly property color cOverlay: pal.overlay ?? "#434c5e"
    readonly property color cMuted: pal.muted ?? "#7b88a1"
    readonly property color cFg: pal.fg ?? "#d8dee9"
    readonly property color cAccent: pal.accent ?? "#88c0d0"
    FileView {
        path: root.home + "/.local/state/wallpaper-theme/palette.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: { try { root.pal = JSON.parse(text()) } catch (e) {} }
    }

    // ---------- favourites ----------
    Process {
        id: favReader
        command: ["cat", root.favPath]
        stdout: StdioCollector {
            onStreamFinished: {
                const m = {}
                text.split("\n").forEach(l => { if (l.trim()) m[l.trim()] = true })
                root.favNames = m
            }
        }
    }
    Process { id: favWriter }
    function toggleFav(p) {
        const n = baseName(p)
        const m = Object.assign({}, favNames)
        if (m[n]) delete m[n]; else m[n] = true
        favNames = m
        const q = JSON.stringify(n), f = JSON.stringify(favPath)
        favWriter.command = ["sh", "-c",
            `grep -qxF ${q} ${f} 2>/dev/null ` +
            `&& grep -vxF ${q} ${f} > ${f}.t && mv ${f}.t ${f} ` +
            `|| printf '%s\\n' ${q} >> ${f}`]
        favWriter.running = true
    }

    // ---------- apply ----------
    Process { id: setter }
    function apply(p) {
        setter.command = [home + "/.config/hyprpanel/scripts/wallpaper.sh", "set", p]
        setter.running = true
        win.visible = false
    }

    // ---------- wallpaper list ----------
    FolderListModel {
        id: folder
        nameFilters: ["*.jpg", "*.jpeg", "*.png", "*.webp", "*.JPG", "*.PNG", "*.JPEG"]
        showDirs: false
        sortField: FolderListModel.Name
        onStatusChanged: if (status === FolderListModel.Ready) root.rebuild()
        onCountChanged: root.rebuild()
    }
    // find, not FolderListModel: that one never notices a cinema/ folder created
    // after startup. Re-run on every open.
    property var cinemaPaths: []
    Process {
        id: cinemaReader
        command: ["sh", "-c",
            'd="$1"; [ -n "$(ls -A "$d" 2>/dev/null)" ] || d="$2"; ' +
            'find -L "$d/cinema" -type f \\( -iname "*.jpg" -o -iname "*.jpeg" ' +
            '-o -iname "*.png" -o -iname "*.webp" \\) 2>/dev/null | sort',
            "sh", root.poolA, root.poolB]
        stdout: StdioCollector {
            onStreamFinished: {
                root.cinemaPaths = text.split("\n").filter(l => l)
                root.rebuild()
            }
        }
    }
    Process {
        id: poolPick
        command: ["sh", "-c",
            `[ -n "$(ls -A ${JSON.stringify(root.poolA)} 2>/dev/null)" ] && echo A || echo B`]
        stdout: StdioCollector {
            onStreamFinished: folder.folder =
                "file://" + (text.trim() === "A" ? root.poolA : root.poolB)
        }
    }
    function rebuild() {
        const arr = []
        for (let i = 0; i < folder.count; i++)
            arr.push(folder.get(i, "fileUrl").toString().replace(/^file:\/\//, ""))
        allPaths = cinemaPaths.concat(arr)
    }

    Component.onCompleted: { poolPick.running = true; favReader.running = true; cinemaReader.running = true }

    function refresh() { favReader.running = true; cinemaReader.running = true; rebuild() }

    // stays resident and hidden; wallpaper.sh toggles it over IPC -> instant open
    IpcHandler {
        target: "picker"
        function show(t: string): void {
            root.tab = ["favs", "cinema", "others"].includes(t) ? t : "all"
            root.refresh()
            win.visible = true
        }
        function toggle(t: string): void {
            if (win.visible) win.visible = false; else show(t)
        }
        function hide(): void { win.visible = false }
    }

    // ---------- window ----------
    PanelWindow {
        id: win
        visible: false
        color: "#00000000"
        anchors { top: true; bottom: true; left: true; right: true }
        exclusiveZone: 0
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: win.visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        WlrLayershell.namespace: "wallpaper-picker"

        Rectangle {
            anchors.fill: parent
            color: "#00000073"
            MouseArea { anchors.fill: parent; onClicked: win.visible = false }
        }

        Rectangle {
            id: panel
            anchors.centerIn: parent
            width: Math.min(parent.width - 120, 1360)
            height: Math.min(parent.height - 120, 840)
            radius: 20
            color: root.cBg
            border.width: 1
            border.color: root.cOverlay

            MouseArea { anchors.fill: parent }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 20
                spacing: 16

                RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: 10
                    Repeater {
                        model: [{ key: "all", label: "All" },
                                { key: "cinema", label: "CINEMA" },
                                { key: "others", label: "OTHERS" },
                                { key: "favs", label: "★  Favourites" }]
                        delegate: Rectangle {
                            radius: height / 2
                            implicitHeight: 42
                            implicitWidth: tl.implicitWidth + 44
                            color: root.tab === modelData.key ? root.cAccent : root.cSurface
                            Behavior on color { ColorAnimation { duration: 110 } }
                            Text {
                                id: tl
                                anchors.centerIn: parent
                                text: modelData.label
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 14
                                font.weight: Font.DemiBold
                                color: root.tab === modelData.key ? root.cBg : root.cFg
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.tab = modelData.key
                            }
                        }
                    }
                }

                GridView {
                    id: grid
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    readonly property int cols: Math.max(2, Math.floor(width / 330))
                    cellWidth: Math.floor(width / cols)
                    cellHeight: Math.floor(cellWidth * 10 / 16)
                    cacheBuffer: 1200
                    boundsBehavior: Flickable.StopAtBounds
                    model: root.shown

                    delegate: Item {
                        width: grid.cellWidth
                        height: grid.cellHeight

                        Rectangle {
                            id: card
                            anchors.fill: parent
                            anchors.margins: 7
                            radius: 16
                            clip: true
                            color: root.cSurface
                            border.width: root.isFav(modelData) ? 3 : 0
                            border.color: "#bf616a"

                            Image {
                                id: pic
                                anchors.fill: parent
                                source: root.thumbFor(modelData)
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                cache: true
                                sourceSize.width: 520
                                opacity: status === Image.Ready ? 1 : 0
                                Behavior on opacity { NumberAnimation { duration: 160 } }
                            }
                            MultiEffect {
                                anchors.fill: pic
                                source: pic
                                visible: hh.hovered && pic.status === Image.Ready
                                blurEnabled: true
                                blur: 1.0
                                blurMax: 40
                            }
                            // dim + bottom gradient so controls read against any image
                            Rectangle {
                                anchors.fill: parent
                                opacity: hh.hovered ? 1 : 0
                                Behavior on opacity { NumberAnimation { duration: 120 } }
                                gradient: Gradient {
                                    GradientStop { position: 0.0; color: "#1c222dbb" }
                                    GradientStop { position: 0.55; color: "#1c222d55" }
                                    GradientStop { position: 1.0; color: "#1c222de6" }
                                }
                            }

                            // ---- hover controls: two matching round buttons ----
                            Row {
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.bottom: parent.bottom
                                anchors.bottomMargin: 14
                                spacing: 12
                                opacity: hh.hovered ? 1 : 0
                                y: hh.hovered ? 0 : 10
                                Behavior on opacity { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                                Behavior on y { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

                                component PillButton: Rectangle {
                                    property alias hovered: pbMa.containsMouse
                                    property string glyph: ""
                                    property color activeColor: root.cAccent
                                    property color restColor: root.cFg
                                    signal activated()
                                    width: 46; height: 46; radius: 23
                                    color: pbMa.containsMouse ? activeColor : root.cBg
                                    border.width: pbMa.containsMouse ? 0 : 1
                                    border.color: root.cMuted
                                    Behavior on color { ColorAnimation { duration: 90 } }
                                    layer.enabled: true
                                    layer.effect: MultiEffect {
                                        shadowEnabled: true; shadowColor: "#000000"
                                        shadowOpacity: 0.45; shadowBlur: 0.5; shadowVerticalOffset: 3
                                    }
                                    Text {
                                        anchors.centerIn: parent
                                        text: parent.glyph
                                        font.family: "JetBrainsMono Nerd Font"
                                        font.pixelSize: 19
                                        color: parent.hovered ? root.cBg : parent.restColor
                                    }
                                    MouseArea {
                                        id: pbMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: parent.activated()
                                    }
                                }

                                // favourite
                                PillButton {
                                    glyph: root.isFav(modelData) ? "♥" : "♡"
                                    activeColor: "#e06c75"
                                    restColor: root.isFav(modelData) ? "#e06c75" : root.cFg
                                    onActivated: root.toggleFav(modelData)
                                }
                                // apply
                                PillButton {
                                    glyph: String.fromCodePoint(0xf25a)   // nf-fa-hand-pointer-o: outline pointer hand
                                    activeColor: root.cAccent
                                    onActivated: root.apply(modelData)
                                }
                            }
                            HoverHandler { id: hh }
                        }
                    }

                    Text {
                        anchors.centerIn: parent
                        visible: grid.count === 0
                        color: root.cMuted
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 15
                        text: root.tab === "favs"
                            ? "no favourites yet — hover a wallpaper and tap ♡"
                            : root.tab === "cinema"
                            ? "no wallpapers in the pool's cinema/ folder"
                            : "no wallpapers in ~/Pictures/wallpapers"
                    }
                }
            }

            Shortcut { sequences: ["Escape"]; onActivated: win.visible = false }
        }
    }
}
