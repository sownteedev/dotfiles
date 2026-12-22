function normalizeUmbriel(state) {
    var outputs = state.outputs || [];
    var activeByOutput = {};
    var positions = {};
    var focusedOutput = "";
    outputs.forEach(function (output) {
        positions[output.name] = output.position || {x: 0, y: 0};
        if (output.focused && output.enabled !== false)
            focusedOutput = output.name;
    });
    var floating = {};
    var workspaces = (state.workspaces || []).map(function (workspace) {
        if (workspace.active)
            activeByOutput[workspace.output] = String(workspace.id);
        floating[String(workspace.id)] = workspace.layout === "stacking";
        return {
            id: String(workspace.id), idx: workspace.index,
            name: workspace.named ? String(workspace.name) : "",
            output: workspace.output, layout_mode: workspace.layout,
            active_window_id: workspace.focused_window || null,
            is_active: workspace.active === true,
            is_focused: workspace.focused === true
        };
    });
    var windows = (state.windows || []).filter(function (window) {
        return !!window.workspace || (window.visible && activeByOutput[window.output] !== undefined);
    }).map(function (window) {
        var workspaceId = window.pinned || !window.workspace ? activeByOutput[window.output] : window.workspace;
        var origin = positions[window.output] || {x: 0, y: 0};
        return {
            id: String(window.id), app_id: window.app_id, title: window.title,
            workspace_id: String(workspaceId), is_focused: window.active === true,
            is_floating: window.floating === true, is_fullscreen: window.fullscreen === true,
            is_minimized: window.minimized === true, is_pinned: window.pinned === true,
            is_visible: window.visible === true,
            layout: {
                pos_in_scrolling_layout: window.column >= 0 && window.row >= 0 ? [window.column, window.row] : null,
                tile_pos_in_workspace_view: [window.x - origin.x, window.y - origin.y],
                tile_size: [window.w, window.h], window_size: [window.w, window.h]
            }
        };
    });
    return {workspaces: workspaces, windows: windows, floating: floating,
        focused_output: focusedOutput, overview: {is_open: !!(state.overview && state.overview.open)}};
}
