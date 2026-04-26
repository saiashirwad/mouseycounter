# AGENTS.md

## Environment

- This is a macOS Swift Package / SwiftUI app.
- Use `python3`, not `python`.

## Commands

Build debug:

```sh
swift build
```

Run locally:

```sh
swift run mouseycounter
```

Build release `.app` bundle:

```sh
./scripts/build-app.sh
```

Generated app output:

```sh
dist/MouseyCounter.app
```

## Notes

- `dist/` and `.build/` are generated and should not be committed.
- The app logs to `~/mouse-touches.jsonl`.
- macOS Accessibility/Input Monitoring permissions may be required.
- If window titles are missing, check Accessibility permission for the launched app.
