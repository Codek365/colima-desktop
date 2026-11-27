import AppKit
import ColimaDesktopCore
import SwiftUI

struct EmbeddedTerminalView: View {
    let sessionKey: String
    let makeSession: () -> PTYSession
    let onPopOutExternal: (ExternalTerminalApp) -> Void

    @State private var session: PTYSession?

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                StatusDotView(state: (session?.isRunning == true) ? .running : .stopped, size: 7)
                Text(statusLabel)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)

                Spacer()

                Button {
                    restartSession()
                } label: {
                    Label("Reconnect", systemImage: "arrow.clockwise")
                }
                .controlSize(.small)

                Menu {
                    ForEach(TerminalLauncher.availableApps) { app in
                        Button("Open in \(app.rawValue)") {
                            onPopOutExternal(app)
                        }
                    }
                } label: {
                    Label("External Terminal", systemImage: "arrow.up.forward.app")
                }
                .controlSize(.small)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(Color(NSColor.windowBackgroundColor))

            Divider()

            if let err = session?.errorMessage {
                EmptyDetailPlaceholder(
                    systemImage: "terminal",
                    title: "Unable to open terminal",
                    subtitle: err
                )
            } else if let activeSession = session {
                PTYTextViewRepresentable(session: activeSession)
                    .background(OrbColor.terminalBg)
            } else {
                ProgressView("Connecting shell…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(OrbColor.terminalBg)
            }
        }
        .onAppear {
            startIfNeeded()
        }
        .onChange(of: sessionKey) { _, _ in
            restartSession()
        }
        .onDisappear {
            session?.stop()
            session = nil
        }
    }

    private var statusLabel: String {
        guard let session else { return "Disconnected" }
        if session.isRunning { return "Connected (Interactive PTY)" }
        if let code = session.exitCode { return "Exited (\(code))" }
        return "Disconnected"
    }

    private func startIfNeeded() {
        if session == nil {
            session = makeSession()
        }
    }

    private func restartSession() {
        session?.stop()
        session = makeSession()
    }
}

private struct PTYTextViewRepresentable: NSViewRepresentable {
    let session: PTYSession

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.drawsBackground = true
        scrollView.backgroundColor = NSColor(calibratedRed: 0.08, green: 0.09, blue: 0.11, alpha: 1.0)

        let textView = InteractiveTerminalTextView()
        textView.session = session
        textView.isEditable = false
        textView.isSelectable = true
        textView.drawsBackground = false
        textView.textContainerInset = NSSize(width: 10, height: 10)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        textView.textColor = NSColor(calibratedWhite: 0.91, alpha: 1.0)

        scrollView.documentView = textView
        context.coordinator.textView = textView

        DispatchQueue.main.async {
            textView.window?.makeFirstResponder(textView)
        }
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = context.coordinator.textView else { return }
        textView.session = session

        let content = session.attributedContent
        if textView.attributedString() != content {
            textView.textStorage?.setAttributedString(content)
            textView.scrollToEndOfDocument(nil)
        }

        let bounds = scrollView.contentView.bounds.size
        if bounds.width > 40 && bounds.height > 40 {
            let cols = UInt16(max(20, Int((bounds.width - 20) / 7.4)))
            let rows = UInt16(max(10, Int((bounds.height - 20) / 15.5)))
            session.resize(rows: rows, cols: cols)
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    final class Coordinator {
        weak var textView: InteractiveTerminalTextView?
    }
}

final class InteractiveTerminalTextView: NSTextView {
    weak var session: PTYSession?

    override var acceptsFirstResponder: Bool { true }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        super.mouseDown(with: event)
    }

    override func keyDown(with event: NSEvent) {
        guard let session, session.isRunning else {
            super.keyDown(with: event)
            return
        }

        if event.modifierFlags.contains(.command) {
            super.keyDown(with: event)
            return
        }

        if event.modifierFlags.contains(.control),
           let chars = event.charactersIgnoringModifiers?.lowercased(),
           let scalar = chars.unicodeScalars.first,
           scalar.value >= 97 && scalar.value <= 122 {
            let ctrlByte = UInt8(scalar.value - 96)
            session.sendBytes([ctrlByte])
            return
        }

        switch event.keyCode {
        case 36, 76: session.send("\r")          // Return / Enter
        case 51: session.sendBytes([0x7f])       // Backspace
        case 48: session.send("\t")              // Tab
        case 53: session.sendBytes([0x1b])       // Escape
        case 126: session.send("\u{1b}[A")       // Up
        case 125: session.send("\u{1b}[B")       // Down
        case 124: session.send("\u{1b}[C")       // Right
        case 123: session.send("\u{1b}[D")       // Left
        default:
            if let chars = event.characters, !chars.isEmpty {
                session.send(chars)
            }
        }
    }

    override func paste(_ sender: Any?) {
        if let session, session.isRunning,
           let pasted = NSPasteboard.general.string(forType: .string) {
            session.send(pasted)
        }
    }
}
