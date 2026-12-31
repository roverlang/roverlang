const task = Deno.env.get("BENCH_TASK");
if (task === "read" || task === "missing") {
  await Deno.writeFile("out", await Deno.readFile("input/hello world.txt"));
} else if (task === "json") {
  const value = JSON.parse(await Deno.readTextFile("input/config.json"));
  value.build = 7;
  await Deno.writeTextFile("out", JSON.stringify(value));
} else if (task === "inventory") {
  const names = [];
  for await (const entry of Deno.readDir("input")) names.push(entry.name);
  await Deno.writeTextFile("out", names.sort().join("\n") + "\n");
} else if (task === "child") {
  const child = await new Deno.Command(Deno.env.get("BENCH_PY")!, {
    args: ["-I", "-S", "input/child.py", "two words", "$(literal)"],
  }).output();
  await Deno.writeTextFile("out", child.code + ":" + new TextDecoder().decode(child.stderr));
}
