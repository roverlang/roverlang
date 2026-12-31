use mlua::{Lua, LuaOptions, StdLib, chunk::ChunkMode};
use std::{env, fs, path::Path, process::ExitCode};

const HELP: &str = "Roverlang — portable automation with embedded Lua

Usage:
  roverlang run <script.lua>    Execute trusted Lua source
  roverlang check <script.lua>  Compile without executing
  roverlang --version           Print the version
  roverlang --help              Show this help";

fn execute(path: &Path, run: bool) -> mlua::Result<()> {
    let source = fs::read(path)?;
    // Start with just the computation libraries. Host I/O will go through the registry.
    let libs = StdLib::TABLE | StdLib::STRING | StdLib::MATH | StdLib::UTF8 | StdLib::COROUTINE;
    let lua = Lua::new_with(libs, LuaOptions::default())?;
    for name in ["dofile", "loadfile", "load"] {
        lua.globals().set(name, mlua::Value::Nil)?;
    }
    let script = lua
        .load(source)
        .set_name(format!("@{}", path.display()))
        .set_mode(ChunkMode::Text)
        .into_function()?;
    if run {
        script.call::<()>(())?;
    }
    Ok(())
}

fn main() -> ExitCode {
    let args: Vec<_> = env::args_os().skip(1).collect();
    match args.as_slice() {
        [flag] if flag == "--version" || flag == "-V" => {
            println!("roverlang {}", env!("CARGO_PKG_VERSION"));
        }
        [flag] if flag == "--help" || flag == "-h" => println!("{HELP}"),
        [action, file] if action == "run" || action == "check" => {
            let path = Path::new(file);
            if let Err(error) = execute(path, action == "run") {
                eprintln!("{}: {error}", path.display());
                return ExitCode::FAILURE;
            }
        }
        _ => {
            eprintln!("{HELP}");
            return ExitCode::from(2);
        }
    }
    ExitCode::SUCCESS
}
