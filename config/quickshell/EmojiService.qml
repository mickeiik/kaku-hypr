pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Emoji for the picker (Super+; — the "." key on AZERTY). emoji.tsv, next to
// this file, has one "emoji<TAB>Unicode name<TAB>keywords" line per emoji
// (Unicode 18.0); the names are only used for searching, the picker shows the
// emoji alone.
Singleton {
    id: root

    property var items: [] // [{ emoji, name, keywords, search }]

    // Emoji whose name or group contains every word of the query, the ones whose
    // name starts with it first ("heart" puts "Heart..." before "Red heart")
    function find(text) {
        const query = (text || "").trim().toLowerCase();
        if (query === "")
            return items;
        const words = query.split(/\s+/);
        return items
            .filter(e => words.every(w => e.search.includes(w)))
            .sort((a, b) => Number(b.search.startsWith(query)) - Number(a.search.startsWith(query)));
    }

    // Types the emoji where the cursor is (wtype) and copies it (wl-copy)
    function insert(emoji) {
        // 0.3s: let the picker close first, so the emoji goes to the window that
        // was focused before it opened (same delay as the launcher's screenshot menu)
        Quickshell.execDetached(["sh", "-c",
            'printf %s "$1" | wl-copy; sleep 0.3; exec wtype -- "$1"', "emoji", emoji]);
    }

    FileView {
        path: Quickshell.shellPath("emoji.tsv")
        printErrors: false
        onLoaded: {
            root.items = text().split("\n")
                .filter(line => line !== "" && !line.startsWith("#"))
                .map(line => {
                    const fields = line.split("\t");
                    const name = fields[1];
                    const keywords = fields[2] ?? "";
                    return { emoji: fields[0], name: name, keywords: keywords,
                             search: (name + " " + keywords).toLowerCase() };
                });
        }
    }
}
