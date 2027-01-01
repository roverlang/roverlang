-- Run in a fresh directory with input/note.txt and the grants in scripts/guide.py.
local request = rover.input()
local reply = http.request(request.origin .. "/status", {method="GET"})
assert(reply.status == 200 and json.decode(reply.body).ok)
local child = process.run(env.get("ROVER_EXE"), {args={"--version"}, timeout=5})
assert(child.exit_code == 0 and not child.timed_out)
local file = path.join({"input", "note.txt"})
assert(fs.read(file) == "ok" and #hash.sha256(file) == 64)
zip.create("input", "out.zip")
tar.create("input", "out.tar")
gzip.compress("out.tar", "out.tar.gz")
assert(csv.decode("a,b\n")[1][2] == "b")
assert(yaml.decode("a: 1").a == toml.decode("a=1").a)
assert(regex.is_match("^ok$", encoding.decode("6f6b", "hex")))
assert(time.parse("1970-01-01T00:00:00Z") == 0)
sqlite.transaction("demo.db", {
  {sql="CREATE TABLE jobs(id TEXT PRIMARY KEY)"},
  {sql="INSERT INTO jobs VALUES (?)", params={"A"}}
})
local rows = sqlite.query("demo.db", "SELECT id FROM jobs WHERE id=?", {"A"})
assert(#rows == 1 and rows[1].id == "A")
rover.result({os=system.os(), ids=json.array(), next=json.null})
