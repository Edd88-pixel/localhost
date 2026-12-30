# Localhost

Localhost is a native macOS app for managing development projects and the processes that serve them. Find a checkout, see its current branch, launch a development command and open the listening port in a browser.

The interface is in French. The app uses SwiftUI and AppKit and has no third-party Swift package dependencies.

## Build and run

You need macOS 15 or later and a Swift 6.0 or newer toolchain with the macOS SDK.

```sh
git clone https://github.com/Edd88-pixel/localhost.git
cd localhost
swift test
bash build.sh
```

The last line prints the path to a locally signed app under `.build`. Open that path in Finder or run `open` with the printed path. To install directly in Applications, run `bash build.sh --install`. This can replace an existing Localhost installation with the same bundle identifier.

## Try a project

1. Open Localhost. It scans immediate subfolders of `~/Downloads/Projets`. Use **⌘O** to add a project from another directory.
2. Pick a repository. For a Node project, Localhost checks the package manager declaration and lockfiles before offering supported scripts such as `dev`, `start`, `serve` and `preview`.
3. Review the command before running it. Inspect its output and open the local address when the server starts listening.
4. Use **⌘K** for the command palette, **⌘R** to refresh, or the menu bar to return to an active service.

Install the project's own dependencies and make sure its tools are available to the app. A package manager that is available only in an interactive shell may be missing when you open Localhost from Finder.

## What you can inspect

| View | What it shows |
| --- | --- |
| Projects | Local checkouts, detected stacks, Git branches and launch commands |
| Services | Running sessions and their output |
| Ports | Local listeners and their processes |
| Git | Local branches and commit history |
| Docker | Containers grouped by project when a compatible local engine is available |

## Local access

Only run commands from projects you trust. Scripts run with your macOS account's permissions. Stopping a process can interrupt other work. Moving a project to the Trash affects its directory on disk. Check the selected path before confirming.

## Development

The package contains the [application](Sources/Localhost) and [tests](Tests/LocalhostTests). The tests exercise project detection, local Git repositories, server processes, port handling and session recovery. Run `swift test` on macOS.

## License

[MIT](LICENSE) © 2026 Eddy Marc
