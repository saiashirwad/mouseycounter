# mouseycounter

Tiny macOS app that logs mouse actions and shows a simple counter + hourly graph.

## Run

```sh
swift run mouseycounter
```

Default log file:

```sh
~/mouse-touches.jsonl
```

New log lines include the foreground app and focused window title when macOS allows it:

```json
{"timestamp":"2026-04-26T...Z","type":"left_down","x":123,"y":456,"appName":"Safari","bundleId":"com.apple.Safari","windowTitle":"Example Page"}
```

The UI shows:

- today's mouse-touch count
- a simple hourly bar graph
- the latest app/window context

The app logs intentional pointer actions, not raw mouse frames: clicks, drag starts, and scroll sessions. Plain mouse movement, mouse-up events, repeated drag frames, and repeated scroll ticks are ignored.

## Permissions

macOS may require permissions for global monitoring and window titles:

System Settings → Privacy & Security → Accessibility / Input Monitoring → allow Terminal or the built binary.

If `windowTitle` is missing, Accessibility permission is usually the reason.

## Build release binary

```sh
swift build -c release
.build/release/mouseycounter
```
