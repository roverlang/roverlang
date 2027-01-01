-- Store the returned digest separately. Restore only with a trusted digest
-- and a new destination, so an invalid archive cannot replace a live tree.
local input = rover.input()
local file = "vault/backup.zip"
if input.action == "backup" then
    zip.create("data", file)
    rover.result({sha256=hash.sha256(file)})
else
    assert(input.action == "restore" and type(input.sha256) == "string")
    local bytes = zip.extract(file, "vault/restored", input.sha256)
    rover.result({bytes=bytes, files=fs.glob("**/*", "vault/restored")})
end
