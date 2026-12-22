import QtQuick

QtObject {
    readonly property var items: [
        {
            key: "general",
            title: qsTr("General"),
            icon: "preferences-system-symbolic",
            subtitle: qsTr("Window activation, Xwayland and screen sharing"),
            groups: ["general", "screencast"],
            keywords: "X11 primary output maximize dialogs modifier key dynamic confirmation"
        },
        {
            key: "appearance",
            title: qsTr("Appearance"),
            icon: "preferences-desktop-theme-symbolic",
            subtitle: qsTr("Corners, borders, shadows, blur and window decorations"),
            groups: ["appearance", "appearance.blur", "appearance.shadow", "appearance.tab_bar", "appearance.title_bar"]
        },
        {
            key: "colors",
            title: qsTr("Colors"),
            icon: "applications-graphics-symbolic",
            subtitle: qsTr("Override individual colors or follow the theme from your config"),
            groups: ["colors", "colors.border", "colors.overview", "colors.tab_bar", "colors.title_bar"]
        },
        {
            key: "layout",
            title: qsTr("Layout"),
            icon: "view-grid-symbolic",
            subtitle: qsTr("Default mode, gaps, tiling and tab behavior"),
            groups: ["layout", "layout.scrolling", "layout.dwindle", "layout.master", "layout.stacking", "layout.stacking.drop_zone_actions", "layout.tabs", "layout.struts"],
            keywords: "extent presets fullscreen pinned"
        },
        {
            key: "workspaces",
            title: qsTr("Workspaces"),
            icon: "view-dual-symbolic",
            subtitle: qsTr("Workspace rules, output profiles and navigation"),
            groups: ["workspaces"],
            keywords: "display monitor persistent layout HDR"
        },
        {
            key: "input",
            title: qsTr("Input"),
            icon: "input-keyboard-symbolic",
            subtitle: qsTr("Keyboard, focus, pointer and touch devices"),
            groups: ["input", "input.focus", "input.keyboard", "input.cursor", "input.mouse", "input.mouse.scroll_factor", "input.touchpad", "input.touchpad.scroll_factor", "input.touchpad.gestures.three_finger", "input.touchpad.gestures.four_finger", "input.drag_edge_scroll", "input.touch", "input.tablet"],
            keywords: "layout model variant options XKB calibration matrix map output"
        },
        {
            key: "animation",
            title: qsTr("Animations"),
            icon: "media-playback-start-symbolic",
            subtitle: qsTr("Motion, duration and curves for each transition"),
            groups: ["animation", "animation.windows_in", "animation.windows_out", "animation.windows_move", "animation.windows_resize", "animation.windows_minimize", "animation.windows_drag", "animation.windows_opacity", "animation.workspaces", "animation.overview", "animation.scratchpad", "animation.dialogs", "animation.layers", "animation.border", "animation.dim_unfocused"]
        },
        {
            key: "effects",
            title: qsTr("Effects"),
            icon: "applications-multimedia-symbolic",
            subtitle: qsTr("Choose existing effects by name for windows, borders and cursor"),
            groups: ["effects"]
        },
        {
            key: "overview",
            title: qsTr("Overview"),
            icon: "view-reveal-symbolic",
            subtitle: qsTr("Workspace previews, window switcher and hot corners"),
            groups: ["overview", "overview.switcher", "overview.spread", "hot_corners", "hot_corners.top_left", "hot_corners.top_right", "hot_corners.bottom_left", "hot_corners.bottom_right"],
            keywords: "hot corners action delay shortcuts"
        },
        {
            key: "keybinds",
            title: qsTr("Keybinds"),
            icon: "input-keyboard-symbolic",
            subtitle: qsTr("Record shortcuts, assign actions and manage submaps"),
            groups: [],
            collection: "keybinds",
            keywords: "keyboard hotkey shortcuts global spawn command"
        },
        {
            key: "window_rule",
            title: qsTr("Window Rules"),
            icon: "preferences-system-windows-symbolic",
            subtitle: qsTr("Match applications and control how their windows open"),
            groups: [],
            collection: "window_rule",
            keywords: "app_id title floating pinned opacity match"
        },
        {
            key: "layer_rule",
            title: qsTr("Layer Rules"),
            icon: "view-list-symbolic",
            subtitle: qsTr("Match shell surfaces and tune blur or capture privacy"),
            groups: [],
            collection: "layer_rule",
            keywords: "namespace blur block capture"
        },
        {
            key: "scratchpad",
            title: qsTr("Scratchpads"),
            icon: "view-pin-symbolic",
            subtitle: qsTr("Named scratchpads, launch commands and layouts"),
            groups: [],
            collection: "scratchpad"
        },
        {
            key: "autostart",
            title: qsTr("Autostart"),
            icon: "media-playback-start-symbolic",
            subtitle: qsTr("Commands Umbriel runs at login"),
            groups: [],
            collection: "general.autostart",
            keywords: "startup launch"
        },
        {
            key: "environment",
            title: qsTr("Environment"),
            icon: "utilities-terminal-symbolic",
            subtitle: qsTr("Environment variables for applications started by Umbriel"),
            groups: [],
            collection: "environment",
            keywords: "session variables"
        },
        {
            key: "advanced",
            title: qsTr("Advanced"),
            icon: "applications-engineering-symbolic",
            subtitle: qsTr("Lid events, GPU exclusions, security contexts and schema"),
            groups: [],
            keywords: "lid drm security context schema overrides"
        }
    ]
    readonly property var links: items.map((item, index) => Object.assign({
            page: page,
            section: index
        }, item))
    readonly property int page: 4
    readonly property var searchItems: links.map(item => ({
                page: page,
                section: item.section,
                title: item.title,
                group: "Umbriel",
                keywords: ["umbriel", item.subtitle, item.groups.join(" "), item.keywords || "", ({
                            input: "device overrides",
                            animation: "bezier springs",
                            effects: "presets pools shader"
                        })[item.key] || ""].join(" ")
            })).concat([
        {
            page: page,
            section: items.findIndex(item => item.key === "input"),
            title: qsTr("Allow X11 input without prompting"),
            group: qsTr("Umbriel · Input"),
            keywords: "input.x11_input_allow xwayland keyboard mouse permission xtest"
        },
        {
            page: page,
            section: items.findIndex(item => item.key === "overview"),
            title: qsTr("Window switcher"),
            group: qsTr("Umbriel · Overview"),
            keywords: "alt+tab alt tab carousel grid compact icons mru recent window previews"
        }
    ])
}
