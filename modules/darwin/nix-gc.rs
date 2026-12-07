use std::process::{Command, exit};

const NIX: &str = "/nix/var/nix/profiles/default/bin/nix";

fn run(args: &[&str]) {
    match Command::new(NIX).args(args).status() {
        Ok(status) if status.success() => {}
        Ok(status) => {
            eprintln!("nix {}: {status}", args.join(" "));
            exit(status.code().unwrap_or(1));
        }
        Err(err) => {
            eprintln!("{NIX}: {err}");
            exit(127);
        }
    }
}

fn main() {
    run(&[
        "profile",
        "wipe-history",
        "--profile",
        "/nix/var/nix/profiles/system",
        "--older-than",
        "30d",
    ]);
    run(&["store", "gc"]);
}
