import ColimaDesktopCore
import SwiftUI

struct MachineConfigSheet: View {
    @Bindable var store: AppStore
    @Environment(\.dismiss) private var dismiss

    @State private var config: ColimaMachineConfig

    init(store: AppStore, initialConfig: ColimaMachineConfig) {
        self.store = store
        _config = State(initialValue: initialConfig)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(config.isExisting ? "Configure Machine '\(config.name)'" : "Create New Colima Machine")
                .font(.title3.weight(.semibold))

            Form {
                if !config.isExisting {
                    TextField("Profile Name", text: $config.name, prompt: Text("e.g. dev"))
                }

                Stepper("CPU Cores: \(config.cpus)", value: $config.cpus, in: 1...max(16, ProcessInfo.processInfo.activeProcessorCount))

                HStack {
                    Text("Memory: \(String(format: "%.1f GiB", config.memoryGiB))")
                    Spacer()
                    Slider(value: $config.memoryGiB, in: 1...max(32, hostMemoryGiB), step: 0.5)
                        .frame(width: 200)
                }

                Stepper(
                    "Disk Size: \(config.diskGiB) GiB",
                    value: $config.diskGiB,
                    in: config.minDiskGiB...512,
                    step: 10
                )

                Toggle("Enable Kubernetes (k3s)", isOn: $config.kubernetes)

                if !config.isExisting {
                    Picker("Container Runtime", selection: $config.runtime) {
                        Text("docker").tag("docker")
                        Text("containerd").tag("containerd")
                    }

                    Picker("Architecture", selection: $config.arch) {
                        Text("x86_64").tag("x86_64")
                        Text("aarch64").tag("aarch64")
                    }

                    Picker("VM Driver", selection: $config.vmType) {
                        Text("macOS Virtualization (vz)").tag("vz")
                        Text("QEMU").tag("qemu")
                    }

                    Picker("Mount Type", selection: $config.mountType) {
                        Text("virtiofs").tag("virtiofs")
                        Text("sshfs").tag("sshfs")
                        Text("9p").tag("9p")
                    }

                    Toggle("Assign Reachable VM IP (--network-address)", isOn: $config.networkAddress)
                } else {
                    Text("Disk size can only grow after creation. Runtime, architecture, and VM driver are locked to the existing VM.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .formStyle(.grouped)

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                Button(config.isExisting ? "Apply & Start/Restart" : "Create & Start") {
                    store.applyMachineConfig(config, restartIfRunning: true)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .disabled(!config.isExisting && config.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 500)
    }

    private var hostMemoryGiB: Double {
        let total = Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824.0
        return max(8.0, (total * 0.75).rounded())
    }
}
