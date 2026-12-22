use super::*;
use std::fs;

fn apply(text: &str, request: Value) -> Result<String> {
    let change: Change = serde_json::from_value(request)?;
    preferred(&change.group)?;
    let mut files = [Source {
        path: "include/test.toml".into(),
        doc: text.parse()?,
    }];
    let entries = rows(&files, Path::new("include"), &change.group)?;
    check_entry(&change, &entries, "Super", &Map::new())?;
    document::edit(
        &mut files[0].doc,
        &change.group,
        change.index.map(|index| &entries[index]),
        &change,
    )?;
    Ok(files[0].doc.to_string())
}

#[test]
fn keybind_sections_follow_headers_in_each_include() {
    let files = [
        Source {
            path: "include/keys.toml".into(),
            doc: "[keybinds]\nA = 'first' # note\n\n# Workspaces\nB = 'next'\n\n# C = 'disabled'\nD = 'last'\n# Stacking\n# E = 'off'\n\n# Scratchpad\nF = {action = 'show'}\n".parse().unwrap(),
        },
        Source {
            path: "include/more.toml".into(),
            doc: "[keybinds]\nG = 'more'\n[environment]\n# Unrelated\nTEST = 'ok'\n".parse().unwrap(),
        },
    ];
    let bindings = rows(&files, Path::new("include"), "keybinds").unwrap();
    let data = json!(bindings);
    assert_eq!(bindings.len(), 5);
    assert!(data[0]["section"].is_null());
    assert_eq!(data[1]["section"], "Workspaces");
    assert_eq!(data[2]["section"], "Workspaces");
    assert_eq!(data[3]["section"], "Scratchpad");
    assert!(data[4]["section"].is_null());
    let env = rows(&files, Path::new("include"), "environment").unwrap();
    assert!(json!(env)[0].get("section").is_none());
}

#[test]
fn explicit_sections_ignore_notes_and_disabled_commands() {
    let files = [Source {
        path: "keys.toml".into(),
        doc: "[keybinds]\n## Applications\nA = 'first'\n# An ordinary note\nB = 'next'\n# C = 'off'\n\n## Monitors\nD = 'last'\n".parse().unwrap(),
    }];
    let bindings = rows(&files, Path::new(""), "keybinds").unwrap();
    assert_eq!(bindings.len(), 3);
    assert_eq!(bindings[0].section.as_deref(), Some("Applications"));
    assert_eq!(bindings[1].section.as_deref(), Some("Applications"));
    assert_eq!(bindings[2].section.as_deref(), Some("Monitors"));
}

#[test]
fn new_keybind_section_round_trips_with_its_first_binding() {
    let change = json!({"group":"keybinds","newSection":"  Trình chiếu  ","entry":{"key":"Mod+F6","value":"spawn slides"}});
    for (original, marker, first) in [
        ("## Apps\nA = 'one' # note\n", "##", Some("Apps")),
        ("# Apps\nA = 'one'\n", "#", Some("Apps")),
        ("A = 'one'\n", "##", None),
    ] {
        let text = format!("[keybinds]\n{original}\n[environment]\nLANG = 'en'\n");
        let saved = apply(&text, change.clone()).unwrap();
        assert!(saved.starts_with(&format!("[keybinds]\n{original}\n{marker} Trình chiếu\n")));
        assert!(saved.ends_with("\n[environment]\nLANG = 'en'\n"));
        let files = [Source {
            path: "keys.toml".into(),
            doc: saved.parse().unwrap(),
        }];
        let bindings = rows(&files, Path::new(""), "keybinds").unwrap();
        assert_eq!(bindings.len(), 2);
        assert_eq!(bindings[0].section.as_deref(), first);
        assert_eq!(bindings[1].section.as_deref(), Some("Trình chiếu"));
        assert_eq!(bindings[1].entry.key, "Mod+F6");
    }
    let saved = apply("", change).unwrap();
    assert!(saved.contains("## Trình chiếu\n\"Mod+F6\" = \"spawn slides\""));
}

#[test]
fn new_keybind_section_rejects_ambiguous_or_unsafe_edits() {
    let text = "[keybinds]\n## Apps\nA = 'one'\n";
    let mut change = json!({"group":"keybinds","entry":{"key":"B","value":"two"}});
    for title in [
        "  ",
        "!!!",
        "apps",
        "App\nC = 'bad'",
        "App\rTest",
        "a=b",
        "#x",
        &"x".repeat(65),
    ] {
        change["newSection"] = json!(title);
        assert!(apply(text, change.clone()).is_err(), "{title:?}");
    }
    change["newSection"] = json!("Work");
    for extra in [
        json!({"after":"A"}),
        json!({"index":0}),
        json!({"group":"environment"}),
    ] {
        let mut invalid = change.clone();
        invalid
            .as_object_mut()
            .unwrap()
            .extend(extra.as_object().unwrap().clone());
        assert!(apply(text, invalid).is_err());
    }
    assert!(apply("keybinds = { A = 'one' }\n", change.clone()).is_err());
    assert!(apply("[keybinds]\nB = 'one'\n", change).is_err());
}

#[test]
fn keybind_edits_preserve_sections_and_order() {
    let text = "[keybinds]\nA = 'one'\n\n# Focus\nB = 'two' # keep\nC = 'three'\n\n# Monitor\nD = 'four'\n";
    let renamed = apply(
        text,
        json!({"group":"keybinds","index":1,"entry":{"key":"Mod+B","value":"two"}}),
    )
    .unwrap();
    assert_eq!(renamed, text.replace("B =", "\"Mod+B\" ="));
    let removed = apply(
        &renamed,
        json!({"group":"keybinds","index":1,"remove":true}),
    )
    .unwrap();
    assert!(removed.contains("# Focus\nC = 'three'"));
    let mut add =
        json!({"group":"keybinds","after":"C","entry":{"key":"Mod+E","value":"spawn nautilus"}});
    let added = apply(&removed, add.clone()).unwrap();
    assert!(added.contains("C = 'three'\n\"Mod+E\" = \"spawn nautilus\"\n\n# Monitor"));
    add["after"] = json!("missing");
    assert!(apply(text, add.clone()).is_err());
    add["index"] = json!(0);
    add["after"] = json!("C");
    assert!(apply(text, add).is_err());
}

#[test]
fn shortcuts_compare_aliases_order_and_context() {
    let original = "[keybinds]\n\"Mod+Ctrl+A\" = 'overview-open' # original\n";
    assert!(
        apply(
            original,
            json!({"group":"keybinds","entry":{"key":"Control+WIN+a","value":"overview-close"}})
        )
        .is_err()
    );
    let updated = apply(original, json!({"group":"keybinds","entry":{"key":"submap[move],Control+Win+A","value":{"release":"submap reset","repeat":false}}})).unwrap();
    assert!(updated.contains("# original"));
    let changed = apply(&updated, json!({"group":"keybinds","index":0,"entry":{"key":"Mod+Ctrl+A","value":{"action":"spawn true","repeat":false}}})).unwrap();
    assert!(changed.contains("# original"));
    let removed = apply(
        &changed,
        json!({"group":"keybinds","index":1,"remove":true}),
    )
    .unwrap();
    assert!(!removed.contains("submap[move]"));
    assert!(removed.contains("spawn true"));
}

#[test]
fn editing_one_rule_preserves_match_style_comments_and_neighbor() {
    let text = "[[window_rule]]\nmatch.app_id = '^a\\.b$' # match\nblur = true # blur\n[[window_rule]]\nopacity = 0.6\n";
    let next = apply(text, json!({"group":"window_rule","index":0,"entry":{"value":{"match":{"app_id":"^a\\.b$"},"blur":false}}})).unwrap();
    assert_eq!(next, text.replace("true", "false"));
    let moved = apply(
        &next,
        json!({"group":"window_rule","index":0,"destination":1}),
    )
    .unwrap();
    assert!(moved.find("opacity").unwrap() < moved.find("blur").unwrap());
    assert!(
        apply(
            &next,
            json!({"group":"window_rule","index":0,"destination":2})
        )
        .is_err()
    );
}

#[test]
fn display_options_cannot_bypass_preview_or_overwrite_other_keys() {
    let text = "[output.'test.panel']\nmode = '1920x1080'\nscale = 1.0\nhdr = 'auto'\n";
    let mut request = json!({"group":"output","index":0,"entry":{"key":"test.panel","value":{"mode":"1920x1080","scale":1,"hdr":"auto","min_workspaces":2}}});
    assert!(
        apply(text, request.clone())
            .unwrap()
            .contains("min_workspaces = 2")
    );
    request["entry"]["value"]["scale"] = json!(2);
    assert!(apply(text, request).is_err());
    assert!(apply(text, json!({"group":"output","index":0,"remove":true})).is_err());
    assert!(!blocked(
        "output",
        &json!({"overrides":{"output":{"test.panel":{"scale":2}}}})
    ));
    assert!(blocked(
        "output",
        &json!({"overrides":{"output":{"test.panel":{"hdr":"off"}}}})
    ));
}

#[test]
fn included_files_change_revision_and_cannot_escape_the_write_scope() {
    let dir = std::env::temp_dir().join(uuid::Uuid::new_v4().to_string());
    fs::create_dir_all(dir.join("local")).unwrap();
    let root = dir.join("local/config.toml");
    let child = dir.join("external.toml");
    fs::write(
        &root,
        "[include]\nfiles=['../external.toml']\n[include.optional]\nfiles=['missing.toml']\n",
    )
    .unwrap();
    fs::write(&child, "[environment]\nTEST='a'\n").unwrap();
    let (files, version) = load(&root).unwrap();
    let records = rows(&files, &dir.join("local"), "environment").unwrap();
    assert!(!records[0].writable);
    fs::write(&child, "[environment]\nTEST='b'\n").unwrap();
    assert_ne!(version, load(&root).unwrap().1);
    fs::write(&child, "[include]\nfiles=['local/config.toml']\n").unwrap();
    assert!(load(&root).is_err());
    fs::remove_dir_all(dir).unwrap();
}

#[test]
fn reject_unrelated_paths_and_ambiguous_mutations() {
    assert!(
        apply(
            "",
            json!({"group":"general","entry":{"key":"autostart","value":[]}})
        )
        .is_err()
    );
    assert!(
        apply(
            "",
            json!({"group":"input","entry":{"key":"keyboard","value":{}}})
        )
        .is_err()
    );
    assert!(apply("", json!({"group":"environment","path":"/tmp/other.toml","entry":{"key":"TEST","value":"a"}})).is_err());
    assert!(
        apply(
            "",
            json!({"group":"environment","remove":true,"entry":{"key":"TEST","value":"a"}})
        )
        .is_err()
    );
}
