pragma Singleton

// The one place the desktop's design lives.
//
// Before this existed, all seven modules carried a byte-identical col() and
// their own FileView on qml_color.json -- nine watchers on one file. That is
// what made the colour-pickup bug so expensive: the onLoadedChanged/onLoaded
// fix had to land in six places and one was missed. Fix it here now.
//
// Colours come from ../qml_color.json, rewritten by hypr/bin/tokyo-palette
// after every wallpaper change. Every colour comes from the wallpaper, lifted
// only as far as legibility needs; alert and warn are the only fixed
// colours, because colour in this design only ever means "wrong".
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    // ---- design ----------------------------------------------------------
    // Two designs over one palette, from qs-settings' INTERFACE page (or
    // `qs-do settings design modern`). "cyber26" is the default; "modern" is
    // Modern Cyber, the Monolith: solid square slabs with no edge, Anurati
    // titles, lowercase labels, space instead of rules, one accent rail for
    // focus. Components branch on `modern` only where a token cannot say it.
    readonly property string design: Prefs.get("ui.design", "cyber26")
    readonly property bool   modern: root.design === "modern"

    // ---- palette ---------------------------------------------------------
    property var palette: ({})

    function col(key, fallback) {
        const v = root.palette[key];
        return (typeof v === "string" && v.length > 3) ? "#" + v.replace(/^#+/, "") : fallback;
    }

    readonly property color bg:      col("windowBackground", "#0A0A08")
    readonly property color layer1:  col("layerBackground1", "#0F0F0D")
    readonly property color layer2:  col("layerBackground2", "#181814")
    readonly property color layer3:  col("layerBackground3", "#23231D")
    readonly property color text:    col("primaryText",      "#E9EAEC")
    readonly property color dim:     col("secondaryText",    "#6C747F")
    readonly property color line:    col("borderPrimary",    "#2D6376")
    readonly property color line2:   col("borderSecondary",  "#23231D")
    readonly property color accent:  col("accentPrimary",    "#80DAFA")
    readonly property color accent2: col("accentSecondary",  "#39A1C6")
    readonly property color accentDim: col("accentDim",      "#16485A")
    readonly property color onAccent:  col("accentPrimaryText", "#0A0A08")
    readonly property color alert:   col("alert",            "#FF4D5A")
    readonly property color warn:    col("warn",             "#FFB020")

    // ---- derived -----------------------------------------------------------
    // One name per colour that actually renders. There used to be 48 names
    // for about 25 colours, and some lied: "neonMagenta" was the second
    // accent, a blue. There is no "ok" -- tokyo-palette writes the accent
    // there, because colour only reports what is wrong.
    //
    // Cards are the panel material: a palette layer, translucent over blur.
    readonly property color card:        Qt.rgba(layer1.r, layer1.g, layer1.b, 0.72)
    readonly property color cardDark:    Qt.rgba(bg.r, bg.g, bg.b, 0.76)     // no scrim behind it
    readonly property color cardHover:   Qt.rgba(layer2.r, layer2.g, layer2.b, 0.68)
    readonly property color cardActive:  Qt.rgba(accentDim.r, accentDim.g, accentDim.b, 0.50)
    readonly property color cardPressed: Qt.rgba(accentDim.r, accentDim.g, accentDim.b, 0.70)
    readonly property color socket:      Qt.rgba(layer2.r, layer2.g, layer2.b, 0.55) // unlit meter cell
    // Edges. `line` is the palette's hairline; these are drawn over cards.
    readonly property color edge:        Qt.rgba(1.0, 1.0, 1.0, 0.08)
    readonly property color accentEdge:  Qt.rgba(accent.r, accent.g, accent.b, 0.45)
    readonly property color accentWash:  Qt.rgba(accent.r, accent.g, accent.b, 0.12)
    readonly property color shadow:      Qt.rgba(0.0, 0.0, 0.0, 0.70)
    // 0.75 keeps faint text at ~3.3:1 on a card; 0.5 was 1.75:1, i.e. unread.
    readonly property color faint:       Qt.rgba(dim.r, dim.g, dim.b, 0.75)
    // Modern Cyber's slab: the background, translucent enough that the blur
    // behind reads as depth -- by how bright the wallpaper is (tokyo-palette's
    // wallpaperLuma, 0 black .. 1 white). 0.80 over a dark one, ~0.94 over a
    // white one, where 0.80 washed the text grey. The two numbers are the knob.
    readonly property real  wallLuma:    typeof palette.wallpaperLuma === "number" ? palette.wallpaperLuma : 0.1
    readonly property real  slabAlpha:   Math.max(0.78, Math.min(0.94, 0.78 + 0.16 * wallLuma))
    readonly property color slab:        Qt.rgba(bg.r, bg.g, bg.b, slabAlpha)
    // Modern Cyber's flat fills: the text colour at low alpha, so a card or a
    // button is one step lighter than what it sits on, never a hue or an edge.
    readonly property color raised:      Qt.rgba(text.r, text.g, text.b, 0.05)
    readonly property color raisedHi:    Qt.rgba(text.r, text.g, text.b, 0.10)
    // ...and one step darker. The rule: what you type into is sunken (the
    // conduit, fields), what you press is raised (Btn), nothing else is filled.
    readonly property color sunken:      Qt.rgba(0, 0, 0, 0.30)
    // The JP micro-labels, off from qs-settings' INTERFACE page. Every JP
    // text in common/ and the deck ANDs this into its `visible`.
    readonly property bool  showJP:          Prefs.get("ui.jp", true)
    // Tuned against the accent (~3.4:1 on a card). Every JP label draws in
    // the accent; one drawn in `line` would land at 1.5:1.
    readonly property real  opacityJP:       0.55
    readonly property int   weightJP:        Font.Light

    // FileView, not a one-shot read: the palette is rewritten under us on
    // every wallpaper change. onLoaded (the signal) and NOT onLoadedChanged
    // (the property handler) -- the latter fires once and never again.
    FileView {
        id: paletteFile
        path: Quickshell.shellDir + "/../qml_color.json"
        blockLoading: true   // and read on completion, as in Prefs: a view made now draws the real palette
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.readPalette()
    }
    function readPalette() { try { root.palette = JSON.parse(paletteFile.text()); } catch (e) { root.palette = {}; } }
    Component.onCompleted: root.readPalette()

    // ---- type ------------------------------------------------------------
    // Display is a condensed grotesque: it is what makes a dense readout look
    // engineered rather than merely small. Mono carries anything that must
    // not reflow as digits change. JP carries the micro-labels.
    // A face from qs-settings' INTERFACE page, if it is installed; a typo
    // or an uninstalled face keeps the default instead of Qt's guess.
    function face(key, fallback) {
        const f = Prefs.get(key, "");
        return f !== "" && Qt.fontFamilies().indexOf(f) >= 0 ? f : fallback;
    }
    // Modern Cyber is Geist; a face picked on the INTERFACE page wins in both.
    readonly property string defaultDisplay: modern ? "Geist" : "Barlow Semi Condensed"
    readonly property string defaultMono:    modern ? "Geist Mono" : "CaskaydiaCove Nerd Font"
    readonly property string fontDisplay: face("ui.fontDisplay", defaultDisplay)
    readonly property string fontMono:    face("ui.fontMono", defaultMono)
    readonly property string fontJP:      "Noto Sans CJK JP"
    // Panel and app titles. Anurati is wide sci-fi caps and unreadable small,
    // so it is never anything but a title.
    readonly property string fontTitle: modern && Qt.fontFamilies().indexOf("Anurati") >= 0 ? "Anurati" : fontDisplay
    // Labels are typed in caps; Modern Cyber lowers them where they are
    // drawn. Data (names, titles, SSIDs) never gets this.
    readonly property int    labelCase: modern ? Font.AllLowercase : Font.MixedCase

    // Five steps, and every size on the desktop is one of them. 10px is the
    // floor for anything a person reads. Literals fold to the nearest step:
    // 11-13 -> szBody, 14-18 -> szValue. The launcher's 44px clock is the
    // one exception left.
    readonly property int szMicro:   10   // labels, units, chips
    readonly property int szBody:    12   // running text, secondary rows
    readonly property int szValue:   15   // the number you read; panel titles
    readonly property int szLead:    20   // section head
    readonly property int szDisplay: 154  // the lock/idle clock
    readonly property int szHero:    56   // Modern Cyber's big thin numerals

    // ---- space -----------------------------------------------------------
    // Unit is 4. Four steps, because a spacing that is not one of these is
    // almost always a number someone nudged until it looked right once.
    readonly property int gap:    4       // inside a row
    readonly property int pad:    12      // inside a component
    readonly property int gutter: 20      // between components
    readonly property int bay:    48      // between regions

    // ---- corners ---------------------------------------------------------
    // Cyber 26 is square. In Modern Cyber a box nested in another keeps its
    // corner concentric: inner = outer - the padding between them (and so
    // outer = inner + padding). The slab is 20, the card `pad` inside it 8.
    // A control alone in a body is not nested in a corner; it takes ctlRadius.
    // 20 is also the most a Hyprland window rule takes (the app windows).
    readonly property int radius:    modern ? 20 : 0   // slabs; app windows (Hyprland, via qs-settings)
    readonly property int ctlRadius: modern ? 8 : 0    // buttons
    readonly property int barInset:  8                 // a command bar's inset from its slab: radius - 8
    function inner(outer, padding) { return Math.max(0, outer - padding); }

    // Deck panel widths. Two, plus fullBleed: a switch between views of the
    // same width is a crossfade, not the chassis sliding and resizing. There
    // were fourteen widths for seventeen views. Heights still follow content.
    readonly property int panelS: 860
    readonly property int panelM: 1080
    readonly property int panelL: 1300

    // ---- tracking (Apple Optical Sizing) ---------------------------------
    // A function of scale, not a per-call decision. Condensed faces need air
    // at label size and tight tracking at display size; mono needs none.
    // Literals fold by value: <=0.8 tight, 1-2 label, >=2.2 wide.
    readonly property real trkDisplay: -4.0 // szDisplay only
    // Lowercase Geist needs almost none; Anurati is wide already, but caps
    // that size still want air.
    readonly property real trkTight:    0.5 // mono values
    readonly property real trkLabel:    modern ? 0.3 : 1.6 // labels
    readonly property real trkWide:     modern ? 0.6 : 3.2 // headings
    readonly property real trkTitle:    modern ? 4.0 : trkWide // panel and app titles

    // ---- motion ------------------------------------------------------------
    // Motion starts from the current value and responds on pointer-down.
    // Transitions fold by length: <=150 easeFast, 160-240 ease, 250-450 morph.
    // Loop periods (blinks, spinners) are not transitions and stay literal.
    //
    // Bounce belongs to the island alone (frame/shell.qml's OutBack): it is
    // the one object that behaves physically. Everything else eases out with
    // OutCubic -- a 1000px panel overshooting on every view switch is wobble.
    // 0 with motion off (qs-settings' INTERFACE page): every transition
    // timed from these lands at once. decay and hold are not motion.
    readonly property int  motion:  Prefs.get("ui.motion", true) ? 1 : 0
    readonly property real ghost:   0.35  // resting opacity of a stale value
    readonly property int  tapSnapMs: 45 * motion  // pointer-down tactile snap
    readonly property int  snapMs:  75 * motion    // mechanical tactile snap
    readonly property int  easeFastMs: 120 * motion // hover, focus, small colour changes
    readonly property int  easeMs:  180 * motion   // generic state transition
    readonly property int  morphMs: 320 * motion   // geometry: panels moving and resizing
    readonly property int  countMs: 380 * motion   // digit roll / meter sweep
    readonly property int  decayMs: 2500  // full -> ghost once it goes stale
    readonly property int  holdMs:  3000  // how long a change counts as fresh

    // ---- semantics -------------------------------------------------------
    // Colour is never decoration here. A screen with no amber and no red on
    // it means nothing is wrong, and that is the only thing colour reports.
    readonly property int threshWarn:  75
    readonly property int threshAlert: 90

    function level(pct) {
        if (pct >= root.threshAlert) return root.alert;
        if (pct >= root.threshWarn)  return root.warn;
        return root.accent;
    }
}
