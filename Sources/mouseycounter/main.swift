import ApplicationServices
import Foundation

struct Config {
    var logPath: String = NSString(string: "~/mouse-touches.jsonl").expandingTildeInPath
    var includeMoves = true
}

func parseArgs() -> Config {
    var config = Config()
    var args = CommandLine.arguments.dropFirst().makeIterator()

    while let arg = args.next() {
        switch arg {
        case "--log":
            if let path = args.next() {
                config.logPath = NSString(string: path).expandingTildeInPath
            }
        case "--no-moves":
            config.includeMoves = false
        case "--help", "-h":
            print("""
            mouseycounter — log global mouse activity to JSONL

            Usage:
              mouseycounter [--log ~/mouse-touches.jsonl] [--no-moves]

            Notes:
              macOS may prompt you to grant Accessibility/Input Monitoring access.
              Default log: ~/mouse-touches.jsonl
            """)
            exit(0)
        default:
            fputs("Unknown argument: \(arg)\n", stderr)
            exit(2)
        }
    }

    return config
}

final class Logger {
    private let handle: FileHandle
    private let encoder = JSONEncoder()
    private let isoFormatter = ISO8601DateFormatter()

    init(path: String) throws {
        let url = URL(fileURLWithPath: path)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )

        if !FileManager.default.fileExists(atPath: path) {
            FileManager.default.createFile(atPath: path, contents: nil)
        }

        handle = try FileHandle(forWritingTo: url)
        try handle.seekToEnd()
    }

    deinit {
        try? handle.close()
    }

    func write(type: String, event: CGEvent) {
        let location = event.location
        let record: [String: Any] = [
            "timestamp": isoFormatter.string(from: Date()),
            "type": type,
            "x": Int(location.x.rounded()),
            "y": Int(location.y.rounded())
        ]

        guard
            let data = try? JSONSerialization.data(withJSONObject: record, options: [.sortedKeys]),
            let newline = "\n".data(using: .utf8)
        else { return }

        do {
            try handle.write(contentsOf: data)
            try handle.write(contentsOf: newline)
        } catch {
            fputs("Failed writing log: \(error)\n", stderr)
        }
    }
}

func eventName(_ type: CGEventType) -> String? {
    switch type {
    case .mouseMoved: return "move"
    case .leftMouseDown: return "left_down"
    case .leftMouseUp: return "left_up"
    case .rightMouseDown: return "right_down"
    case .rightMouseUp: return "right_up"
    case .otherMouseDown: return "other_down"
    case .otherMouseUp: return "other_up"
    case .leftMouseDragged: return "left_drag"
    case .rightMouseDragged: return "right_drag"
    case .otherMouseDragged: return "other_drag"
    case .scrollWheel: return "scroll"
    default: return nil
    }
}

let config = parseArgs()
let logger: Logger

do {
    logger = try Logger(path: config.logPath)
} catch {
    fputs("Could not open log at \(config.logPath): \(error)\n", stderr)
    exit(1)
}

let accessOptions = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
if !AXIsProcessTrustedWithOptions(accessOptions) {
    print("Please grant Accessibility permission, then restart mouseycounter.")
}

var mask = CGEventMask(0)
let types: [CGEventType] = [
    .leftMouseDown, .leftMouseUp,
    .rightMouseDown, .rightMouseUp,
    .otherMouseDown, .otherMouseUp,
    .leftMouseDragged, .rightMouseDragged, .otherMouseDragged,
    .scrollWheel
] + (config.includeMoves ? [.mouseMoved] : [])

for type in types {
    mask |= 1 << type.rawValue
}

let callback: CGEventTapCallBack = { _, eventType, event, userInfo in
    guard let userInfo else { return Unmanaged.passUnretained(event) }
    let logger = Unmanaged<Logger>.fromOpaque(userInfo).takeUnretainedValue()

    if let name = eventName(eventType) {
        logger.write(type: name, event: event)
    }

    return Unmanaged.passUnretained(event)
}

let loggerPointer = Unmanaged.passUnretained(logger).toOpaque()

guard let eventTap = CGEvent.tapCreate(
    tap: .cgSessionEventTap,
    place: .headInsertEventTap,
    options: .listenOnly,
    eventsOfInterest: mask,
    callback: callback,
    userInfo: loggerPointer
) else {
    fputs("Could not create event tap. Check Accessibility/Input Monitoring permissions.\n", stderr)
    exit(1)
}

let runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, eventTap, 0)
CFRunLoopAddSource(CFRunLoopGetCurrent(), runLoopSource, .commonModes)
CGEvent.tapEnable(tap: eventTap, enable: true)

print("Logging mouse activity to \(config.logPath)")
print("Press Ctrl+C to stop.")
CFRunLoopRun()
