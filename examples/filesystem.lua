-- Read a fixture under the caller's read grant. Preserve the source file.
local text = fs.read("notes.txt")
fs.mkdirs("out")
fs.write(path.join({"out", "summary.txt"}), text:upper(), true)
