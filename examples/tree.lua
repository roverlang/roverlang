-- Work only in a unique directory. The caller grants deletion explicitly.
local scratch = fs.temp_dir(".")
local original = fs.temp_file(scratch)
fs.write(original, "hello", true)
fs.move(original, path.join({scratch, "sample.txt"}))

local files = fs.glob("**/*.txt", scratch)
assert(#files == 1 and files[1] == "sample.txt")
assert(fs.walk(scratch)[1] == files[1])
fs.remove(scratch, true)
print(json.encode(files))
