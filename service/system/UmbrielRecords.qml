import QtQuick
import ".."

QtObject {
    id: root

    readonly property bool busy: query.active || writer.active
    property var data: null
    property string error: ""
    property string group: ""
    property CoreRequest query: CoreRequest {
        onFailed: message => {
            delete root.snapshots[root.group];
            root.data = null;
            root.error = message;
        }
        onSucceeded: result => {
            if (result.group === root.group) {
                root.snapshots[result.group] = result;
                root.data = result;
            }
        }
    }
    readonly property bool readOnly: data?.readonly === true
    readonly property var rows: data?.rows ?? []
    property var snapshots: ({})
    readonly property bool writable: !!data && data.group === group && !readOnly && !busy
    property CoreRequest writer: CoreRequest {
        cancellable: false
        timeoutMs: 40000

        onFailed: message => {
            const same = root.writer.params.group === root.group;
            root.writer.params = {};
            if (same)
                root.error = message;
            else
                root.refresh();
        }
        onSucceeded: () => {
            root.writer.params = {};
            root.snapshots = {};
            root.refresh();
            UmbrielService.refresh();
        }
    }

    function edit(index, changes) {
        if (!writable)
            return;
        error = "";
        const params = Object.assign({
            group,
            version: data.version
        }, changes);
        if (index >= 0)
            params.index = index;
        writer.start("settings.umbriel.edit", params);
    }
    function refresh() {
        query.cancel();
        error = "";
        if (group && !writer.active)
            query.start("settings.umbriel.records", {
                group: group
            });
    }

    onGroupChanged: {
        const cached = snapshots[group];
        data = cached && cached.version === UmbrielService.version ? cached : null;
        refresh();
    }
}
