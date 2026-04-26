# mouseycounter

Tiny macOS menu bar app that logs mouse actions and shows a simple counter + hourly graph.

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

The menu bar popover shows:

- today's mouse-action count
- a simple hourly bar graph
- the latest app/window context

The app logs intentional pointer actions, not raw mouse frames: clicks, drag starts, and scroll sessions. Plain mouse movement, mouse-up events, repeated drag frames, and repeated scroll ticks are ignored.

## Permissions

macOS may require permissions for global monitoring and window titles:

System Settings → Privacy & Security → Accessibility / Input Monitoring → allow Terminal or the built binary.

If `windowTitle` is missing, Accessibility permission is usually the reason. The UI will still show a cleaned-up app name as a fallback.

## Build release binary

```sh
swift build -c release
.build/release/mouseycounter
```

## Build an app bundle

```sh
./scripts/build-app.sh
```

This creates:

```sh
dist/MouseyCounter.app
```

You can drag that app into `/Applications`. It runs as a menu bar app without a Dock icon.

## Rebuild and install to Applications

```sh
./scripts/install-app.sh
```

This rebuilds the app bundle and updates `/Applications/MouseyCounter.app` in place.

### Avoiding repeated permission prompts

macOS privacy permissions are tied to the app's code identity. The default scripts use ad-hoc signing, which is simple but may cause Accessibility/Input Monitoring prompts after reinstalling.

For more stable permissions, the scripts default to signing with a consistent local certificate named `MouseyCounter Local`.

If you do not have that certificate yet, either create a self-signed "Code Signing" certificate in Keychain Access named `MouseyCounter Local`, or run:

```sh
./scripts/create-local-signing-cert.sh
```

Then install normally:

```sh
./scripts/install-app.sh
```

To force ad-hoc signing instead:

```sh
SIGN_IDENTITY=- ./scripts/install-app.sh
```
