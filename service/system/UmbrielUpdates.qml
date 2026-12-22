import QtQuick

QtObject {
    id: root

    readonly property string base: {
        const version = revision.trim().replace(/-dirty$/, "");
        const hash = /(?:^|-g)([0-9a-f]{7,40})$/i.exec(version);
        if (hash)
            return hash[1];
        return /^v?\d+\.\d+\.\d+(?:-[\w.-]+)?$/.test(version) ? "v" + version.replace(/^v/, "") : "";
    }
    readonly property bool busy: request !== null
    property var commits: []
    readonly property string comparePath: repository + "/compare/" + base + "...main"
    property string error: ""
    readonly property string repository: "noctalia-dev/umbriel"
    property var request: null
    required property string revision
    property string summary: ""
    property Timer timeout: Timer {
        interval: 15000

        onTriggered: {
            root.reset();
            root.error = qsTr("GitHub did not respond in time. Try again.");
        }
    }

    function check() {
        if (busy)
            return;
        if (!base) {
            error = qsTr("This Umbriel build has no comparable commit or release tag.");
            return;
        }
        error = "";
        const xhr = new XMLHttpRequest();
        request = xhr;
        xhr.onreadystatechange = () => {
            if (root.request !== xhr || xhr.readyState !== XMLHttpRequest.DONE)
                return;
            root.request = null;
            root.readResponse(xhr.status, xhr.responseText);
        };
        xhr.open("GET", "https://api.github.com/repos/" + comparePath);
        xhr.setRequestHeader("Accept", "application/vnd.github+json");
        xhr.setRequestHeader("User-Agent", "SownteeShell");
        timeout.start();
        xhr.send();
    }
    function readResponse(status, body) {
        reset();
        if (status === 403 || status === 429) {
            error = qsTr("GitHub is limiting requests. Try again later.");
            return;
        }
        if (status === 404 || status === 422) {
            error = qsTr("GitHub could not compare this revision with Umbriel main.");
            return;
        }
        if (status !== 200) {
            error = qsTr("Could not reach GitHub. Check your connection and try again.");
            return;
        }
        try {
            const result = JSON.parse(body);
            const total = result.ahead_by;
            if (result.status === "identical" && total === 0) {
                summary = qsTr("Up to date with Umbriel main");
                return;
            }
            if (result.status === "behind" && total === 0) {
                summary = qsTr("The installed revision is ahead of Umbriel main.");
                return;
            }
            if (!["ahead", "diverged"].includes(result.status) || !Number.isInteger(total) || total < 1 || !result.commits.length)
                throw new Error();
            const entries = result.commits.map(entry => {
                if (!/^[0-9a-f]{40}$/i.test(entry.sha))
                    throw new Error();
                return {
                    sha: entry.sha,
                    title: entry.commit.message.split("\n", 1)[0].trim(),
                    author: entry.commit.author.name,
                    date: entry.commit.committer.date.slice(0, 10)
                };
            });
            commits = entries.reverse();
            summary = total > entries.length ? qsTr("Showing the latest %1 of %2 new commits on main").arg(entries.length).arg(total) : total === 1 ? qsTr("1 new commit on main") : qsTr("%1 new commits on main").arg(total);
            if (result.status === "diverged")
                summary += qsTr(" (histories have diverged)");
        } catch (exception) {
            error = qsTr("GitHub returned an invalid comparison. Try again.");
        }
    }
    function reset() {
        timeout.stop();
        const previous = request;
        request = null;
        previous?.abort();
        commits = [];
        summary = "";
        error = "";
    }

    onRevisionChanged: reset()
}
