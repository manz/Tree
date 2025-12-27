# Tree

A minimal WebKit-based browser for macOS with Ghostery ad blocking.

## Requirements

- macOS 15.4+ (Sequoia)
- Xcode 16+
- Node.js 18+ (for building the Ghostery extension)

## Building

### 1. Clone the repository

```bash
git clone --recursive https://github.com/your-repo/Tree.git
cd Tree
```

If you already cloned without `--recursive`, initialize the submodule:

```bash
git submodule update --init --recursive
```

### 2. Build the Ghostery extension

```bash
make extensions
```

This builds the Ghostery browser extension for Safari/WebKit and copies the output to `GhosteryExtension/`.

### 3. Build and run Tree

Open `Tree.xcodeproj` in Xcode and build (Cmd+R).

Alternatively, build from the command line:

```bash
xcodebuild -project Tree.xcodeproj -scheme Tree -configuration Debug build
```

## Project Structure

```
Tree/
├── Tree/                    # Main app source
│   ├── Views/               # SwiftUI views
│   ├── WebKit/              # WebView management, extension integration
│   ├── State/               # App state management
│   └── Models/              # SwiftData models
├── Dependencies/
│   └── Ghostery/            # Ghostery extension (git submodule)
├── GhosteryExtension/       # Built extension (generated, gitignored)
└── Makefile                 # Build automation
```

## Development

### Rebuilding the extension

After making changes to the Ghostery extension or pulling updates:

```bash
make extensions
```

### Cleaning build artifacts

```bash
make clean
```

This removes the built extension and cleans Ghostery's node_modules/dist.

## License

See LICENSE file.
