assert(_VERSION == "Lua 5.5")
for _, key in ipairs({
    "io", "os", "debug", "package", "require", "dofile", "load", "loadfile"
}) do
    assert(_G[key] == nil, key .. " should be unavailable")
end
