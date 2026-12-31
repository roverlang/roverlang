//! Independent, finite child workloads. No shell, PATH, or host utilities needed.
use std::{
    env,
    fs::File,
    io::{self, Write},
    process, thread,
    time::Duration,
};

fn main() {
    let mut args = env::args().skip(1);
    match args.next().unwrap().as_str() {
        "echo" => {
            for arg in args {
                println!("{arg}");
            }
            assert!(env::var_os("ROVER_PARENT").is_none());
            assert_eq!(env::var("EXPLICIT").unwrap(), "a=b");
            assert_eq!(env::var("EMPTY").unwrap(), "");
            assert_eq!(io::stdin().read_line(&mut String::new()).unwrap(), 0);
            process::exit(7);
        }
        "ambient" => {
            // Execution grants trust the binary with OS access. Roverlang
            // file grants do not follow a child into its own filesystem API.
            assert!(env::var_os("ROVER_PARENT").is_none());
            println!("{}", std::fs::read_to_string("child-only.txt").unwrap());
        }
        "pressure" => {
            let count = args.next().unwrap().parse().unwrap();
            let writer = thread::spawn(move || io::stderr().write_all(&vec![b'e'; count]).unwrap());
            io::stdout().write_all(&vec![b'o'; 1048576]).unwrap();
            writer.join().unwrap();
        }
        "live" => {
            let mut out = io::stdout();
            out.write_all(b"ready\n\xe2").unwrap();
            out.flush().unwrap();
            // The caller can only acknowledge after receiving a live event.
            for _ in 0..500 {
                if std::path::Path::new("ack").exists() {
                    out.write_all(b"\x82\xac").unwrap();
                    eprintln!("done");
                    return;
                }
                thread::sleep(Duration::from_millis(10));
            }
            process::exit(8);
        }
        "invalid" => io::stdout().write_all(&[0xff]).unwrap(),
        "tree" => {
            let mut child = process::Command::new(env::current_exe().unwrap())
                .arg("leaf")
                .spawn()
                .unwrap();
            child.wait().unwrap();
        }
        "leaf" => {
            // The OS releases this lock on termination, even after a hard kill.
            let marker = File::create("leaf.lock").unwrap();
            marker.lock().unwrap();
            println!("locked");
            io::stdout().flush().unwrap();
            thread::sleep(Duration::from_secs(10));
        }
        _ => unreachable!(),
    }
}
