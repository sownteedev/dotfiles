pragma Singleton
import QtQuick
import ".."

QtObject {
    id: root

    readonly property bool busy: query.active || writer.active
    property var changes: null
    property bool checkingRevision: false
    readonly property bool checkingUpdates: checkingRevision || updates.busy
    property string configPath: ""
    property bool connected: false
    property var editablePaths: []
    property string error: ""
    property string errorKey: ""
    property string overridesPath: ""
    property string pendingKey: ""
    property CoreRequest query: CoreRequest {
        timeoutMs: 12000

        onFailed: message => {
            root.checkingRevision = false;
            root.connected = false;
            root.error = message;
            root.queue = [];
            root.requested = {};
        }
        onSucceeded: result => {
            root.changes = result.changes ?? null;
            if (!root.revision || root.revision !== result.revision || (params.refresh && JSON.stringify(result.schema) !== JSON.stringify(root.schema)))
                root.schema = result.schema;
            root.sync(result);
            if (root.checkingRevision) {
                root.updates.check();
                root.checkingRevision = false;
            }
            root.dispatchNext();
        }
    }
    property var queue: []
    property var requested: ({})
    property string revision: ""
    property var schema: ({})
    readonly property int schemaCount: Object.keys(schema).length
    property bool supportsOverrides: false
    readonly property UmbrielUpdates updates: UmbrielUpdates {
        revision: root.revision
    }
    property var values: ({})
    property string version: ""
    readonly property bool writable: connected && supportsOverrides && overridesPath !== ""
    property CoreRequest writer: CoreRequest {
        cancellable: false
        timeoutMs: 40000

        onFailed: message => {
            root.errorKey = root.pendingKey;
            root.error = message;
            root.finishWrite(false);
        }
        onSucceeded: result => {
            root.sync(result);
            root.finishWrite(true);
        }
    }

    function applyToDotfiles(paths) {
        if (busy || queue.length || !paths.length || !paths.every(path => canApplyToDotfiles(path)))
            return;
        error = "";
        errorKey = "";
        queue = paths.map(path => ({
                    path,
                    promotion: values[path]
                }));
        dispatchNext();
    }
    function canApplyToDotfiles(path) {
        const state = values[path];
        return canEdit(state) && !!state.writable && state.override != null && !sameValue(state.override, state.base, path) && !sameValue(state.override, state.saved, path);
    }
    function canEdit(state) {
        return writable && !!state && state.runtime == null;
    }
    function checkUpdates() {
        if (busy || checkingUpdates)
            return;
        checkingRevision = true;
        refresh(true);
    }
    function currentValue(path) {
        return path in requested ? requested[path] : values[path]?.effective ?? null;
    }
    function dispatchNext() {
        if (busy || !queue.length)
            return;
        const entry = queue.shift();
        pendingKey = entry.path;
        if (entry.promotion) {
            const state = values[entry.path];
            const previous = entry.promotion;
            if (!canApplyToDotfiles(entry.path) || state.source !== previous.source || !sameValue(state.saved, previous.saved) || !sameValue(state.base, previous.base) || !sameValue(state.override, previous.override)) {
                errorKey = entry.path;
                error = qsTr("%1 changed. Refresh before applying to Dotfiles.").arg(entry.path);
                finishWrite(false);
                return;
            }
            writer.start("settings.umbriel.promote", {
                path: entry.path,
                version,
                expected: previous.effective
            });
            return;
        }
        entry.batch.version = version;
        writer.start("settings.umbriel.apply", entry.batch);
    }
    function finishWrite(success) {
        const path = pendingKey;
        pendingKey = "";
        if (!success)
            queue = queue.filter(entry => !entry.promotion);
        const next = queue.find(entry => entry.path === path);
        if (success && next && values[path]) {
            next.batch.expected[path] = values[path].effective;
        } else {
            if (next)
                queue = queue.filter(entry => entry.path !== path);
            const remaining = Object.assign({}, requested);
            delete remaining[path];
            requested = remaining;
        }
        dispatchNext();
    }
    function hasOverride(path) {
        const state = values[path];
        return state?.override != null && (schema[path]?.type !== "enum_or_array" || !sameValue(state.override, state.base, path));
    }
    function refresh(reloadSchema = false) {
        if (busy)
            return;
        error = "";
        errorKey = "";
        query.start("settings.umbriel.snapshot", {
            refresh: reloadSchema
        });
    }
    function sameValue(left, right, path = "") {
        if (schema[path]?.type === "enum_or_array" && left != null && right != null) {
            left = selection(path, left);
            right = selection(path, right);
        }
        return left === right || (Array.isArray(left) && Array.isArray(right) && JSON.stringify(left) === JSON.stringify(right));
    }
    function save(path, value) {
        const state = values[path];
        if (!canEdit(state))
            return;
        if (value !== undefined && schema[path]?.type === "enum_or_array")
            value = sameValue(value, state.base, path) ? undefined : selection(path, value);
        const batch = {
            set: {},
            unset: [],
            expected: {}
        };
        batch.expected[path] = state.effective;
        if (value === undefined)
            batch.unset.push(path);
        else
            batch.set[path] = value;
        if (!errorKey || errorKey === path) {
            error = "";
            errorKey = "";
        }
        requested = Object.assign({}, requested, {
            [path]: value === undefined ? state.base : value
        });
        queue = queue.filter(entry => entry.path !== path).concat([
            {
                path,
                batch
            }
        ]);
        dispatchNext();
    }
    function selection(path, value) {
        const selected = Array.isArray(value) ? value : [value];
        return schema[path].values.filter(type => type !== "all" && (selected.includes("all") || selected.includes(type)));
    }
    function sync(result) {
        revision = result.revision;
        configPath = result.configPath ?? "";
        overridesPath = result.overridesPath ?? "";
        version = result.version ?? "";
        supportsOverrides = result.writeMode === "overrides" && version !== "";
        values = result.values;
        const next = Object.keys(values).sort();
        if (next.join("\n") !== editablePaths.join("\n"))
            editablePaths = next;
        connected = true;
    }
}
