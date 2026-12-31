-- Stage a small release inventory. Sorting is part of fs.list's contract.
local artifacts = json.array()
for _, name in ipairs(fs.list("src")) do
    local info = fs.stat(path.join({"src", name}))
    if info.kind == "file" then
        artifacts[#artifacts + 1] = {name = name, bytes = info.size}
    end
end

fs.mkdirs("out")
json.write(path.join({"out", "report.json"}), {
    os = system.os(),
    arch = system.arch(),
    files = artifacts
}, true)
