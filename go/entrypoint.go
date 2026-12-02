// The entrypoint of brewless-base:go, an image without a shell (BL-448). It does what
// rust/entrypoint.sh does in the Debian image of Laravel for Rust, and nothing else:
//
//	web            serve HTTP (default)
//	anything else  is passed to the application's own console, such as `migrate --force`
//
// The build puts the application's binary at /app/.brewless/app. Laravel for Go listens on
// SERVER_HOST and SERVER_PORT, as Laravel for Rust does: here every interface, on $PORT, where
// serverless containers send traffic. The binary takes the place of this process, so it gets the
// signals and its exit code is the container's.
package main

import (
	"fmt"
	"os"
	"syscall"
)

const application = "/app/.brewless/app"

func main() {
	if err := os.Chdir("/app"); err != nil {
		fmt.Fprintf(os.Stderr, "brewless-entrypoint: cannot enter /app: %v\n", err)
		os.Exit(1)
	}

	if os.Getenv("SERVER_HOST") == "" {
		os.Setenv("SERVER_HOST", "0.0.0.0")
	}

	port := os.Getenv("PORT")
	if port == "" {
		port = "8080"
	}
	os.Setenv("SERVER_PORT", port)

	arguments := []string{application}
	if len(os.Args) > 1 && os.Args[1] != "web" {
		arguments = append(arguments, os.Args[1:]...)
	}

	// Only returns when the binary could not be started.
	err := syscall.Exec(application, arguments, os.Environ())
	fmt.Fprintf(os.Stderr, "brewless-entrypoint: cannot start %s: %v\n", application, err)
	os.Exit(127)
}
