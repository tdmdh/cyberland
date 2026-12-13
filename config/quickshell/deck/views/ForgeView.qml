import QtQuick
import Quickshell
import Quickshell.Io
import "./common"

Item {
    id: view
    anchors.fill: parent

    readonly property string panelTitle: "FORGE"
    readonly property string panelJp: "鋼鉄鍛冶 [GIT-HORIZON]"
    readonly property string panelHint: "↑ ↓ / 1-9 SELECT  •  [ENTER] OPEN IN TTY  •  [D] DIFF PREVIEW  •  [S] STASH  •  [R] REFRESH  •  [ESC] CLOSE"
    readonly property int panelWidth: Theme.panelL
    readonly property int panelHeight: 720
    readonly property string placement: "center"

    signal closeRequested()

    property var repos: []
    property var pending: []
    property bool diffOpen: false
    property var diffLines: []
    property bool diffLoading: false

    readonly property var sel: repoList.currentIndex >= 0 && repoList.currentIndex < view.repos.length
                                ? view.repos[repoList.currentIndex] : null

    readonly property int dirtyCount: {
        let count = 0;
        for (let i = 0; i < view.repos.length; i++) {
            if (!view.repos[i].clean) count++;
        }
        return count;
    }

    // The deck calls this once per arrival (open or switch); rows Arrive on it.
    property int entry: 0
    function onEntered(): void { view.entry++; }

    function onActivated(): void {
        view.diffOpen = false;
        view.diffLines = [];
        if (repoList && repoList.currentIndex < 0) repoList.currentIndex = 0;
        view.probe();
    }

    function handleKey(event): void {
        if (event.key === Qt.Key_Escape) {
            if (view.diffOpen) {
                view.diffOpen = false;
            } else {
                view.closeRequested();
            }
            event.accepted = true;
        } else if (event.key === Qt.Key_Up) {
            if (view.diffOpen && diffListView) {
                diffListView.contentY = Math.max(0, diffListView.contentY - 80);
            } else if (repoList.currentIndex > 0) {
                repoList.currentIndex--;
            }
            event.accepted = true;
        } else if (event.key === Qt.Key_Down) {
            if (view.diffOpen && diffListView) {
                diffListView.contentY = Math.min(Math.max(0, diffListView.contentHeight - diffListView.height), diffListView.contentY + 80);
            } else if (repoList.currentIndex < view.repos.length - 1) {
                repoList.currentIndex++;
            }
            event.accepted = true;
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            if (view.sel) view.openTerminal(view.sel);
            event.accepted = true;
        } else if (event.key === Qt.Key_D) {
            view.toggleDiff();
            event.accepted = true;
        } else if (event.key === Qt.Key_S) {
            if (view.sel) view.stash(view.sel);
            event.accepted = true;
        } else if (event.key === Qt.Key_R) {
            view.probe();
            event.accepted = true;
        } else if (event.key === Qt.Key_C) {
            if (view.sel) view.openCyberpadCommit(view.sel);
            event.accepted = true;
        } else if (event.key >= Qt.Key_1 && event.key <= Qt.Key_9) {
            const idx = event.key - Qt.Key_1;
            if (idx < view.repos.length) {
                repoList.currentIndex = idx;
            }
            event.accepted = true;
        }
    }

    // ---- probe process ---------------------------------------------------
    Process {
        id: probeProc
        command: [Quickshell.env("HOME") + "/.config/hypr/bin/forgeprobe"]
        stdout: SplitParser {
            onRead: line => {
                if (!line.trim()) return;
                try { view.pending.push(JSON.parse(line)); } catch (e) {}
            }
        }
        onExited: {
            view.repos = view.pending.slice();
            view.pending = [];
            if (view.repos.length > 0 && (repoList.currentIndex < 0 || repoList.currentIndex >= view.repos.length)) {
                repoList.currentIndex = 0;
            }
            if (view.diffOpen) {
                view.loadDiff();
            }
        }
    }

    function probe(): void {
        if (probeProc.running) return;
        view.pending = [];
        probeProc.running = true;
    }

    // ---- diff process ----------------------------------------------------
    Process {
        id: diffProc
        stdout: StdioCollector {
            onStreamFinished: text => {
                const raw = text ? text.replace(/\r/g, "") : "";
                const lines = raw ? raw.split("\n") : [];
                if (lines.length > 0 && lines[lines.length - 1] === "") lines.pop();
                view.diffLines = lines.slice(0, 1000);
                view.diffLoading = false;
            }
        }
    }

    function loadDiff(): void {
        if (!view.sel || !view.sel.path) {
            view.diffLines = [];
            view.diffLoading = false;
            return;
        }
        diffProc.running = false;
        view.diffLoading = true;
        view.diffLines = [];
        diffProc.command = [Quickshell.env("HOME") + "/.config/hypr/bin/forgeprobe", "diff", view.sel.path];
        diffProc.running = true;
    }

    function toggleDiff(): void {
        view.diffOpen = !view.diffOpen;
        if (view.diffOpen) {
            view.loadDiff();
        }
    }

    // ---- actions ---------------------------------------------------------
    function openTerminal(p): void {
        if (!p || !p.path) return;
        Prefs.terminal([], p.path);
        view.closeRequested();
    }

    function stash(p): void {
        if (!p || !p.path) return;
        Quickshell.execDetached([Quickshell.env("HOME") + "/.config/hypr/bin/forgeprobe", "stash", p.path]);
        stashTimer.restart();
    }

    Timer {
        id: stashTimer
        interval: 350
        onTriggered: {
            view.probe();
        }
    }

    function openCyberpadCommit(p): void {
        if (!p) return;
        let template = "feat(" + p.name + "): \n\n";
        template += "# Branch: " + p.branch + "\n";
        if (p.last_commit && p.last_commit.hash) {
            template += "# Last commit: " + p.last_commit.hash + " - " + p.last_commit.msg + " (" + p.last_commit.ago + " ago by " + p.last_commit.author + ")\n";
        }
        template += "# Working tree: " + (p.clean ? "clean" : ((p.staged + p.unstaged + p.untracked) + " changed files")) + "\n";
        if (p.changed_files && p.changed_files.length > 0) {
            for (let i = 0; i < p.changed_files.length; i++) {
                const cf = p.changed_files[i];
                const tagStr = cf.tag === "A" ? "+" : cf.tag;
                template += "#   " + tagStr + " " + cf.file + "\n";
            }
        }
        template += "\n";

        const scratchPath = Quickshell.env("HOME") + "/.local/share/hypr/scratchpad.md";
        Quickshell.execDetached(["sh", "-c",
            'printf "%s" "$1" > "$2" && qs -c deck ipc call deck open cyberpad',
            "sh", template, scratchPath]);
    }

    // ---- Header Component ------------------------------------------------
    property Component headerComponent: Component {
        Row {
            spacing: 8
            DynamicPill {
                label: "HORIZON"
                jp: "保管庫"
                value: ("0" + view.repos.length).slice(-2)
                subValue: "REPOSITORIES"
                tint: Theme.accent
                anchors.verticalCenter: parent.verticalCenter
            }
            DynamicPill {
                label: "DIRTY"
                jp: "未確定"
                value: ("0" + view.dirtyCount).slice(-2)
                subValue: view.dirtyCount > 0 ? "UNCOMMITTED" : "ALL CLEAN"
                tint: view.dirtyCount > 0 ? Theme.warn : Theme.accent
                alert: view.dirtyCount > 0
                anchors.verticalCenter: parent.verticalCenter
            }
            Btn {
                text: "REFRESH"
                jp: "同調"
                anchors.verticalCenter: parent.verticalCenter
                onClicked: view.probe()
            }
        }
    }

    // ---- Main Body -------------------------------------------------------
    Row {
        anchors.fill: parent
        spacing: 20

        // Left Column: Repository Roster
        Column {
            width: 360
            height: parent.height
            spacing: 10

            Tag {
                label: "GIT REPOSITORY HORIZON"
                jp: "保管庫一覧 [REPOSITORIES]"
            }

            ListView {
                id: repoList
                width: parent.width
                height: parent.height - 30
                clip: true
                model: view.repos
                spacing: 6
                highlightFollowsCurrentItem: true
                currentIndex: 0
                boundsBehavior: Flickable.StopAtBounds

                onCurrentIndexChanged: {
                    if (view.diffOpen) {
                        view.loadDiff();
                    }
                }

                delegate: Rectangle {
                    id: card
                    readonly property int rowIndex: index
                    Arrive { target: card; index: card.rowIndex; entry: view.entry }
                    width: repoList.width
                    height: 74
                    // Modern Cyber: a raised card, brighter when current.
                    radius: Theme.ctlRadius
                    color: Theme.modern ? (ListView.isCurrentItem ? Theme.raisedHi : Theme.raised)
                         : ListView.isCurrentItem ? Theme.layer2 : Theme.layer1
                    border.width: Theme.modern ? 0 : 1
                    border.color: ListView.isCurrentItem ? Theme.accent : Theme.line2

                    // Active indicator rail
                    Rectangle {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        anchors.topMargin: Theme.ctlRadius
                        anchors.bottomMargin: Theme.ctlRadius
                        width: Theme.modern ? 2 : 3
                        color: card.ListView.isCurrentItem
                            ? Theme.accent
                            : (modelData.clean ? Theme.accent2 : Theme.warn)
                        Glow { on: card.ListView.isCurrentItem || !modelData.clean; radius: 1; color: parent.color; spread: 12; grow: 2; strength: 0.9 }
                    }

                    Bracket {
                        corner: "tl"
                        visible: ListView.isCurrentItem
                        anchors.left: parent.left
                        anchors.top: parent.top
                        stroke: Theme.accent
                    }
                    Bracket {
                        corner: "br"
                        visible: ListView.isCurrentItem
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        stroke: Theme.accent
                    }

                    MouseArea {
                        anchors.fill: parent
                        onClicked: repoList.currentIndex = index
                        onDoubleClicked: view.openTerminal(modelData)
                    }

                    Column {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 10
                        anchors.topMargin: 8
                        anchors.bottomMargin: 8
                        spacing: 4

                        // Row 1: Index + Repo Name + Dirty/Clean Badge
                        Item {
                            width: parent.width
                            height: 22

                            Row {
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 8

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "[" + ("0" + (index + 1)).slice(-2) + "]"
                                    color: ListView.isCurrentItem ? Theme.accent : Theme.dim
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.szMicro
                                    font.weight: Font.Bold
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: modelData.name
                                    color: ListView.isCurrentItem ? Theme.accent : Theme.text
                                    font.family: Theme.fontDisplay
                                    font.pixelSize: Theme.szValue
                                    font.capitalization: Theme.modern ? Font.MixedCase : Font.AllUppercase
                                    font.letterSpacing: Theme.trkLabel
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                    width: card.width - 180
                                }
                            }

                            // Status badge
                            Rectangle {
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                height: 18
                                width: badgeText.implicitWidth + 10
                                radius: Theme.modern ? height / 2 : 0
                                color: modelData.clean
                                    ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.12)
                                    : Qt.rgba(Theme.warn.r, Theme.warn.g, Theme.warn.b, 0.18)
                                border.width: Theme.modern ? 0 : 1
                                border.color: modelData.clean ? Theme.accentEdge : Theme.warn

                                Text {
                                    id: badgeText
                                    anchors.centerIn: parent
                                    text: modelData.clean
                                        ? "CLEAN"
                                        : (modelData.staged + modelData.unstaged + modelData.untracked) + " DIRTY"
                                    color: modelData.clean ? Theme.accent : Theme.warn
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.szMicro
                                    font.weight: Font.Bold
                                }
                            }
                        }

                        // Row 2: Branch pill + Upstream + Stat summary
                        Row {
                            width: parent.width
                            spacing: 8

                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                height: 16
                                width: brText.implicitWidth + 8
                                radius: Theme.modern ? 4 : 0
                                color: Theme.modern ? Theme.raisedHi : Theme.layer3
                                border.width: Theme.modern ? 0 : 1
                                border.color: Theme.line2

                                Text {
                                    id: brText
                                    anchors.centerIn: parent
                                    text: "⎇ " + modelData.branch
                                    color: Theme.accent
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.szMicro
                                }
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: modelData.ahead > 0 || modelData.behind > 0
                                text: "↑" + modelData.ahead + " ↓" + modelData.behind
                                color: modelData.ahead > 0 ? Theme.accent : Theme.warn
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.szMicro
                                font.weight: Font.Bold
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: !modelData.clean && (modelData.diff_stat.insertions > 0 || modelData.diff_stat.deletions > 0)
                                text: "+" + modelData.diff_stat.insertions + " / -" + modelData.diff_stat.deletions
                                color: Theme.dim
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.szMicro
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: modelData.last_commit && modelData.last_commit.ago !== "--"
                                text: "• " + modelData.last_commit.ago
                                color: Theme.dim
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.szMicro
                            }
                        }
                    }
                }
            }
        }

        // Vertical Divider
        Rectangle {
            visible: !Theme.modern
            width: 1
            height: parent.height
            color: Theme.line2
        }

        // Right Column: Repository Inspector & Diff View
        Item {
            width: parent.width - 402
            height: parent.height

            // Empty State
            Column {
                anchors.centerIn: parent
                spacing: 8
                visible: view.repos.length === 0

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "NO GIT REPOSITORIES DETECTED"
                    color: Theme.dim
                    font.family: Theme.fontDisplay
                    font.pixelSize: Theme.szLead
                    font.letterSpacing: Theme.trkWide
                    font.capitalization: Theme.labelCase
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "Scanned ~/codebase, ~/.config/hypr, ~/.config/quickshell"
                    color: Theme.dim
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.szBody
                }
            }

            // Main Inspector Console
            Column {
                anchors.fill: parent
                spacing: 10
                visible: !!view.sel

                // Top Header Card
                Rectangle {
                    width: parent.width
                    height: 58
                    radius: Theme.ctlRadius
                    color: Theme.modern ? "transparent" : Theme.layer1
                    border.width: Theme.modern ? 0 : 1
                    border.color: Theme.line2

                    Column {
                        anchors.left: parent.left
                        anchors.leftMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4

                        Row {
                            spacing: 8
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "SHARD // REPOSITORY:"
                                color: Theme.dim
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.szMicro
                                font.letterSpacing: Theme.trkLabel
                                font.capitalization: Theme.labelCase
                                font.weight: Font.Bold
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: view.sel ? view.sel.name : ""
                                color: view.sel && view.sel.clean ? Theme.accent : Theme.warn
                                font.family: Theme.fontDisplay
                                font.pixelSize: Theme.szLead
                                font.capitalization: Theme.modern ? Font.MixedCase : Font.AllUppercase
                                font.letterSpacing: Theme.trkWide
                                font.weight: Font.Bold
                            }
                        }

                        Row {
                            spacing: 8
                            Text {
                                text: view.sel ? ("⎇ " + view.sel.branch) : ""
                                color: Theme.accent
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.szMicro
                                font.weight: Font.Bold
                            }
                            Text {
                                visible: view.sel && (view.sel.ahead > 0 || view.sel.behind > 0)
                                text: view.sel ? ("•  ↑" + view.sel.ahead + " ahead  ↓" + view.sel.behind + " behind") : ""
                                color: view.sel && view.sel.ahead > 0 ? Theme.accent : Theme.warn
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.szMicro
                            }
                            Text {
                                text: "•"
                                color: Theme.line2
                                font.pixelSize: Theme.szMicro
                            }
                            Text {
                                text: view.sel ? view.sel.path.replace(Quickshell.env("HOME"), "~") : ""
                                color: Theme.dim
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.szMicro
                            }
                        }
                    }

                    // Clean / Dirty Status Pill Top-Right
                    Rectangle {
                        anchors.right: parent.right
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        height: 28
                        width: inspStatusRow.implicitWidth + 20
                        radius: Theme.modern ? height / 2 : 0
                        color: view.sel && view.sel.clean
                            ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.12)
                            : Qt.rgba(Theme.warn.r, Theme.warn.g, Theme.warn.b, 0.18)
                        border.width: Theme.modern ? 0 : 1
                        border.color: view.sel && view.sel.clean ? Theme.accentEdge : Theme.warn

                        Row {
                            id: inspStatusRow
                            anchors.centerIn: parent
                            spacing: 6

                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 6; height: 6
                                color: view.sel && view.sel.clean ? Theme.accent : Theme.warn
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: view.sel && view.sel.clean
                                    ? "[ SYNCHRONIZED // 整然 ]"
                                    : "[ " + (view.sel ? (view.sel.staged + view.sel.unstaged + view.sel.untracked) : 0) + " UNCOMMITTED ]"
                                color: view.sel && view.sel.clean ? Theme.accent : Theme.warn
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.szMicro
                                font.weight: Font.Bold
                            }
                        }
                    }
                }

                // Action Toolbar Buttons
                Row {
                    width: parent.width
                    spacing: 8

                    Btn {
                        text: "TERMINAL [↵]"
                        jp: "端末"
                        tint: Theme.accent
                        onClicked: view.openTerminal(view.sel)
                    }

                    Btn {
                        text: view.diffOpen ? "INSPECTOR [D]" : "DIFF PREVIEW [D]"
                        jp: "差分"
                        active: view.diffOpen
                        tint: Theme.accent
                        onClicked: view.toggleDiff()
                    }

                    Btn {
                        text: "STASH [S]"
                        jp: "退避"
                        tint: Theme.warn
                        enabled: !!view.sel && !view.sel.clean
                        onClicked: view.stash(view.sel)
                    }

                    Btn {
                        text: "COMMIT TEMPLATE [C]"
                        jp: "草案"
                        tint: Theme.accent2
                        onClicked: view.openCyberpadCommit(view.sel)
                    }

                    Btn {
                        text: "REFRESH [R]"
                        jp: "更新"
                        tint: Theme.dim
                        onClicked: view.probe()
                    }
                }

                // Normal Inspector View (when diff is closed)
                Column {
                    width: parent.width
                    height: parent.height - 110
                    spacing: 10
                    visible: !view.diffOpen

                    // Last Commit Card
                    Rectangle {
                        width: parent.width
                        height: 92
                        radius: Theme.ctlRadius
                        color: Theme.modern ? "transparent" : Theme.layer1
                        border.width: Theme.modern ? 0 : 1
                        border.color: Theme.line2

                        Bracket { corner: "tl"; anchors.left: parent.left; anchors.top: parent.top; stroke: Theme.line2 }
                        Bracket { corner: "br"; anchors.right: parent.right; anchors.bottom: parent.bottom; stroke: Theme.line2 }

                        Column {
                            anchors.fill: parent
                            anchors.margins: 10
                            spacing: 6

                            Row {
                                spacing: 8
                                Tag {
                                    label: "LAST COMMIT"
                                    jp: "最新記録"
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: (view.sel && view.sel.last_commit && view.sel.last_commit.hash)
                                        ? ("#" + view.sel.last_commit.hash) : "--"
                                    color: Theme.accent
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.szBody
                                    font.weight: Font.Bold
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: (view.sel && view.sel.last_commit && view.sel.last_commit.ago !== "--")
                                        ? ("• " + view.sel.last_commit.ago + " ago") : ""
                                    color: Theme.dim
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.szMicro
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: (view.sel && view.sel.last_commit && view.sel.last_commit.author !== "--")
                                        ? ("by " + view.sel.last_commit.author) : ""
                                    color: Theme.dim
                                    font.family: Theme.fontDisplay
                                    font.pixelSize: Theme.szMicro
                                }
                            }

                            Text {
                                width: parent.width - 20
                                text: (view.sel && view.sel.last_commit && view.sel.last_commit.msg)
                                    ? view.sel.last_commit.msg : "No commit subject available"
                                color: Theme.text
                                font.family: Theme.fontDisplay
                                font.pixelSize: Theme.szBody
                                wrapMode: Text.WordWrap
                                maximumLineCount: 2
                                elide: Text.ElideRight
                            }
                        }
                    }

                    // Diff Stat & Working Tree Summary Bar
                    Rectangle {
                        width: parent.width
                        height: 32
                        color: Theme.modern ? "transparent" : Theme.layer2
                        border.width: Theme.modern ? 0 : 1
                        border.color: Theme.line2

                        Row {
                            anchors.left: parent.left
                            anchors.leftMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 12

                            Text {
                                text: (view.sel && view.sel.clean)
                                    ? "WORKING TREE CLEAN"
                                    : "STATUS: " + (view.sel ? (view.sel.staged + view.sel.unstaged + view.sel.untracked) : 0) + " UNCOMMITTED CHANGES"
                                color: view.sel && view.sel.clean ? Theme.accent : Theme.warn
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.szMicro
                                font.weight: Font.Bold
                            }

                            Text {
                                visible: !!view.sel && !view.sel.clean && !!view.sel.diff_stat && view.sel.diff_stat.files > 0
                                text: (view.sel && view.sel.diff_stat) ? ("• " + view.sel.diff_stat.files + " files modified") : ""
                                color: Theme.dim
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.szMicro
                            }

                            Text {
                                visible: !!view.sel && !view.sel.clean && !!view.sel.diff_stat && view.sel.diff_stat.insertions > 0
                                text: (view.sel && view.sel.diff_stat) ? ("+" + view.sel.diff_stat.insertions) : ""
                                color: "#44DF77"
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.szMicro
                                font.weight: Font.Bold
                            }

                            Text {
                                visible: !!view.sel && !view.sel.clean && !!view.sel.diff_stat && view.sel.diff_stat.deletions > 0
                                text: (view.sel && view.sel.diff_stat) ? ("-" + view.sel.diff_stat.deletions) : ""
                                color: Theme.alert
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.szMicro
                                font.weight: Font.Bold
                            }

                            Text {
                                visible: !!view.sel && !view.sel.clean
                                text: view.sel ? ("• Staged: " + view.sel.staged + "  Unstaged: " + view.sel.unstaged + "  Untracked: " + view.sel.untracked) : ""
                                color: Theme.dim
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.szMicro
                            }
                        }
                    }

                    // Changed Files Section Header
                    Row {
                        width: parent.width
                        spacing: 8

                        Tag {
                            label: "CHANGED FILES (" + (view.sel && view.sel.changed_files ? view.sel.changed_files.length : 0) + ")"
                            jp: "変更ファイル一覧"
                        }
                    }

                    // Changed Files List
                    ListView {
                        id: filesList
                        width: parent.width
                        height: parent.height - 180
                        clip: true
                        spacing: 4
                        model: view.sel ? view.sel.changed_files : []
                        boundsBehavior: Flickable.StopAtBounds

                        delegate: Rectangle {
                            width: filesList.width
                            height: 28
                            radius: Theme.ctlRadius
                            color: Theme.modern ? "transparent" : Theme.layer1
                            border.width: Theme.modern ? 0 : 1
                            border.color: Theme.line2

                            Row {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                spacing: 8

                                // Tag badge
                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 20
                                    height: 18
                                    radius: Theme.modern ? 4 : 0
                                    color: {
                                        if (modelData.tag === "M") return Qt.rgba(Theme.warn.r, Theme.warn.g, Theme.warn.b, 0.18);
                                        if (modelData.tag === "A" || modelData.tag === "+") return Qt.rgba(0.2, 0.8, 0.4, 0.18);
                                        if (modelData.tag === "D") return Qt.rgba(Theme.alert.r, Theme.alert.g, Theme.alert.b, 0.18);
                                        return Qt.rgba(Theme.dim.r, Theme.dim.g, Theme.dim.b, 0.18);
                                    }
                                    border.width: Theme.modern ? 0 : 1
                                    border.color: {
                                        if (modelData.tag === "M") return Theme.warn;
                                        if (modelData.tag === "A" || modelData.tag === "+") return "#44DF77";
                                        if (modelData.tag === "D") return Theme.alert;
                                        return Theme.dim;
                                    }

                                    Text {
                                        anchors.centerIn: parent
                                        text: modelData.tag === "A" ? "+" : modelData.tag
                                        color: {
                                            if (modelData.tag === "M") return Theme.warn;
                                            if (modelData.tag === "A" || modelData.tag === "+") return "#44DF77";
                                            if (modelData.tag === "D") return Theme.alert;
                                            return Theme.dim;
                                        }
                                        font.family: Theme.fontMono
                                        font.pixelSize: Theme.szMicro
                                        font.weight: Font.Bold
                                    }
                                }

                                // File path
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: modelData.file
                                    color: Theme.text
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.szBody
                                    elide: Text.ElideMiddle
                                    width: parent.width - 40
                                }
                            }
                        }

                        // Clean Working Tree placeholder
                        Item {
                            anchors.fill: parent
                            visible: view.sel && view.sel.clean

                            Column {
                                anchors.centerIn: parent
                                spacing: 6

                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: "WORKING TREE SYNCHRONIZED"
                                    color: Theme.accent
                                    font.family: Theme.fontDisplay
                                    font.pixelSize: Theme.szLead
                                    font.letterSpacing: Theme.trkLabel
                                    font.capitalization: Theme.labelCase
                                }
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: "No modified, staged, or untracked files detected in this shard."
                                    color: Theme.dim
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.szBody
                                }
                            }
                        }
                    }
                }

                // Diff Preview Drawer (when diff is open)
                Rectangle {
                    width: parent.width
                    height: parent.height - 110
                    color: Theme.modern ? "transparent" : Theme.layer1
                    border.width: Theme.modern ? 0 : 1
                    border.color: Theme.accentEdge
                    visible: view.diffOpen

                    // Diff Drawer Header Bar
                    Rectangle {
                        id: diffHeader
                        anchors.top: parent.top
                        anchors.left: parent.left
                        anchors.right: parent.right
                        height: 28
                        color: Theme.layer2
                        border.width: 1
                        border.color: Theme.line2

                        Row {
                            anchors.left: parent.left
                            anchors.leftMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 8

                            Tag {
                                label: "DIFF PREVIEW // HEAD..WORKTREE"
                                jp: "差分解析"
                            }

                            Text {
                                visible: view.diffLoading
                                anchors.verticalCenter: parent.verticalCenter
                                text: "ANALYZING DIFF..."
                                color: Theme.warn
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.szMicro
                                font.weight: Font.Bold
                            }

                            Text {
                                visible: !view.diffLoading
                                anchors.verticalCenter: parent.verticalCenter
                                text: view.diffLines.length + " LINES"
                                color: Theme.dim
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.szMicro
                            }
                        }
                    }

                    // Diff Lines List
                    ListView {
                        id: diffListView
                        anchors.top: diffHeader.bottom
                        anchors.bottom: parent.bottom
                        anchors.left: parent.left
                        anchors.right: parent.right
                        clip: true
                        model: view.diffLines
                        boundsBehavior: Flickable.StopAtBounds

                        delegate: Rectangle {
                            width: diffListView.width
                            height: Math.max(16, diffText.implicitHeight)
                            color: {
                                if (modelData.startsWith("+") && !modelData.startsWith("+++")) return Qt.rgba(0.2, 0.8, 0.4, 0.09);
                                if (modelData.startsWith("-") && !modelData.startsWith("---")) return Qt.rgba(1.0, 0.25, 0.3, 0.09);
                                if (modelData.startsWith("@@")) return Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.12);
                                return "transparent";
                            }

                            Text {
                                id: diffText
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                text: modelData
                                color: {
                                    if (modelData.startsWith("+") && !modelData.startsWith("+++")) return "#44DF77";
                                    if (modelData.startsWith("-") && !modelData.startsWith("---")) return Theme.alert;
                                    if (modelData.startsWith("@@")) return Theme.accent;
                                    if (modelData.startsWith("diff") || modelData.startsWith("index")) return Theme.warn;
                                    return Theme.text;
                                }
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.szMicro
                                font.weight: (modelData.startsWith("@@") || modelData.startsWith("diff")) ? Font.Bold : Font.Normal
                                elide: Text.ElideRight
                            }
                        }
                    }

                    // Empty Diff placeholder
                    Item {
                        anchors.centerIn: parent
                        visible: !view.diffLoading && view.diffLines.length === 0

                        Column {
                            anchors.centerIn: parent
                            spacing: 6

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: "NO DIFFERENCES DETECTED"
                                color: Theme.accent
                                font.family: Theme.fontDisplay
                                font.pixelSize: Theme.szLead
                                font.letterSpacing: Theme.trkLabel
                                font.capitalization: Theme.labelCase
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: "Working tree is clean or changes are completely untracked."
                                color: Theme.dim
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.szBody
                            }
                        }
                    }
                }
            }
        }
    }
}
