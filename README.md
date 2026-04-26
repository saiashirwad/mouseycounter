# mouseycounter

Tiny macOS background logger for mouse activity.

## Run

```sh
swift run mouseycounter
```

Default log file:

```sh
~/mouse-touches.jsonl
```

Each line is JSON:

```json
{"timestamp":"2026-04-26T...Z","type":"move","x":123,"y":456}
```

## Options

```sh
swift run mouseycounter --log ~/Desktop/mouse.jsonl
swift run mouseycounter --no-moves
```

`--no-moves` logs clicks, drags, and scrolls, but not plain mouse movement.

## Permissions

macOS may require Accessibility/Input Monitoring permission:

System Settings → Privacy & Security → Accessibility/Input Monitoring → allow Terminal or the built binary.

## Build release binary

```sh
swift build -c release
.build/release/mouseycounter
```
