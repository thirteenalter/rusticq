.pragma library

// Pure projection presets; the Python helper validates and arms rollback.
function project(displays, mode, sourceName) {
    if (["extend", "duplicate", "only"].indexOf(mode) < 0) throw Error("Unknown projection mode");
    const source = displays.find(d => d.name === sourceName);
    if (!source) throw Error("Select a connected display first");
    let offset = 0;
    const order = [source].concat(displays.filter(d => d.name !== sourceName));
    const positions = {};
    for (const display of order) {
        positions[display.name] = offset;
        offset += Math.round((Number(display.transform || 0) % 2 ? display.height : display.width) / display.scale);
    }
    return displays.map(display => Object.assign({}, display, {
        enabled: mode !== "only" || display.name === sourceName,
        mirror: mode === "duplicate" && display.name !== sourceName ? sourceName : "",
        x: mode === "extend" ? positions[display.name] : 0,
        y: 0
    }));
}
