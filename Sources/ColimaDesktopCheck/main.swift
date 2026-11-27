import ColimaDesktopCore
import Foundation

struct CheckRunner {
    var passed = 0
    var failed = 0

    mutating func assert(_ condition: @autoclosure () -> Bool, _ message: String) {
        if condition() {
            passed += 1
        } else {
            failed += 1
            fputs("FAIL: \(message)\n", stderr)
        }
    }

    mutating func assertEqual<T: Equatable>(_ actual: T, _ expected: T, _ message: String) {
        if actual == expected {
            passed += 1
        } else {
            failed += 1
            fputs("FAIL: \(message) — expected '\(expected)', got '\(actual)'\n", stderr)
        }
    }
}

func runUnitChecks() -> CheckRunner {
    var r = CheckRunner()

    // 1. NDJSONDecoder
    struct SampleRow: Decodable, Equatable { let id: Int; let name: String }
    do {
        let empty = try NDJSONDecoder.decodeLines(SampleRow.self, from: "   \n ")
        r.assertEqual(empty, [], "NDJSON empty input")

        let ndjson = "{\"id\":1,\"name\":\"a\"}\n{\"id\":2,\"name\":\"b\"}\n"
        let multi = try NDJSONDecoder.decodeLines(SampleRow.self, from: ndjson)
        r.assertEqual(multi, [SampleRow(id: 1, name: "a"), SampleRow(id: 2, name: "b")], "NDJSON multiline")

        let arr = try NDJSONDecoder.decodeLines(SampleRow.self, from: "[{\"id\":3,\"name\":\"c\"}]")
        r.assertEqual(arr, [SampleRow(id: 3, name: "c")], "NDJSON array fallback")
    } catch {
        r.assert(false, "NDJSONDecoder threw unexpected error: \(error)")
    }

    // 2. DockerLabelParser (comma inside depends_on!)
    let rawLabels = "com.docker.compose.depends_on=relay:service_started:false,core:service_started:false,web:service_started:false,com.docker.compose.project=fim4free-local,com.docker.compose.service=gateway,maintainer=NGINX Maintainers <docker@nginx.com>"
    let labels = DockerLabelParser.parse(rawLabels)
    r.assertEqual(labels["com.docker.compose.project"], "fim4free-local", "Label project parsed")
    r.assertEqual(labels["com.docker.compose.service"], "gateway", "Label service parsed")
    r.assertEqual(
        labels["com.docker.compose.depends_on"],
        "relay:service_started:false,core:service_started:false,web:service_started:false",
        "Label depends_on preserves internal commas"
    )
    r.assertEqual(labels["maintainer"], "NGINX Maintainers <docker@nginx.com>", "Label maintainer parsed")

    // 3. PortMappingParser (dual-stack deduplication + HTTP detection)
    let ports = PortMappingParser.parse("0.0.0.0:5433->5432/tcp, [::]:5433->5432/tcp, 127.0.0.1:3100->3000/tcp, 33060/tcp")
    r.assertEqual(ports.count, 3, "Dual-stack port deduplicated to 3 entries")
    r.assertEqual(ports.first?.hostPort, 3100, "Sorted published ports first (3100)")
    r.assertEqual(ports.first?.isLikelyHTTP, true, "Port 3100->3000 detected as HTTP")
    if ports.count >= 2 {
        r.assertEqual(ports[1].hostPort, 5433, "Postgres 5433->5432 preserved once")
        r.assertEqual(ports[1].isLikelyHTTP, false, "Postgres port 5432 excluded from HTTP")
    }

    // 4. Colima JSON Models
    let listJSON = """
    {"name":"default","status":"Running","arch":"x86_64","cpus":2,"memory":4294967296,"disk":21474836480,"runtime":"docker"}
    """
    let statusJSON = """
    {"display_name":"colima","driver":"macOS Virtualization.Framework","arch":"x86_64","runtime":"docker","mount_type":"virtiofs","docker_socket":"unix:///Users/andy/.colima/default/docker.sock","containerd_socket":"unix:///Users/andy/.colima/default/containerd.sock","kubernetes":false,"cpu":2,"memory":4294967296,"disk":21474836480}
    """
    do {
        let profiles = try NDJSONDecoder.decodeLines(ColimaProfile.self, from: listJSON)
        r.assertEqual(profiles.count, 1, "ColimaProfile decoded")
        r.assertEqual(profiles.first?.isRunning, true, "ColimaProfile isRunning")
        r.assertEqual(profiles.first?.cpus, 2, "ColimaProfile cpus")

        let status = try JSONDecoder().decode(ColimaStatusDetail.self, from: Data(statusJSON.utf8))
        r.assertEqual(status.mountType, "virtiofs", "ColimaStatusDetail mountType")
        r.assertEqual(status.cpu, 2, "ColimaStatusDetail cpu")
    } catch {
        r.assert(false, "Colima model decode error: \(error)")
    }

    // 5. ColimaMachineConfig start arguments
    let newCfg = ColimaMachineConfig(
        name: "dev",
        isExisting: false,
        cpus: 4,
        memoryGiB: 6,
        diskGiB: 80,
        arch: "x86_64",
        runtime: "docker",
        vmType: "vz",
        mountType: "virtiofs",
        kubernetes: true,
        networkAddress: true
    )
    let newArgs = newCfg.buildStartArguments()
    r.assert(newArgs.contains("dev") && newArgs.contains("--kubernetes") && newArgs.contains("--runtime"), "New machine start args include creation flags")

    let existingCfg = ColimaMachineConfig(
        name: "default",
        isExisting: true,
        cpus: 4,
        memoryGiB: 8,
        diskGiB: 10,
        minDiskGiB: 20,
        runtime: "docker"
    )
    let existingArgs = existingCfg.buildStartArguments()
    r.assert(!existingArgs.contains("--runtime"), "Existing machine start args omit immutable --runtime")
    r.assert(existingArgs.contains("20"), "Existing machine clamps disk >= minDiskGiB")

    // 6. ContainerLsParser
    let lsSample = """
    total 48
    drwxr-xr-x    1 root     root          4096 Nov 25 11:04 ./
    drwxr-xr-x    1 root     root          4096 Nov 25 11:04 ../
    lrwxrwxrwx    1 root     root             7 Nov 20 00:00 bin -> usr/bin
    drwxr-xr-x    1 root     root          4096 Nov 25 11:04 etc/
    -rw-r--r--    1 root     root           612 Nov 25 11:04 my config.conf
    """
    let entries = ContainerLsParser.parse(lsSample, parentDirectory: "/")
    r.assertEqual(entries.count, 3, "ContainerLsParser skips . and .. and parses 3 entries")
    r.assertEqual(entries.first?.name, "etc", "Directory sorted first with trailing / stripped")
    r.assertEqual(entries.last?.name, "my config.conf", "Filename with spaces preserved")

    // 7. ANSIParser
    let rawTerm = "\u{1b}]0;root@colima: ~\u{07}\u{1b}[32mhello\u{1b}[0m world"
    r.assertEqual(ANSIParser.stripANSI(rawTerm), "hello world", "ANSIParser strips OSC title and SGR colors")

    // 8. VM Stats Parser
    let vmProbe = """
    0.23 0.12 0.09 1/240 2518444
    MemTotal:        4007932 kB
    MemFree:         2179164 kB
    MemAvailable:    2855724 kB
    /dev/root      19682557952 1507545088 18158235648   8% /
    2
    """
    let vmStats = StatsParser.parseVMStats(from: vmProbe)
    r.assert(vmStats != nil, "VM stats parsed")
    r.assertEqual(vmStats?.cpuCores, 2, "VM cpuCores parsed")

    return r
}

@MainActor
func runLiveChecks() async -> Int {
    print("--- Running Live Read-Only Integration Checks ---")
    let colima = ColimaService()
    guard colima.isInstalled() else {
        fputs("LIVE FAIL: colima CLI not found\n", stderr)
        return 1
    }

    do {
        let profiles = try await colima.listProfiles()
        print("Colima profiles (\(profiles.count)): \(profiles.map { "\($0.name)[\($0.status)]" }.joined(separator: ", "))")

        if let running = profiles.first(where: \.isRunning) {
            let status = try await colima.status(profile: running.name)
            let socket = colima.dockerSocketURI(for: running.name, status: status)
            print("Active profile '\(running.name)' socket=\(socket ?? "nil") driver=\(status.driver ?? "unknown")")

            let vmStats = try await colima.vmStats(profile: running.name)
            print("VM stats: load1=\(vmStats?.load1 ?? -1), cores=\(vmStats?.cpuCores ?? -1)")

            let docker = DockerService(dockerHost: socket)
            let containers = try await docker.listContainers()
            let grouped = ContainerGrouper.group(containers)
            let images = try await docker.listImages()
            let volumes = try await docker.listVolumes()
            let networks = try await docker.listNetworks()
            let df = try await docker.diskUsage()

            print("Docker containers: \(containers.count) (stacks: \(grouped.stacks.count), standalone: \(grouped.standalone.count))")
            print("Docker images: \(images.count), volumes: \(volumes.count), networks: \(networks.count)")
            print("Docker reclaimable: \(df.reclaimableSummary)")
        } else {
            print("No running Colima profile; skipping Docker socket live checks.")
        }
        return 0
    } catch {
        fputs("LIVE FAIL: \(error.localizedDescription)\n", stderr)
        return 1
    }
}

@main
struct ColimaDesktopCheckMain {
    static func main() async {
        let runner = runUnitChecks()
        print("Unit assertions: \(runner.passed) passed, \(runner.failed) failed")
        if runner.failed > 0 {
            exit(1)
        }

        if CommandLine.arguments.contains("--live") {
            let liveExit = await runLiveChecks()
            if liveExit != 0 {
                exit(Int32(liveExit))
            }
        }
    }
}
