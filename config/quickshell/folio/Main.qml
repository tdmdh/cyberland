// Folio: an engineered PDF reader and technical document codex.
//
// On the Signal Field direction: when no document is open, the field is your
// library of recent papers and technical manuals with reading progress.
// Once loaded, the document supports both continuous single-page scrolling
// (Single Mode) and double-page open-book spread (Book Mode) with GPU
// rendering, Tokyo cyber-industrial dark mode inversion, an outline lens (TOC),
// search model, automatic session caching of the last opened page, and a
// full Vim/Zathura keyboard-driven control engine.
import QtQuick
import QtQuick.Window
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Pdf
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import "./common"

Window {
    id: win
    width: 1300
    height: 860
    visible: true
    title: doc.title ? doc.title + " — Folio" : (win.fileName ? win.fileName + " — Folio" : "Folio — Document Codex")
    color: "transparent"

    readonly property string folioDir: Quickshell.env("HOME") + "/.local/share/folio"
    readonly property string recentsPath: win.folioDir + "/recents.json"
    readonly property string sessionPath: win.folioDir + "/session.json"
    readonly property bool selftest: Qt.application.arguments.indexOf("--selftest") >= 0

    property string fileUrl: ""
    property string filePath: ""
    readonly property string fileName: filePath ? filePath.split("/").slice(-1)[0] : ""
    property int currentPage: 0
    property int restorePage: -1
    property bool bookMode: true         // Open book spread (double page) by default
    property bool coverAlone: true       // Page 0 as standalone cover
    property bool darkMode: true
    property real zoomScale: 1.0
    property real pageRotation: 0
    property bool showLens: true
    property string note: ""
    property var recents: []

    // Keyboard-Driven Engine State
    property string numBuffer: ""
    property bool pendingG: false
    property bool showCheatsheet: false
    property int selectedRecentIndex: 0

    function say(text) { win.note = text; }

    Timer {
        id: numBufferTimer
        interval: 4000
        repeat: false
        onTriggered: win.numBuffer = ""
    }

    Timer {
        id: pendingGTimer
        interval: 600
        repeat: false
        onTriggered: win.pendingG = false
    }

    // Ensure state directory exists
    Process {
        id: initDirProc
        command: ["mkdir", "-p", win.folioDir]
        Component.onCompleted: running = true
    }

    // ---- Load Recents and Last Session ------------------------------------
    Process {
        id: loadStateProc
        command: ["sh", "-c", 'cat "' + win.recentsPath + '" 2>/dev/null || echo "[]"; echo "---SPLIT---"; cat "' + win.sessionPath + '" 2>/dev/null || echo "{}"']
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const parts = text.split("---SPLIT---");
                    win.recents = JSON.parse(parts[0].trim()) || [];
                    const session = JSON.parse(parts[1].trim()) || {};

                    // Check CLI arguments for an input PDF file
                    const args = Qt.application.arguments;
                    let cliFile = "";
                    for (let i = 1; i < args.length; i++) {
                        const a = args[i];
                        if (!a.startsWith("-") && (a.toLowerCase().endsWith(".pdf") || a.indexOf("/") >= 0)) {
                            cliFile = a;
                            break;
                        }
                    }

                    if (cliFile !== "") {
                        win.openFile(cliFile);
                    } else if (session.lastFile && session.lastFile !== "") {
                        // Restore previous session
                        win.restorePage = session.page || 0;
                        if (session.bookMode !== undefined) win.bookMode = !!session.bookMode;
                        if (session.coverAlone !== undefined) win.coverAlone = !!session.coverAlone;
                        if (session.zoom) win.zoomScale = session.zoom;
                        if (session.rotation !== undefined) win.pageRotation = session.rotation;
                        if (session.darkMode !== undefined) win.darkMode = !!session.darkMode;
                        win.openFile(session.lastFile, win.restorePage);
                    }
                } catch (e) {
                    win.recents = [];
                }
            }
        }
    }

    Component.onCompleted: {
        loadStateProc.running = true;
        keyRoot.forceActiveFocus();
    }

    onActiveFocusItemChanged: {
        if (!conduit.inputFocus) keyRoot.forceActiveFocus();
    }

    // ---- Session & Page Caching -------------------------------------------
    Timer {
        id: saveDebounce
        interval: 350
        repeat: false
        onTriggered: win.saveCurrentSession()
    }

    function saveCurrentSession() {
        if (!win.filePath || win.filePath === "" || win.selftest) return;

        // 1. Update Recents Entry
        const currentP = win.currentPage;
        const totalP = (doc.status === PdfDocument.Ready) ? doc.pageCount : 0;
        const item = {
            path: win.filePath,
            title: doc.title || win.fileName,
            page: currentP,
            pageCount: totalP,
            bookMode: win.bookMode,
            coverAlone: win.coverAlone,
            zoom: win.zoomScale,
            rotation: win.pageRotation,
            time: Date.now()
        };

        let list = win.recents.filter(r => r.path !== win.filePath);
        list.unshift(item);
        if (list.length > 25) list = list.slice(0, 25);
        win.recents = list;

        // 2. Write recents.json & session.json atomically
        const sessionData = {
            lastFile: win.filePath,
            page: currentP,
            pageCount: totalP,
            bookMode: win.bookMode,
            coverAlone: win.coverAlone,
            zoom: win.zoomScale,
            rotation: win.pageRotation,
            darkMode: win.darkMode,
            time: Date.now()
        };

        const recentsJson = JSON.stringify(list, null, 2);
        const sessionJson = JSON.stringify(sessionData, null, 2);

        Quickshell.execDetached([
            "sh", "-c",
            'echo \'' + recentsJson.replace(/'/g, "'\\''") + '\' > "' + win.recentsPath + '" && ' +
            'echo \'' + sessionJson.replace(/'/g, "'\\''") + '\' > "' + win.sessionPath + '"'
        ]);
    }

    // Cache state immediately on window close or destruction
    onClosing: close => win.saveCurrentSession()
    Component.onDestruction: win.saveCurrentSession()

    // Trigger debounced save on state change
    onCurrentPageChanged: saveDebounce.restart()
    onBookModeChanged: saveDebounce.restart()
    onZoomScaleChanged: saveDebounce.restart()
    onPageRotationChanged: saveDebounce.restart()
    onDarkModeChanged: saveDebounce.restart()

    function openFile(rawPath, initialPage) {
        if (!rawPath) return;
        let p = rawPath.trim();
        if (p.startsWith("file://")) {
            p = decodeURIComponent(p.replace(/^file:\/\//, ""));
        }
        if (!p.startsWith("/")) {
            p = Quickshell.env("PWD") + "/" + p;
        }

        // Reset keyboard buffer
        win.numBuffer = "";
        win.pendingG = false;
        win.showCheatsheet = false;

        // Look for existing cached progress for this file
        const cached = win.recents.find(r => r.path === p);
        if (initialPage !== undefined && initialPage >= 0) {
            win.restorePage = initialPage;
        } else if (cached && cached.page !== undefined && cached.page > 0) {
            win.restorePage = cached.page;
            if (cached.bookMode !== undefined) win.bookMode = !!cached.bookMode;
            if (cached.rotation !== undefined) win.pageRotation = cached.rotation;
        } else {
            win.restorePage = 0;
        }

        win.filePath = p;
        win.fileUrl = "file://" + p;
        doc.source = win.fileUrl;
        win.say("OPENING " + win.fileName.toUpperCase());
    }

    // ---- PDF Document Engine ----------------------------------------------
    PdfDocument {
        id: doc
        onStatusChanged: status => {
            if (status === PdfDocument.Ready) {
                if (win.restorePage >= 0 && win.restorePage < doc.pageCount) {
                    const p = win.restorePage;
                    win.restorePage = -1;
                    win.goToPage(p);
                    win.say("RESUMED AT PAGE " + (p + 1) + " / " + doc.pageCount);
                } else {
                    win.goToPage(0);
                    win.say("PAGE 1 / " + doc.pageCount);
                }
                win.saveCurrentSession();
            } else if (status === PdfDocument.Error) {
                win.say("FAILED TO LOAD DOCUMENT");
            }
        }
    }

    // Navigation dispatch (synchronizes both single and book spread modes)
    function goToPage(page) {
        if (!doc || doc.pageCount <= 0) return;
        const target = Math.max(0, Math.min(doc.pageCount - 1, page));
        win.currentPage = target;
        if (!win.bookMode) {
            pdfView.goToPage(target);
        } else {
            bookSpread.goToPage(target);
        }
    }

    function nextPage() {
        if (win.bookMode) {
            bookSpread.nextSpread();
        } else {
            win.goToPage(win.currentPage + 1);
        }
    }

    function prevPage() {
        if (win.bookMode) {
            bookSpread.prevSpread();
        } else {
            win.goToPage(win.currentPage - 1);
        }
    }

    // File Dialog Picker
    FileDialog {
        id: filePicker
        title: "Open PDF Document"
        nameFilters: ["PDF Documents (*.pdf)", "All Files (*)"]
        onAccepted: win.openFile(selectedFile.toString())
    }

    // Remote integration for qs-do folio <order>
    Remote {
        app: "folio"
        ready: doc.status === PdfDocument.Ready
        onCommand: line => { win.exec(line); raise(); }
    }

    // View control methods
    function setZoom(scale) {
        win.zoomScale = Math.max(0.4, Math.min(3.0, Math.round(scale * 100) / 100));
        pdfView.renderScale = win.zoomScale;
        win.say("ZOOM " + Math.round(win.zoomScale * 100) + "%");
    }

    function fitPage() {
        if (!win.bookMode) {
            pdfView.scaleToPage(docContainer.width, docContainer.height);
            win.zoomScale = Math.round(pdfView.renderScale * 100) / 100;
        } else {
            win.zoomScale = 1.0;
        }
        win.say("FIT PAGE (" + Math.round(win.zoomScale * 100) + "%)");
    }

    function fitWidth() {
        if (!win.bookMode) {
            pdfView.scaleToWidth(docContainer.width, docContainer.height);
            win.zoomScale = Math.round(pdfView.renderScale * 100) / 100;
        } else {
            const spreadW = (bookSpread.hasLeft && bookSpread.hasRight)
                ? (bookSpread.ptWidthLeft + bookSpread.ptWidthRight + 16)
                : bookSpread.ptWidthRight;
            if (spreadW > 0 && bookSpread.baseScale > 0) {
                const targetScale = Math.max(0.4, Math.min(3.0, (docContainer.width - 48) / (spreadW * bookSpread.baseScale)));
                win.zoomScale = Math.round(targetScale * 100) / 100;
            }
        }
        win.say("FIT WIDTH (" + Math.round(win.zoomScale * 100) + "%)");
    }

    function rotateRight() {
        win.pageRotation = (win.pageRotation + 90) % 360;
        win.say("ROTATE " + win.pageRotation + "°");
    }

    function rotateLeft() {
        win.pageRotation = (win.pageRotation + 270) % 360;
        win.say("ROTATE " + win.pageRotation + "°");
    }

    function cycleLensTab(backward) {
        if (!win.showLens) {
            win.showLens = true;
            lens.activeTab = "toc";
            return;
        }
        const tabs = ["toc", "search", "info"];
        let idx = tabs.indexOf(lens.activeTab);
        if (idx < 0) idx = 0;
        if (backward) {
            idx = (idx - 1 + tabs.length) % tabs.length;
        } else {
            idx = (idx + 1) % tabs.length;
        }
        lens.activeTab = tabs[idx];
        win.say("LENS: " + lens.activeTab.toUpperCase());
    }

    function searchNext() {
        if (!pdfView.searchModel || pdfView.searchModel.count <= 0) {
            win.say("NO SEARCH ACTIVE");
            return;
        }
        pdfView.searchForward();
        const link = pdfView.searchModel.currentResultLink;
        if (link && link.page >= 0) {
            win.goToPage(link.page);
            win.say("MATCH " + (pdfView.searchModel.currentResult + 1) + " / " + pdfView.searchModel.count + " (p." + (link.page + 1) + ")");
        }
    }

    function searchPrev() {
        if (!pdfView.searchModel || pdfView.searchModel.count <= 0) {
            win.say("NO SEARCH ACTIVE");
            return;
        }
        pdfView.searchBack();
        const link = pdfView.searchModel.currentResultLink;
        if (link && link.page >= 0) {
            win.goToPage(link.page);
            win.say("MATCH " + (pdfView.searchModel.currentResult + 1) + " / " + pdfView.searchModel.count + " (p." + (link.page + 1) + ")");
        }
    }

    // ---- Centralized Keyboard-Driven Engine --------------------------------
    function handleKey(event) {
        if (conduit.inputFocus) return;

        // 1. Cheatsheet toggle / dismiss
        if (event.key === Qt.Key_Question || event.text === "?") {
            win.showCheatsheet = !win.showCheatsheet;
            event.accepted = true;
            return;
        }

        if (win.showCheatsheet) {
            win.showCheatsheet = false;
            event.accepted = true;
            return;
        }

        // 2. Escape Behavior
        if (event.key === Qt.Key_Escape) {
            if (win.numBuffer !== "") {
                win.numBuffer = "";
                win.say("BUFFER CLEARED");
            } else if (win.showLens) {
                win.showLens = false;
            } else if (win.note !== "") {
                win.say("");
            }
            event.accepted = true;
            return;
        }

        // 3. Library Mode (no document loaded)
        if (!win.filePath || win.filePath === "" || doc.status !== PdfDocument.Ready) {
            if (event.key === Qt.Key_Down || event.key === Qt.Key_J) {
                if (win.recents.length > 0) {
                    win.selectedRecentIndex = Math.min(win.recents.length - 1, win.selectedRecentIndex + 1);
                }
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_Up || event.key === Qt.Key_K) {
                if (win.recents.length > 0) {
                    win.selectedRecentIndex = Math.max(0, win.selectedRecentIndex - 1);
                }
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_L) {
                if (win.recents.length > 0 && win.selectedRecentIndex >= 0 && win.selectedRecentIndex < win.recents.length) {
                    const item = win.recents[win.selectedRecentIndex];
                    win.openFile(item.path, item.page);
                }
                event.accepted = true;
                return;
            }
            if (event.text >= "1" && event.text <= "9") {
                const idx = parseInt(event.text) - 1;
                if (idx < win.recents.length) {
                    win.selectedRecentIndex = idx;
                    win.openFile(win.recents[idx].path, win.recents[idx].page);
                }
                event.accepted = true;
                return;
            }
            if (event.text === "o" || (event.modifiers & Qt.ControlModifier && event.key === Qt.Key_O)) {
                filePicker.open();
                event.accepted = true;
                return;
            }
            if (event.text === ":" || event.text === "/") {
                conduit.text = "";
                conduit.focusInput();
                event.accepted = true;
                return;
            }
            if (event.text === "q") {
                win.close();
                event.accepted = true;
                return;
            }
            return;
        }

        // 4. Document Viewer Mode
        // Digit Accumulation
        if (event.text >= "0" && event.text <= "9") {
            if (event.text === "0" && win.numBuffer === "") {
                win.setZoom(1.0);
            } else {
                win.numBuffer += event.text;
                numBufferTimer.restart();
            }
            event.accepted = true;
            return;
        }

        // Jump to Page (Enter / Return)
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            if (win.numBuffer !== "") {
                const p = parseInt(win.numBuffer) - 1;
                win.numBuffer = "";
                win.goToPage(p);
                win.say("PAGE " + (win.currentPage + 1) + " / " + doc.pageCount);
            }
            event.accepted = true;
            return;
        }

        // Vim 'g' and 'G'
        if (event.text === "g") {
            if (win.numBuffer !== "") {
                const p = parseInt(win.numBuffer) - 1;
                win.numBuffer = "";
                win.goToPage(p);
                win.say("PAGE " + (win.currentPage + 1) + " / " + doc.pageCount);
            } else {
                if (win.pendingG) {
                    win.pendingG = false;
                    win.goToPage(0);
                    win.say("PAGE 1 / " + doc.pageCount);
                } else {
                    win.pendingG = true;
                    pendingGTimer.restart();
                }
            }
            event.accepted = true;
            return;
        }

        if (event.text === "G" || (event.key === Qt.Key_G && (event.modifiers & Qt.ShiftModifier))) {
            if (win.numBuffer !== "") {
                const p = parseInt(win.numBuffer) - 1;
                win.numBuffer = "";
                win.goToPage(p);
                win.say("PAGE " + (win.currentPage + 1) + " / " + doc.pageCount);
            } else {
                win.goToPage(doc.pageCount - 1);
                win.say("PAGE " + doc.pageCount + " / " + doc.pageCount);
            }
            event.accepted = true;
            return;
        }

        // Direct First / Last Page
        if (event.key === Qt.Key_Home) {
            win.goToPage(0);
            event.accepted = true;
            return;
        }
        if (event.key === Qt.Key_End) {
            win.goToPage(doc.pageCount - 1);
            event.accepted = true;
            return;
        }

        // Down / j (scroll down or next spread)
        if (event.key === Qt.Key_Down || event.text === "j") {
            if (win.bookMode) {
                bookSpread.scrollDown(100);
            } else {
                win.nextPage();
            }
            event.accepted = true;
            return;
        }

        // Up / k (scroll up or prev spread)
        if (event.key === Qt.Key_Up || event.text === "k") {
            if (win.bookMode) {
                bookSpread.scrollUp(100);
            } else {
                win.prevPage();
            }
            event.accepted = true;
            return;
        }

        // Right / l / PageDown / Space (forward)
        if (event.key === Qt.Key_Right || event.text === "l" || event.key === Qt.Key_PageDown || (event.key === Qt.Key_Space && !(event.modifiers & Qt.ShiftModifier))) {
            win.nextPage();
            event.accepted = true;
            return;
        }

        // Left / h / PageUp / Shift+Space (backward)
        if (event.key === Qt.Key_Left || event.text === "h" || event.key === Qt.Key_PageUp || (event.key === Qt.Key_Space && (event.modifiers & Qt.ShiftModifier))) {
            win.prevPage();
            event.accepted = true;
            return;
        }

        // Half Page Down: 'd' or Ctrl+D
        if (event.text === "d" || (event.key === Qt.Key_D && (event.modifiers & Qt.ControlModifier))) {
            if (win.bookMode) {
                bookSpread.nextSpread();
            } else {
                win.goToPage(win.currentPage + 2);
            }
            event.accepted = true;
            return;
        }

        // Half Page Up: 'u' or Ctrl+U
        if (event.text === "u" || (event.key === Qt.Key_U && (event.modifiers & Qt.ControlModifier))) {
            if (win.bookMode) {
                bookSpread.prevSpread();
            } else {
                win.goToPage(win.currentPage - 2);
            }
            event.accepted = true;
            return;
        }

        // Search: '/'
        if (event.key === Qt.Key_Slash || event.text === "/") {
            conduit.text = "find ";
            conduit.focusInput();
            event.accepted = true;
            return;
        }

        // Search match cycling: 'n' / 'N'
        if (event.text === "n") {
            win.searchNext();
            event.accepted = true;
            return;
        }
        if (event.text === "N") {
            win.searchPrev();
            event.accepted = true;
            return;
        }

        // View Toggles
        if (event.text === "b" || (event.key === Qt.Key_B && (event.modifiers & Qt.ControlModifier))) {
            win.bookMode = !win.bookMode;
            win.say(win.bookMode ? "BOOK SPREAD ACTIVE" : "SINGLE PAGE ACTIVE");
            event.accepted = true;
            return;
        }

        if (event.text === "c") {
            win.coverAlone = !win.coverAlone;
            win.say(win.coverAlone ? "COVER ALONE: ON" : "COVER ALONE: OFF");
            event.accepted = true;
            return;
        }

        if (event.text === "i") {
            win.darkMode = !win.darkMode;
            win.say(win.darkMode ? "DARK MODE ACTIVE" : "LIGHT MODE ACTIVE");
            event.accepted = true;
            return;
        }

        if (event.text === "f") {
            win.fitPage();
            event.accepted = true;
            return;
        }

        if (event.text === "w") {
            win.fitWidth();
            event.accepted = true;
            return;
        }

        // Zoom: '+' / '=' / '-'
        if (event.text === "+" || event.text === "=") {
            win.setZoom(win.zoomScale + 0.15);
            event.accepted = true;
            return;
        }
        if (event.text === "-") {
            win.setZoom(win.zoomScale - 0.15);
            event.accepted = true;
            return;
        }

        // Rotation: 'r' / 'R'
        if (event.text === "r") {
            win.rotateRight();
            event.accepted = true;
            return;
        }
        if (event.text === "R") {
            win.rotateLeft();
            event.accepted = true;
            return;
        }

        // Lens: 't' / Tab
        if (event.text === "t" || (event.key === Qt.Key_T && (event.modifiers & Qt.ControlModifier))) {
            win.showLens = !win.showLens;
            event.accepted = true;
            return;
        }

        if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
            win.cycleLensTab(event.key === Qt.Key_Backtab || (event.modifiers & Qt.ShiftModifier));
            event.accepted = true;
            return;
        }

        // Document Actions
        if (event.text === "o" || (event.key === Qt.Key_O && (event.modifiers & Qt.ControlModifier))) {
            filePicker.open();
            event.accepted = true;
            return;
        }

        if (event.text === ":") {
            conduit.text = "";
            conduit.focusInput();
            event.accepted = true;
            return;
        }

        if (event.text === "q") {
            win.exec("close");
            event.accepted = true;
            return;
        }
    }

    // ---- Conduit Language -------------------------------------------------
    //   open <path>
    //   page <n>
    //   book | single | spread | cover
    //   zoom <val> | fit | width | 100 | 150
    //   rotate | rotleft
    //   dark | light | invert
    //   find <term> | nextmatch | prevmatch
    //   toc | info | search | recent | close | keys
    function exec(line) {
        const raw = line.trim();
        if (raw === "") return;
        const parts = raw.split(/\s+/);
        const cmd = parts[0].toLowerCase();
        const arg = parts.slice(1).join(" ");

        if (cmd === "?" || cmd === "keys" || cmd === "help" || cmd === "codex") {
            win.showCheatsheet = !win.showCheatsheet;
            return;
        }

        if (cmd === "open" && arg) { win.openFile(arg); return; }
        if (cmd === "open" || cmd === "picker") { filePicker.open(); return; }

        if (cmd === "book" || cmd === "double" || cmd === "spread") {
            win.bookMode = true;
            win.say("BOOK SPREAD MODE ACTIVE");
            return;
        }
        if (cmd === "single" || cmd === "scroll") {
            win.bookMode = false;
            win.say("SINGLE PAGE MODE ACTIVE");
            return;
        }
        if (cmd === "cover") {
            win.coverAlone = !win.coverAlone;
            win.say(win.coverAlone ? "COVER ALONE: ON" : "COVER ALONE: OFF");
            return;
        }

        if (cmd === "page" || cmd === "p" || cmd === "goto") {
            const p = parseInt(arg);
            if (p > 0) {
                if (doc.status === PdfDocument.Ready) {
                    win.goToPage(Math.min(doc.pageCount - 1, p - 1));
                    win.say("PAGE " + p + " / " + doc.pageCount);
                } else {
                    win.restorePage = p - 1;
                }
            }
            return;
        }

        if (cmd === "next") { win.nextPage(); return; }
        if (cmd === "prev" || cmd === "previous") { win.prevPage(); return; }

        if (cmd === "zoom" && arg) {
            const z = parseFloat(arg) || (parseInt(arg) / 100.0);
            if (z > 0) win.setZoom(z);
            return;
        }
        if (cmd === "fit" || cmd === "fitpage") {
            win.fitPage();
            return;
        }
        if (cmd === "width" || cmd === "fitwidth") {
            win.fitWidth();
            return;
        }

        if (cmd === "rotate" || cmd === "rot" || cmd === "r") {
            win.rotateRight();
            return;
        }
        if (cmd === "rotleft" || cmd === "rccw") {
            win.rotateLeft();
            return;
        }

        if (cmd === "dark" || cmd === "invert") { win.darkMode = true; win.say("DARK MODE ACTIVE"); return; }
        if (cmd === "light" || cmd === "normal") { win.darkMode = false; win.say("LIGHT MODE ACTIVE"); return; }

        if (cmd === "find" || cmd === "search") {
            if (pdfView.searchModel) pdfView.searchModel.searchString = arg;
            lens.activeTab = "search";
            win.showLens = true;
            return;
        }
        if (cmd === "n" || cmd === "nextmatch") {
            win.searchNext();
            return;
        }
        if (cmd === "prevmatch") {
            win.searchPrev();
            return;
        }

        if (cmd === "toc" || cmd === "outline") {
            lens.activeTab = "toc";
            win.showLens = true;
            return;
        }
        if (cmd === "specs" || cmd === "info") {
            lens.activeTab = "info";
            win.showLens = true;
            return;
        }

        if (cmd === "recent" || cmd === "recents" || cmd === "library") {
            win.fileUrl = "";
            win.filePath = "";
            return;
        }

        if (cmd === "close") {
            win.saveCurrentSession();
            win.fileUrl = "";
            win.filePath = "";
            return;
        }

        // Direct number means jump to page
        if (/^\d+$/.test(cmd)) {
            const p = parseInt(cmd);
            if (p > 0 && p <= doc.pageCount) win.goToPage(p - 1);
            return;
        }

        win.say("UNKNOWN COMMAND: " + cmd.toUpperCase());
    }

    // ---- Drawing ----------------------------------------------------------
    Rectangle {
        id: rootField
        anchors.fill: parent
        // Modern Cyber: the slab; Hyprland rounds the window to Theme.radius.
        radius: Theme.radius
        color: Theme.modern ? Theme.slab : Theme.card

        MouseArea {
            anchors.fill: parent
            propagateComposedEvents: true
            onPressed: mouse => {
                if (!conduit.inputFocus) keyRoot.forceActiveFocus();
                mouse.accepted = false;
            }
        }
    }

    // Central Key Listener Item
    Item {
        id: keyRoot
        anchors.fill: parent
        focus: true
        Keys.enabled: !conduit.inputFocus
        Keys.onPressed: event => win.handleKey(event)
    }

    // EdgeRuler Top Bar
    EdgeRuler {
        id: ruler
        width: parent.width
        cells: (doc.status === PdfDocument.Ready && win.filePath !== "") ? [
            ["DOC", win.fileName ? (win.fileName.length > 20 ? win.fileName.slice(0, 18) + "…" : win.fileName) : "READY"],
            ["PAGE", "" + (win.currentPage + 1) + " / " + doc.pageCount],
            ["LAYOUT", win.bookMode ? "OPEN BOOK" : "SINGLE"],
            ["ZOOM", Math.round(win.zoomScale * 100) + "%"],
            ["ROT", win.pageRotation + "°"],
            ["MODE", win.darkMode ? "DARK" : "LIGHT"]
        ] : [
            ["CODEX", "FOLIO"],
            ["STATUS", "LIBRARY"],
            ["RECENTS", "" + win.recents.length],
            ["HINT", "[?] KEYS CODEX"]
        ]
        readout: win.numBuffer !== "" ? ("GOTO PAGE " + win.numBuffer + "…")
            : (win.pendingG ? "PRESS g AGAIN FOR FIRST PAGE"
            : (win.note !== "" ? win.note
            : (doc.title ? doc.title : win.fileName)))
    }

    // Body
    Item {
        id: body
        anchors { top: ruler.bottom; bottom: conduit.top; left: parent.left; right: parent.right }

        // MODE A: LIBRARY / RECENTS FIELD (when no document is open)
        Item {
            anchors.fill: parent
            visible: win.filePath === "" || doc.status !== PdfDocument.Ready

            Flickable {
                anchors.fill: parent
                anchors.margins: Theme.gutter
                contentHeight: recentCol.implicitHeight + 40
                clip: true

                Column {
                    id: recentCol
                    width: parent.width
                    spacing: Theme.gutter

                    // Drop / Open Hero Box
                    Rectangle {
                        radius: Theme.modern ? 12 : 0
                        width: parent.width
                        height: 140
                        color: Theme.modern ? Theme.raised : Theme.cardDark
                        border.width: Theme.modern ? 0 : (1)
                        border.color: Theme.accentEdge

                        DropArea {
                            anchors.fill: parent
                            onDropped: drop => {
                                if (drop.hasUrls && drop.urls.length > 0) {
                                    win.openFile(drop.urls[0].toString());
                                }
                            }
                        }

                        Column {
                            anchors.centerIn: parent
                            spacing: Theme.pad
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: "FOLIO DOCUMENT CODEX"
                                color: Theme.accent
                                font.family: Theme.fontDisplay
                                font.pixelSize: Theme.szLead
                                font.letterSpacing: Theme.trkWide
                                font.capitalization: Theme.labelCase
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: "DRAG & DROP A PDF, PRESS [O] TO BROWSE, OR PRESS [1-9] TO SELECT A RECENT MANUAL"
                                color: Theme.dim
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.szMicro
                            }
                            Row {
                                anchors.horizontalCenter: parent.horizontalCenter
                                spacing: Theme.pad
                                Btn {
                                    text: "OPEN PDF FILE"
                                    jp: "開く"
                                    tint: Theme.accent
                                    onClicked: filePicker.open()
                                }
                                Btn {
                                    text: "KEY MATRIX [?]"
                                    jp: "案内"
                                    onClicked: win.showCheatsheet = true
                                }
                            }
                        }
                    }

                    // Recents Grid
                    Column {
                        width: parent.width
                        spacing: Theme.pad
                        visible: win.recents.length > 0

                        Row {
                            spacing: Theme.gap + 2
                            Badge { text: "LIBRARY"; tint: Theme.accent }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "RECENTLY ACCESSED DOCUMENTS (" + win.recents.length + ")  —  USE [J/K] + [ENTER] OR [1-9]"
                                color: Theme.dim
                                font.family: Theme.fontDisplay
                                font.pixelSize: Theme.szMicro
                                font.letterSpacing: Theme.trkLabel
                                font.capitalization: Theme.labelCase
                            }
                        }

                        Flow {
                            width: parent.width
                            spacing: Theme.pad

                            Repeater {
                                model: win.recents
                                Rectangle {
                                    radius: Theme.modern ? Theme.ctlRadius : 0
                                    Glow { edge: true; radius: parent.radius; on: parent.isSelected; spread: 12 }
                                    id: recentItem
                                    required property var modelData
                                    required property int index
                                    readonly property bool isSelected: (win.filePath === "" || doc.status !== PdfDocument.Ready) && win.selectedRecentIndex === index

                                    width: Math.max(340, Math.floor((recentCol.width - Theme.pad) / 2))
                                    height: 78
                                    color: Theme.modern ? (isSelected || mouseR.containsMouse ? Theme.raisedHi : Theme.raised) : isSelected || mouseR.containsMouse ? Theme.cardHover : Theme.cardDark
                                    border.width: Theme.modern ? 0 : (isSelected ? 2 : 1)
                                    border.color: isSelected ? Theme.accent : (mouseR.containsMouse ? Theme.accentEdge : Theme.edge)

                                    MouseArea {
                                        id: mouseR
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            win.selectedRecentIndex = index;
                                            win.openFile(modelData.path, modelData.page);
                                        }
                                    }

                                    Column {
                                        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: Theme.pad }
                                        spacing: 3

                                        Row {
                                            width: parent.width
                                            spacing: Theme.pad

                                            Badge {
                                                visible: index < 9
                                                text: "[" + (index + 1) + "]"
                                                tint: recentItem.isSelected ? Theme.accent : Theme.dim
                                            }

                                            Text {
                                                text: modelData.title || modelData.path.split("/").slice(-1)[0]
                                                color: recentItem.isSelected || mouseR.containsMouse ? Theme.accent : Theme.text
                                                font.family: Theme.fontDisplay
                                                font.pixelSize: Theme.szValue
                                                font.weight: Font.DemiBold
                                                elide: Text.ElideRight
                                                width: parent.width - (progBadge.visible ? progBadge.width + 10 : 0) - (index < 9 ? 36 : 0)
                                            }

                                            Badge {
                                                id: progBadge
                                                visible: modelData.page !== undefined && modelData.page > 0
                                                text: "p." + (modelData.page + 1) + (modelData.pageCount ? " / " + modelData.pageCount : "")
                                                tint: Theme.accent
                                            }
                                        }

                                        Text {
                                            width: parent.width
                                            text: modelData.path
                                            color: Theme.dim
                                            font.family: Theme.fontMono
                                            font.pixelSize: Theme.szMicro
                                            elide: Text.ElideMiddle
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // MODE B: DOCUMENT VIEWER + LENS
        Item {
            anchors.fill: parent
            visible: win.filePath !== "" && doc.status === PdfDocument.Ready

            // Viewport Area
            Item {
                id: docContainer
                anchors {
                    left: parent.left
                    right: win.showLens ? lensContainer.left : parent.right
                    top: parent.top
                    bottom: parent.bottom
                }

                Rectangle {
                    anchors.fill: parent
                    color: Theme.bg
                }

                // 1. OPEN BOOK SPREAD (Double Page View)
                BookSpread {
                    id: bookSpread
                    anchors.fill: parent
                    visible: win.bookMode
                    document: doc
                    currentPage: win.currentPage
                    coverAlone: win.coverAlone
                    zoomScale: win.zoomScale
                    pageRotation: win.pageRotation
                    darkMode: win.darkMode
                    onPageChanged: p => win.currentPage = p
                }

                // 2. SINGLE PAGE CONTINUOUS SCROLL
                PdfMultiPageView {
                    id: pdfView
                    anchors.fill: parent
                    visible: !win.bookMode
                    document: doc
                    renderScale: win.zoomScale
                    pageRotation: win.pageRotation
                    onCurrentPageChanged: if (!win.bookMode) win.currentPage = currentPage

                    layer.enabled: win.darkMode
                    layer.effect: MultiEffect {
                        brightness: -0.15
                        contrast: 0.25
                        colorization: 0.1
                        colorizationColor: Theme.accent
                    }
                }

                // Floating Tactical GOTO HUD Indicator
                Rectangle {
                    radius: Theme.modern ? height / 2 : 0
                    Glow { radius: parent.radius; strength: 0.35; spread: 12 }
                    visible: win.numBuffer !== ""
                    anchors { right: parent.right; bottom: toolRowPlate.top; margins: Theme.pad }
                    width: gotoRow.implicitWidth + 24
                    height: 36
                    color: Theme.cardDark
                    border.width: Theme.modern ? 0 : (1)
                    border.color: Theme.accent
                    z: 99

                    Row {
                        id: gotoRow
                        anchors.centerIn: parent
                        spacing: 8
                        Badge { text: "GOTO"; tint: Theme.accent }
                        Text {
                            text: "PAGE " + win.numBuffer
                            color: Theme.text
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.szValue
                            font.weight: Font.Bold
                        }
                        Text {
                            text: "█"
                            color: Theme.accent
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.szValue
                            SequentialAnimation on opacity {
                                loops: Animation.Infinite
                                PropertyAnimation { to: 0.2; duration: 350 }
                                PropertyAnimation { to: 1.0; duration: 350 }
                            }
                        }
                    }
                }

                // Floating Tactile Toolbar
                Rectangle {
                    radius: Theme.modern ? height / 2 : 0
                    id: toolRowPlate
                    anchors { right: parent.right; bottom: parent.bottom; margins: Theme.pad }
                    width: toolRow.implicitWidth + Theme.pad * 2
                    height: 36
                    color: Theme.cardDark
                    border.width: Theme.modern ? 0 : (1)
                    border.color: Theme.line2

                    Row {
                        id: toolRow
                        anchors.centerIn: parent
                        spacing: Theme.gap + 2

                        Btn {
                            implicitHeight: 24; implicitWidth: 28; text: "−"
                            onClicked: win.setZoom(win.zoomScale - 0.15)
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: Math.round(win.zoomScale * 100) + "%"
                            color: Theme.accent
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.szMicro
                        }
                        Btn {
                            implicitHeight: 24; implicitWidth: 28; text: "+"
                            onClicked: win.setZoom(win.zoomScale + 0.15)
                        }
                        Btn {
                            implicitHeight: 24; implicitWidth: 54
                            text: win.bookMode ? "BOOK" : "SINGLE"
                            jp: win.bookMode ? "見開" : "単頁"
                            active: win.bookMode
                            tint: Theme.accent
                            onClicked: win.bookMode = !win.bookMode
                        }
                        Btn {
                            implicitHeight: 24; implicitWidth: 44
                            text: win.darkMode ? "DARK" : "LIGHT"
                            active: win.darkMode
                            tint: Theme.accent
                            onClicked: win.darkMode = !win.darkMode
                        }
                        Btn {
                            implicitHeight: 24; implicitWidth: 38
                            text: "TOC"
                            active: win.showLens
                            onClicked: win.showLens = !win.showLens
                        }
                        Btn {
                            implicitHeight: 24; implicitWidth: 28
                            text: "?"
                            active: win.showCheatsheet
                            onClicked: win.showCheatsheet = !win.showCheatsheet
                        }
                    }
                }
            }

            // Side Lens (TOC, Search, Specs)
            Rectangle {
                radius: Theme.modern ? Theme.ctlRadius : 0
                id: lensContainer
                anchors { right: parent.right; top: parent.top; bottom: parent.bottom }
                width: 380
                color: Theme.modern ? "transparent" : Theme.cardDark
                border.width: Theme.modern ? 0 : (1)
                border.color: Theme.line2
                visible: win.showLens

                TocLens {
                    id: lens
                    anchors.fill: parent
                    doc: doc
                    searchModel: pdfView.searchModel
                    filePath: win.filePath
                    currentPage: win.currentPage
                    onJumpToPage: p => win.goToPage(p)
                }
            }
        }
    }

    // Bottom Conduit
    Conduit {
        id: conduit
        // Modern Cyber: a thin bar Theme.barInset inside the window.
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: Theme.modern ? Theme.barInset : 0 }
        verbs: [
            { key: "open",     label: "OPEN",   inert: true },
            { key: win.bookMode ? "single" : "book", label: win.bookMode ? "SINGLE" : "BOOK", active: win.bookMode },
            { key: "fit",      label: "FIT",    inert: true },
            { key: "rotate",   label: "ROT",    inert: true },
            { key: "dark",     label: "DARK",   active: win.darkMode },
            { key: "light",    label: "LIGHT",  active: !win.darkMode },
            { key: "toc",      label: "TOC",    active: win.showLens },
            { key: "?",        label: "KEYS",   active: win.showCheatsheet },
            { key: "recent",   label: "RECENTS", active: win.filePath === "" }
        ]
        status: win.numBuffer !== "" ? "GOTO p." + win.numBuffer : (win.note !== "" ? win.note : (doc.status === PdfDocument.Ready ? "p." + (win.currentPage + 1) + " of " + doc.pageCount : "CODEX READY"))
        onCommand: line => { win.exec(line); keyRoot.forceActiveFocus(); }
        onVerb: key => { win.exec(key); keyRoot.forceActiveFocus(); }
        onCleared: {
            if (pdfView.searchModel) pdfView.searchModel.searchString = "";
            win.say("");
            keyRoot.forceActiveFocus();
        }
    }

    // Cheatsheet Overlay Modal
    CheatsheetOverlay {
        id: cheatsheet
        anchors.fill: parent
        z: 1000
        visible: win.showCheatsheet
        onDismissed: win.showCheatsheet = false
    }
}
