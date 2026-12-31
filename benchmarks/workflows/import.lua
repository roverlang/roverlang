-- Import a complete batch or leave the previous records intact.
local rows = csv.decode(fs.read("batch.csv"))
local statements = {}
for i = 2, #rows do
    table.insert(statements, {
        sql = "INSERT INTO jobs(id, label) VALUES (?, ?)",
        params = rows[i]
    })
end
rover.result(sqlite.transaction("jobs.db", statements))
