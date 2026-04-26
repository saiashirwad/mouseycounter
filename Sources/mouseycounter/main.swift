@preconcurrency import ApplicationServices
@preconcurrency import AppKit
import Foundation
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
    }
}


struct MouseRecord: Codable, Identifiable, Sendable {
    let id = UUID()
    let timestamp: Date
    let type: String
    let x: Int
    let y: Int
    let appName: String?
    let bundleId: String?
    let windowTitle: String?

    enum CodingKeys: String, CodingKey {
        case timestamp, type, x, y, appName, bundleId, windowTitle
    }
}


final class StatsStore: ObservableObject {
    @Published var totalToday = 0
    @Published var byHour = Array(repeating: 0, count: 24)
    @Published var latestContext = "No mouse touches yet"

    private let calendar = Calendar.current

    func loadExisting(from path: String) {
        guard let text = try? String(contentsOfFile: path) else { return }
        for line in text.split(separator: "\n") {
            guard let data = line.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let ts = obj["timestamp"] as? String,
                  let date = ISO8601DateFormatter().date(from: ts)
            else { continue }
            add(date: date, app: obj["appName"] as? String, title: obj["windowTitle"] as? String)
        }
    }

    func add(record: MouseRecord) {
        add(date: record.timestamp, app: record.appName, title: record.windowTitle)
    }

    private func add(date: Date, app: String?, title: String?) {
        guard calendar.isDateInToday(date) else { return }
        totalToday += 1
        byHour[calendar.component(.hour, from: date)] += 1

        let appPart = humanReadableContextName(app) ?? "Unknown app"
        if let title = humanReadableContextName(title) {
            latestContext = "\(appPart) — \(title)"
        } else {
            latestContext = appPart
        }
    }
}

func humanReadableContextName(_ rawValue: String?) -> String? {
    guard let rawValue else { return nil }
    let trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return nil }

    let spaced = trimmed
        .replacingOccurrences(
            of: "(?<=[a-z0-9])(?=[A-Z])",
            with: " ",
            options: .regularExpression
        )
        .replacingOccurrences(of: "_", with: " ")
        .replacingOccurrences(of: "-", with: " ")

    return spaced
        .split(separator: " ")
        .map { word in
            if word.allSatisfy({ $0.isUppercase || $0.isNumber }) {
                return String(word)
            }
            return word.prefix(1).uppercased() + word.dropFirst()
        }
        .joined(separator: " ")
}

final class JSONLLogger {
    private let handle: FileHandle
    private let queue = DispatchQueue(label: "mouseycounter.logger")
    private let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }()

    init(path: String) throws {
        let url = URL(fileURLWithPath: path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if !FileManager.default.fileExists(atPath: path) {
            FileManager.default.createFile(atPath: path, contents: nil)
        }
        handle = try FileHandle(forWritingTo: url)
        try handle.seekToEnd()
    }

    deinit { try? handle.close() }

    func write(_ record: MouseRecord) {
        queue.async { [encoder, handle] in
            guard let data = try? encoder.encode(record), let newline = "\n".data(using: .utf8) else { return }
            try? handle.write(contentsOf: data)
            try? handle.write(contentsOf: newline)
        }
    }
}


final class MouseActionClassifier {
    private var lastScrollAt: Date?
    private var isDragging = false
    private let scrollSessionGap: TimeInterval = 0.75

    func actionName(for eventType: CGEventType, now: Date = Date()) -> String? {
        switch eventType {
        case .leftMouseDown:
            return "left_click"
        case .rightMouseDown:
            return "right_click"
        case .otherMouseDown:
            return "other_click"
        case .scrollWheel:
            defer { lastScrollAt = now }
            if let lastScrollAt, now.timeIntervalSince(lastScrollAt) < scrollSessionGap {
                return nil
            }
            return "scroll"
        case .leftMouseDragged, .rightMouseDragged, .otherMouseDragged:
            if isDragging { return nil }
            isDragging = true
            return "drag"
        case .leftMouseUp, .rightMouseUp, .otherMouseUp:
            isDragging = false
            return nil
        default:
            return nil
        }
    }
}

final class MouseMonitor {
    private let logger: JSONLLogger
    private let stats: StatsStore
    private let classifier = MouseActionClassifier()
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?

    init(logger: JSONLLogger, stats: StatsStore) {
        self.logger = logger
        self.stats = stats
    }

    func start(includeMoves: Bool = true) {
        if !AXIsProcessTrusted() {
            let accessOptions = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
            _ = AXIsProcessTrustedWithOptions(accessOptions)
        }

        var mask = CGEventMask(0)
        let eventTypes: [CGEventType] = [
            .leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp,
            .otherMouseDown, .otherMouseUp, .leftMouseDragged, .rightMouseDragged,
            .otherMouseDragged, .scrollWheel
        ]

        for type in eventTypes { mask |= 1 << type.rawValue }

        let callback: CGEventTapCallBack = { _, eventType, event, userInfo in
            guard let userInfo else { return Unmanaged.passUnretained(event) }
            let monitor = Unmanaged<MouseMonitor>.fromOpaque(userInfo).takeUnretainedValue()
            monitor.handle(eventType: eventType, event: event)
            return Unmanaged.passUnretained(event)
        }

        eventTap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .listenOnly,
            eventsOfInterest: mask,
            callback: callback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        )

        guard let eventTap else { return }
        runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, eventTap, 0)
        if let runLoopSource {
            CFRunLoopAddSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        }
        CGEvent.tapEnable(tap: eventTap, enable: true)
    }

    private func handle(eventType: CGEventType, event: CGEvent) {
        let now = Date()
        guard let actionName = classifier.actionName(for: eventType, now: now) else { return }
        let location = event.location
        let context = currentContext()
        let record = MouseRecord(
            timestamp: now,
            type: actionName,
            x: Int(location.x.rounded()),
            y: Int(location.y.rounded()),
            appName: context.appName,
            bundleId: context.bundleId,
            windowTitle: context.windowTitle
        )

        logger.write(record)
        Task {  [stats] in stats.add(record: record) }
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

func currentContext() -> (appName: String?, bundleId: String?, windowTitle: String?) {
    guard let app = NSWorkspace.shared.frontmostApplication else { return (nil, nil, nil) }
    var title: String?

    let appElement = AXUIElementCreateApplication(app.processIdentifier)
    var focusedWindow: CFTypeRef?
    if AXUIElementCopyAttributeValue(appElement, "AXFocusedWindow" as CFString, &focusedWindow) == .success,
       let focusedWindow {
        var windowTitle: CFTypeRef?
        if AXUIElementCopyAttributeValue(focusedWindow as! AXUIElement, "AXTitle" as CFString, &windowTitle) == .success {
            title = windowTitle as? String
        }
    }

    return (app.localizedName, app.bundleIdentifier, title)
}

struct ContentView: View {
    @ObservedObject var stats: StatsStore
    let logPath: String

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Mouse actions today")
                    .font(.headline)
                    .foregroundStyle(.secondary)
                Text("\(stats.totalToday)")
                    .font(.system(size: 64, weight: .semibold, design: .rounded))
            }

            HourGraph(values: stats.byHour)
                .frame(height: 120)

            VStack(alignment: .leading, spacing: 6) {
                Text("Latest context")
                    .font(.headline)
                    .foregroundStyle(.secondary)
                Text(stats.latestContext)
                    .lineLimit(2)
            }

            HStack(spacing: 10) {
                Button("Open Log") {
                    NSWorkspace.shared.open(URL(fileURLWithPath: logPath))
                }

                Button("Quit") {
                    NSApp.terminate(nil)
                }
                .keyboardShortcut("q")

                Spacer()
            }

            Text(logPath)
                .font(.caption)
                .foregroundStyle(.tertiary)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .padding(24)
        .frame(width: 420, height: 340, alignment: .topLeading)
    }
}

struct HourGraph: View {
    let values: [Int]
    private var maxValue: Int { max(values.max() ?? 1, 1) }

    var body: some View {
        HStack(alignment: .bottom, spacing: 7) {
            ForEach(0..<24, id: \.self) { hour in
                VStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(.blue.gradient)
                        .frame(height: max(3, CGFloat(values[hour]) / CGFloat(maxValue) * 92))
                    if hour % 4 == 0 {
                        Text("\(hour)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                            .frame(width: 18)
                    } else {
                        Text(" ").font(.caption2).frame(width: 18)
                    }
                }
            }
        }
    }
}

@main
struct MouseyCounterApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var stats: StatsStore
    private let logPath = NSString(string: "~/mouse-touches.jsonl").expandingTildeInPath
    private let monitor: MouseMonitor

    init() {
        let stats = StatsStore()
        _stats = StateObject(wrappedValue: stats)
        stats.loadExisting(from: logPath)

        let logger = try! JSONLLogger(path: logPath)
        monitor = MouseMonitor(logger: logger, stats: stats)
        monitor.start(includeMoves: false)
    }

    var body: some Scene {
        MenuBarExtra {
            ContentView(stats: stats, logPath: logPath)
        } label: {
            Label("\(stats.totalToday)", systemImage: "computermouse")
        }
        .menuBarExtraStyle(.window)
    }
}
