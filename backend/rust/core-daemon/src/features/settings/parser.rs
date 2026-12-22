use regex::Regex;
use serde_json::Value;

pub fn regex(pattern: &str) -> Regex {
    Regex::new(pattern).expect("settings regex must compile")
}

pub fn capture(source: &str, pattern: &str, group: usize) -> Option<String> {
    regex(pattern)
        .captures(source)
        .and_then(|captures| captures.get(group))
        .map(|value| value.as_str().to_string())
}

pub fn value_string(payload: &Value, name: &str, fallback: &str) -> String {
    match payload.get(name) {
        Some(Value::String(value)) => value.clone(),
        Some(Value::Bool(value)) => {
            if *value {
                "True".into()
            } else {
                "False".into()
            }
        }
        Some(Value::Number(value)) => value.to_string(),
        Some(Value::Null) | None => fallback.into(),
        Some(value) => value.to_string(),
    }
}

pub fn value_i64(payload: &Value, name: &str, fallback: i64) -> i64 {
    payload
        .get(name)
        .and_then(|value| match value {
            Value::Number(value) => value.as_i64().or_else(|| value.as_f64().map(|v| v as i64)),
            Value::String(value) => value.parse().ok(),
            _ => None,
        })
        .unwrap_or(fallback)
}

pub fn qml_string(source: &str, name: &str, fallback: &str) -> String {
    let pattern = regex(&format!(
        r#"property\s+string\s+{}\s*:\s*"((?:\\.|[^"])*)""#,
        regex::escape(name)
    ));
    let Some(captures) = pattern.captures(source) else {
        return fallback.into();
    };
    serde_json::from_str::<String>(&format!("\"{}\"", &captures[1]))
        .unwrap_or_else(|_| captures[1].to_string())
}

pub fn qml_int(source: &str, name: &str, fallback: i64) -> i64 {
    capture(
        source,
        &format!(r"property\s+int\s+{}\s*:\s*(\d+)", regex::escape(name)),
        1,
    )
    .and_then(|value| value.parse().ok())
    .unwrap_or(fallback)
}

pub fn qml_bool(source: &str, name: &str, fallback: bool) -> bool {
    capture(
        source,
        &format!(
            r"property\s+bool\s+{}\s*:\s*(true|false)",
            regex::escape(name)
        ),
        1,
    )
    .map(|value| value == "true")
    .unwrap_or(fallback)
}
