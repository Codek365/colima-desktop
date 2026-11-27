import ColimaDesktopCore
import SwiftUI

struct OperationDrawerView: View {
    @Bindable var store: AppStore

    var body: some View {
        VStack(spacing: 0) {
            Divider()
            HStack(spacing: 8) {
                if store.isOperationRunning {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Image(systemName: store.lastOperationFailed ? "xmark.circle.fill" : "checkmark.circle.fill")
                        .foregroundStyle(store.lastOperationFailed ? .red : OrbColor.running)
                }
                Text(store.activeOperationTitle ?? "Operation")
                    .font(.system(size: 12, weight: .semibold))
                Spacer()

                if store.isOperationRunning {
                    Button("Cancel") {
                        store.cancelActiveOperation()
                    }
                    .controlSize(.small)
                } else {
                    Button("Hide") {
                        withAnimation(.easeInOut(duration: 0.16)) {
                            store.isOperationDrawerExpanded = false
                        }
                    }
                    .controlSize(.small)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(Color(NSColor.windowBackgroundColor))

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(Array(store.operationLogs.enumerated()), id: \.offset) { idx, line in
                            Text(line)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(lineColor(line))
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .id(idx)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                }
                .background(OrbColor.terminalBg)
                .frame(height: 150)
                .onChange(of: store.operationLogs.count) { _, newCount in
                    if newCount > 0 {
                        proxy.scrollTo(newCount - 1, anchor: .bottom)
                    }
                }
            }
        }
    }

    private func lineColor(_ line: String) -> Color {
        if line.hasPrefix("✕") { return Color(red: 0.98, green: 0.48, blue: 0.48) }
        if line.hasPrefix("✓") { return OrbColor.running }
        if line.hasPrefix("▶") { return OrbColor.accentBlue }
        return Color(white: 0.88)
    }
}
