.pragma library

const lists = ["general.autostart"];
const rules = ["window_rule", "layer_rule", "workspace", "scratchpad", "input.device", "security_context_rule"];
const fixed = {events: ["lid_open", "lid_close"], drm: ["ignored_devices", "ignored_pci_addresses"], input: ["x11_input_allow"]};
const displayKeys = ["enabled", "focus_at_startup", "scale", "transform", "mode", "position", "vrr"];

function label(path) {
    return path.replace(/_/g, " ").split(".").map(word => word.charAt(0).toUpperCase() + word.slice(1)).join(" · ");
}

function keybindSections(rows) {
    if (!rows.some(row => row.section))
        return [];
    const sections = [];
    for (const [index, row] of rows.entries()) {
        const previous = rows[index - 1];
        if (!previous || row.section !== previous.section || row.source !== previous.source) {
            sections.push({
                title: row.section || qsTr("General"), source: row.source,
                first: index, last: index, after: row.key
            });
        } else {
            const current = sections[sections.length - 1];
            current.last = index;
            current.after = row.key;
        }
    }
    return sections;
}

function heading(group, row, index) {
    const value = row.value;
    if (lists.includes(group))
        return typeof value === "string" ? value : "";
    if (row.key)
        return row.app ? row.app + " · " + row.key : row.key;
    const match = value.match ?? {};
    return String(value.name || match.app_id || match.namespace || match.title || match.sandbox_engine || (value.index ? qsTr("Workspace %1").arg(value.index) : qsTr("Rule %1").arg(index + 1)));
}

function details(group, row) {
    const value = row.value;
    if (group === "environment" || lists.includes(group))
        return "";
    if (group === "keybinds" && typeof value === "object")
        return [value.action, value.release ? qsTr("Release: %1").arg(value.release) : "", value.submap ? "→ " + value.submap : ""].filter(Boolean).join(" · ");
    if (Array.isArray(value))
        return value.join(", ");
    if (typeof value !== "object")
        return String(value);
    return Object.keys(value).filter(key => key !== "name").map(key => {
        const item = value[key];
        return typeof item === "object" ? label(key) + ": " + Object.keys(item).join(", ") : label(key) + ": " + item;
    }).join(" · ");
}

function chord(name, modifier) {
    const split = name.indexOf(",") + 1;
    return name.slice(0, split) + name.slice(split).split("+").map(part => {
        let key = part.trim().toLowerCase();
        if (key === "mod") key = modifier.toLowerCase();
        if (key === "control") return "ctrl";
        return ["win", "logo"].includes(key) ? "super" : key;
    }).sort().join("+");
}

function fields(group, schema) {
    const prefix = group + (rules.includes(group) ? "[]." : ".<name>.");
    const options = {};
    for (const path of Object.keys(schema)) {
        if (path.startsWith(prefix) && !["map", "table"].includes(schema[path].type)) {
            const name = path.slice(prefix.length);
            if (group !== "output" || !displayKeys.includes(name))
                options[name] = schema[path];
        }
    }
    return options;
}

function get(value, path) {
    return path.split(".").reduce((node, key) => node?.[key], value);
}

function put(value, path, field) {
    const keys = path.split(".");
    const head = keys.shift();
    if (keys.length) {
        const child = value[head] || {};
        put(child, keys.join("."), field);
        if (Object.keys(child).length) value[head] = child;
        else delete value[head];
    } else if (field === undefined) delete value[head];
    else value[head] = field;
}

function initial(group) {
    return ({keybinds: ["action"], window_rule: ["match.app_id", "default_floating"], layer_rule: ["match.namespace", "blur"],
        workspace: ["name", "persistent"], scratchpad: ["name"], "input.device": ["name", "enabled"],
        security_context_rule: ["match.app_id", "allow_globals"], "animation.springs": ["damping", "stiffness"],
        "effects.preset": ["kind", "shader"], "effects.pool": ["kind", "choose"]})[group] ?? [];
}

function format(value) {
    if (Array.isArray(value))
        return value.some(item => String(item).includes(",") || String(item).trim() !== String(item)) ? JSON.stringify(value) : value.join(", ");
    return String(value ?? "");
}

function parse(spec, text, previous) {
    const type = spec.type;
    const trimmed = text.trim();
    if (type === "bool") return text === "true";
    if (type === "int_or_string" && typeof previous === "string" && previous === text) return text;
    if (["int_or_string", "int_or_string_array"].includes(type) && /^\d+$/.test(trimmed)) return Number(trimmed);
    if (type === "int_or_string_array" && spec.values?.includes(trimmed)) return trimmed;
    if (["int", "float"].includes(type)) {
        const number = Number(trimmed);
        if (!trimmed || !Number.isFinite(number) || (type === "int" && !Number.isInteger(number)) || number < spec.min || number > spec.max)
            throw new Error(qsTr("Expected %1 from %2 to %3").arg(type).arg(spec.min ?? "−∞").arg(spec.max ?? "∞"));
        return number;
    }
    if (type.endsWith("_array")) {
        if (type === "string_or_string_array" && !Array.isArray(previous) && !trimmed.startsWith('["')) return text;
        if (type === "enum_or_array" && !Array.isArray(previous) && spec.values?.includes(trimmed)) return trimmed;
        const values = trimmed.startsWith("[") ? JSON.parse(trimmed) : trimmed ? trimmed.split(",").map(part => part.trim()) : [];
        if (!Array.isArray(values)) throw new Error(qsTr("Enter a list"));
        if (type === "float_array" || type === "int_array")
            return values.map(part => parse({type: type.split("_")[0], min: spec.min, max: spec.max}, String(part)));
        return values.map(String);
    }
    return text;
}
