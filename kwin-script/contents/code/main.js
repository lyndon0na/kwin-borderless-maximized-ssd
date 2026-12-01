// Hide the title bar of maximized windows, but only for windows whose title
// bar is drawn by KWin (server-side decoration).
//
// Windows that draw their own header bar (GTK/libadwaita, Electron apps,
// browsers, ...) are left untouched and are NOT marked as "no border", so the
// panel window buttons can tell the two cases apart.
//
// Replaces the built-in "Borderless maximized windows" option, which must be
// turned OFF for this to work.

var managed = []; // internalIds of windows we removed the title bar from

function isFullyMaximized(window) {
    return window.maximizeMode === 3; // MaximizeFull
}

function hasServerDecoration(window) {
    // A server-side title bar/border makes the frame larger than the client area.
    return Math.round(window.frameGeometry.height - window.clientGeometry.height) > 2
        || Math.round(window.frameGeometry.width - window.clientGeometry.width) > 2;
}

function updateWindow(window) {
    var id = window.internalId;
    var index = managed.indexOf(id);

    if (!isFullyMaximized(window)) {
        // Restored / tiled: give the title bar back, but only if we took it.
        if (index >= 0) {
            managed.splice(index, 1);
            if (window.noBorder) {
                window.noBorder = false;
            }
        }
        return;
    }

    // Already borderless (by us or by the user) - nothing to do.
    if (index >= 0 || window.noBorder) {
        return;
    }

    // Client-side decorations: its own header bar is its title bar, leave it.
    if (!hasServerDecoration(window)) {
        return;
    }

    managed.push(id);
    window.noBorder = true;
}

function watchWindow(window) {
    updateWindow(window);
    window.maximizedChanged.connect(function () {
        updateWindow(window);
    });
    // Also re-check on geometry changes: covers windows that are already
    // maximized when the script starts, or decorations that are recreated.
    window.frameGeometryChanged.connect(function () {
        updateWindow(window);
    });
}

workspace.windowAdded.connect(watchWindow);
workspace.windowRemoved.connect(function (window) {
    var index = managed.indexOf(window.internalId);
    if (index >= 0) {
        managed.splice(index, 1);
    }
});

var windows = workspace.windowList();
for (var i = 0; i < windows.length; ++i) {
    watchWindow(windows[i]);
}
