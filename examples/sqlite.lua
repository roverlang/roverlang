-- Run in a fresh directory with read and write grants for tasks.db.
-- Bind the name as data so quotes and Unicode reach SQLite unchanged.
local path = "tasks.db"
-- Permission checks happen before the runtime looks for an unrelated file.
local allowed, denied = pcall(sqlite.query, "other.db", "SELECT 1")
assert(not allowed and denied.code == "PERMISSION_DENIED")
local name = "Review O'Brien's build 雪"
local counts = sqlite.transaction(path, {
    {sql = "CREATE TABLE tasks(id INTEGER PRIMARY KEY, name TEXT UNIQUE, done INTEGER NOT NULL)"},
    {sql = "INSERT INTO tasks(name, done) VALUES (?, ?)", params = {name, false}}
})
assert(counts[1] == 0 and counts[2] == 1)

-- The duplicate violates UNIQUE. The preceding update must roll back too.
local ok, failure = pcall(sqlite.transaction, path, {
    {sql = "UPDATE tasks SET done = ? WHERE id = ?", params = {true, 1}},
    {sql = "INSERT INTO tasks(name, done) VALUES (?, ?)", params = {name, false}}
})
assert(not ok and failure.code == "DB_CONSTRAINT")
local rows = sqlite.query(path, "SELECT id, name, done FROM tasks ORDER BY id")
assert(#rows == 1 and rows[1].done == 0 and rows[1].name == name)
assert(sqlite.execute(path, "UPDATE tasks SET done = ? WHERE id = ?", {true, 1}) == 1)
print(json.encode(sqlite.query(path, "SELECT id, name, done FROM tasks WHERE id = ?", {1})))
