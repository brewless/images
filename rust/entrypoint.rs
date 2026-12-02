//! The entrypoint of `brewless-base:rust-bare`, an image without a shell. It does what
//! `entrypoint.sh` does in the Debian image, and nothing else:
//!
//!   web            serve HTTP (default)
//!   anything else  is passed to the application's own console, such as `migrate --force`
//!
//! The build puts the application's binary at /app/.brewless/app. The server listens where
//! serverless containers send traffic: every interface, on $PORT.

use std::env;
use std::os::unix::process::CommandExt;
use std::process::{Command, exit};

const APPLICATION: &str = "/app/.brewless/app";

fn main() {
    if let Err(error) = env::set_current_dir("/app") {
        eprintln!("brewless-entrypoint: cannot enter /app: {error}");
        exit(1);
    }

    let arguments: Vec<_> = env::args_os().skip(1).collect();
    let mut application = Command::new(APPLICATION);

    if env::var_os("SERVER_HOST").is_none_or(|host| host.is_empty()) {
        application.env("SERVER_HOST", "0.0.0.0");
    }

    let port = env::var_os("PORT").filter(|port| !port.is_empty());
    application.env("SERVER_PORT", port.unwrap_or_else(|| "8080".into()));

    if arguments.first().is_some_and(|first| first != "web") {
        application.args(&arguments);
    }

    // Only returns when the binary could not be started.
    let error = application.exec();
    eprintln!("brewless-entrypoint: cannot start {APPLICATION}: {error}");
    exit(127);
}
