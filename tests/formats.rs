//! Independent fixtures complement the three-adapter catalog checks. Direct
//! registry calls can exercise NUL bytes and limits beyond native argv sizes.
use roverlang::{Context, Result, registry};
use serde_json::{Value, json};

fn call(name: &str, input: Value) -> Result<Value> {
    let op = registry().into_iter().find(|op| op.name == name).unwrap();
    op.invoke(&Context::new()?, input)
}
fn rejects(name: &str, input: Value, code: &str) {
    let error = call(name, input).unwrap_err();
    assert_eq!(error.operation, name);
    assert_eq!(error.code, code, "{error}");
}

#[test]
fn quoted_csv_preserves_records() {
    let rows = json!([
        ["name", "note", "id"],
        ["雪,山", "a\r\n\"b\"", "001"],
        ["", "", ""]
    ]);
    let csv = "name,note,id\r\n\"雪,山\",\"a\r\n\"\"b\"\"\",001\r\n,,";
    assert_eq!(call("csv.decode", json!({"text":csv})).unwrap(), rows);
    for value in [rows, json!([]), json!([[""]]), json!([["\0", "雪", "\n"]])] {
        let text = call("csv.encode", json!({"rows":value})).unwrap();
        assert_eq!(call("csv.decode", json!({"text":text})).unwrap(), value);
    }
    for text in ["\"open", "a\"b", "\"a\"b", "a\rb", "a,b\nc"] {
        rejects("csv.decode", json!({"text":text}), "INVALID_CSV");
    }
    rejects("csv.encode", json!({"rows":[[]]}), "INVALID_CSV");
    rejects("csv.encode", json!({"rows":[[1]]}), "INVALID_ARGUMENT");
    rejects(
        "csv.decode",
        json!({"text":",".repeat(100_000)}),
        "LIMIT_EXCEEDED",
    );
}

#[test]
fn document_round_trips() {
    let shared = json!({"name":"雪\nλ","a":{"number":i64::MAX,"f":1.25,"ok":true,"empty":[],"nested":{}},"items":[{"x":1},{"x":2}]});
    for fmt in ["yaml", "toml"] {
        let encoded = call(&format!("{fmt}.encode"), json!({"value":shared})).unwrap();
        assert_eq!(
            call(&format!("{fmt}.decode"), json!({"text":encoded})).unwrap(),
            shared
        );
    }
    for value in [
        json!({"1":"true","true":"null","a":[null,false,[],{}]}),
        json!(null),
        json!(""),
        json!(i64::MIN),
    ] {
        let text = call("yaml.encode", json!({"value":value})).unwrap();
        assert_eq!(call("yaml.decode", json!({"text":text})).unwrap(), value);
    }
    assert_eq!(
        call(
            "yaml.decode",
            json!({"text":"names:\n  - 雪\n  - '001'\ntext: |\n  ok\n"})
        )
        .unwrap(),
        json!({"names":["雪","001"],"text":"ok\n"})
    );
    assert_eq!(
        call(
            "toml.decode",
            json!({"text":"[[items]]\nname='雪'\n[[items]]\nname='x'"})
        )
        .unwrap(),
        json!({"items":[{"name":"雪"},{"name":"x"}]})
    );
}

#[test]
fn documents_refuse_loss() {
    for text in ["a: [", "a: 1\na: 2", "---\na\n---\nb", "a: foo\0bar"] {
        rejects("yaml.decode", json!({"text":text}), "INVALID_YAML");
    }
    for text in [
        "1: x",
        "a: &a [1]\nb: *a",
        "x: !!str 1",
        "x: .nan",
        "x: .Inf",
        "x: 9223372036854775808",
        "x: 1e9999",
    ] {
        rejects("yaml.decode", json!({"text":text}), "UNREPRESENTABLE");
    }
    rejects(
        "yaml.decode",
        json!({"text":format!("{}0{}","[".repeat(65),"]".repeat(65))}),
        "LIMIT_EXCEEDED",
    );
    for text in ["x = ", "x=1\nx=2", "x = 9223372036854775808"] {
        rejects("toml.decode", json!({"text":text}), "INVALID_TOML");
    }
    for text in ["x=inf", "x=nan", "x=2000-01-01", "x=12:01:02"] {
        rejects("toml.decode", json!({"text":text}), "UNREPRESENTABLE");
    }
    for value in [
        json!([]),
        json!(null),
        json!({"a":{"x":null}}),
        json!({"x":[1,null]}),
    ] {
        rejects("toml.encode", json!({"value":value}), "UNREPRESENTABLE");
    }
}

#[test]
fn encodings_preserve_utf8_and_reject_bad_bytes() {
    for format in ["base64", "hex"] {
        for text in ["", "a", "\0雪🚀\r\n"] {
            let encoded = call("encoding.encode", json!({"format":format,"text":text})).unwrap();
            assert_eq!(
                call("encoding.decode", json!({"format":format,"text":encoded})).unwrap(),
                text
            );
        }
    }
    for (format, text) in [
        ("hex", "f"),
        ("hex", "z1"),
        ("base64", "AB=="),
        ("base64", "YQ"),
    ] {
        rejects(
            "encoding.decode",
            json!({"format":format,"text":text}),
            "INVALID_ENCODING",
        );
    }
    rejects(
        "encoding.decode",
        json!({"format":"hex","text":"FF"}),
        "INVALID_UTF8",
    );
    rejects(
        "encoding.encode",
        json!({"format":"hex","text":"x".repeat(4194305)}),
        "LIMIT_EXCEEDED",
    );
}

#[test]
fn regex_unicode_empty_matches_and_growth() {
    assert_eq!(
        call(
            "regex.find_all",
            json!({"pattern":r"\p{L}+","text":"雪 λ3"})
        )
        .unwrap(),
        json!(["雪", "λ"])
    );
    assert_eq!(
        call("regex.find_all", json!({"pattern":"z","text":"abc"})).unwrap(),
        json!([])
    );
    assert_eq!(
        call(
            "regex.replace",
            json!({"pattern":"","text":"雪","replacement":"."})
        )
        .unwrap(),
        ".雪."
    );
    rejects(
        "regex.is_match",
        json!({"pattern":"(","text":"x"}),
        "INVALID_REGEX",
    );
    rejects(
        "regex.find_all",
        json!({"pattern":"x".repeat(4097),"text":""}),
        "LIMIT_EXCEEDED",
    );
    rejects(
        "regex.replace",
        json!({"pattern":"a","text":"a".repeat(4096),"replacement":"z".repeat(2049)}),
        "LIMIT_EXCEEDED",
    );
}

#[test]
fn time_preserves_signed_milliseconds() {
    for ms in [
        -62167219200000_i64,
        -1001,
        -1,
        0,
        1,
        123,
        951782400000,
        253402300799999,
    ] {
        let stamp = call("time.format", json!({"milliseconds":ms})).unwrap();
        assert_eq!(call("time.parse", json!({"text":stamp})).unwrap(), ms);
    }
    assert_eq!(
        call("time.parse", json!({"text":"2000-02-29T02:00:00+02:00"})).unwrap(),
        951782400000_i64
    );
    for text in [
        "2025-02-29T00:00:00Z",
        "2000-01-01x00:00:00Z",
        "2000-01-01",
        "2000-01-01T00:00:00.1234Z",
        "2016-12-31T23:59:60Z",
        "2000-01-01T00:00:00",
    ] {
        rejects("time.parse", json!({"text":text}), "INVALID_TIME");
    }
    rejects(
        "time.format",
        json!({"milliseconds":i64::MAX}),
        "INVALID_TIME",
    );
}
