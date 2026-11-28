import { spawn } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { redactEnvList, redactInlineSecrets } from "./redact.js";

export interface ExecResult {
  code: number;
  stdout: string;
  stderr: string;
  timedOut?: boolean;
}

export interface PortBinding {
  hostIp: string;
  hostPort: number;
  containerPort: number;
  protocol: string;
  url: string | null;
}

export interface ContainerSummary {
  id: string;
  name: string;
  image: string;
  state: string;
  status: string;
  stack: string;
  service: string | null;
  ports: PortBinding[];
  createdAt: string;
}

export interface StackGroup {
  stack: string;
  runningCount: number;
  totalCount: number;
  containers: ContainerSummary[];
}

export interface RuntimeDiagnostics {
  host: {
    platform: NodeJS.Platform;
    arch: string;
    cpus: number;
    totalMemoryGb: number;
  };
  tools: {
    colimaInstalled: boolean;
    colimaVersion: string | null;
    dockerInstalled: boolean;
    dockerVersion: string | null;
    wslAvailable: boolean;
  };
  dockerContext: string | null;
  dockerDaemonReachable: boolean;
  activeProfile: string;
  profiles: Array<{
    name: string;
    status: string;
    arch: string;
    cpus: number;
    memoryGb: number;
    diskGb: number;
    runtime: string;
    kubernetes: boolean;
    vmType: string | null;
  }>;
  socketPath: string | null;
  socketExists: boolean;
  recommendations: string[];
  rawErrors: string[];
}

export interface ContainerDiagnostics {
  id: string;
  name: string;
  image: string;
  stack: string | null;
  service: string | null;
  state: {
    status: string;
    running: boolean;
    exitCode: number;
    oomKilled: boolean;
    error: string;
    startedAt: string;
    finishedAt: string;
    restartCount: number;
    healthStatus: string | null;
  };
  networkMode: string | null;
  ports: PortBinding[];
  mounts: Array<{
    type: string;
    source: string;
    destination: string;
    mode: string;
    rw: boolean;
  }>;
  env: Record<string, string>;
  recentLogs: string[];
  diagnosticHints: string[];
}

function shellQuote(arg: string): string {
  return `'${arg.replace(/'/g, `'\\''`)}'`;
}

export function getEnrichedEnv(extra: Record<string, string> = {}): NodeJS.ProcessEnv {
  const home = os.homedir();
  const preferred = [
    "/opt/homebrew/bin",
    "/opt/homebrew/sbin",
    "/usr/local/bin",
    "/usr/local/sbin",
    path.join(home, ".local/bin"),
    path.join(home, ".docker/bin"),
    "/usr/bin",
    "/bin",
    "/usr/sbin",
    "/sbin"
  ];
  const sep = process.platform === "win32" ? ";" : ":";
  const existing = (process.env.PATH || "").split(sep).filter(Boolean);
  const merged = Array.from(new Set([...preferred, ...existing]));
  return {
    ...process.env,
    PATH: merged.join(sep),
    ...extra
  };
}

function resolveLocalBin(name: string): string | null {
  const env = getEnrichedEnv();
  const isWin = process.platform === "win32";
  const sep = isWin ? ";" : ":";
  const exts = isWin ? [".exe", ".cmd", ".bat", ""] : [""];
  for (const dir of (env.PATH || "").split(sep)) {
    if (!dir) continue;
    for (const ext of exts) {
      const candidate = path.join(dir, name + ext);
      if (fs.existsSync(candidate)) return candidate;
    }
  }
  return null;
}

export function runCli(
  cmd: string,
  args: string[],
  timeoutMs = 20_000,
  extraEnv: Record<string, string> = {}
): Promise<ExecResult> {
  return new Promise((resolve) => {
    const isWin = process.platform === "win32";
    const wslBin = isWin ? resolveLocalBin("wsl") : null;

    let spawnCmd = cmd;
    let spawnArgs = args;

    if (isWin && wslBin && (cmd === "colima" || !resolveLocalBin(cmd))) {
      const envPrefix = Object.entries(extraEnv)
        .map(([k, v]) => `${k}=${shellQuote(v)}`)
        .join(" ");
      const full = `${envPrefix ? envPrefix + " " : ""}${shellQuote(cmd)} ${args.map(shellQuote).join(" ")}`;
      spawnCmd = wslBin;
      spawnArgs = [
        "--",
        "sh",
        "-lc",
        `PATH="$HOME/.local/bin:/usr/local/bin:/opt/homebrew/bin:$PATH" ${full}`
      ];
    } else {
      const resolved = resolveLocalBin(cmd);
      if (resolved) spawnCmd = resolved;
    }

    let child;
    try {
      child = spawn(spawnCmd, spawnArgs, {
        env: getEnrichedEnv(extraEnv),
        stdio: ["ignore", "pipe", "pipe"]
      });
    } catch (error) {
      resolve({
        code: 127,
        stdout: "",
        stderr: error instanceof Error ? error.message : String(error)
      });
      return;
    }

    let stdout = "";
    let stderr = "";
    let finished = false;

    const timer = setTimeout(() => {
      if (finished) return;
      finished = true;
      child.kill("SIGTERM");
      resolve({
        code: 124,
        stdout,
        stderr: stderr ? `${stderr}\nCommand timed out after ${timeoutMs}ms` : `Command timed out after ${timeoutMs}ms`,
        timedOut: true
      });
    }, timeoutMs);

    child.stdout?.on("data", (chunk: Buffer) => {
      stdout += chunk.toString("utf8");
    });

    child.stderr?.on("data", (chunk: Buffer) => {
      stderr += chunk.toString("utf8");
    });

    child.on("error", (err) => {
      if (finished) return;
      finished = true;
      clearTimeout(timer);
      resolve({ code: 127, stdout, stderr: err.message });
    });

    child.on("close", (code) => {
      if (finished) return;
      finished = true;
      clearTimeout(timer);
      resolve({ code: code ?? 1, stdout, stderr });
    });
  });
}

function decodeNdjsonOrArray(raw: string): Array<Record<string, unknown>> {
  const trimmed = raw.trim();
  if (!trimmed) return [];
  if (trimmed.startsWith("[")) {
    try {
      const parsed = JSON.parse(trimmed);
      return Array.isArray(parsed) ? (parsed as Array<Record<string, unknown>>) : [];
    } catch {
      return [];
    }
  }
  const rows: Array<Record<string, unknown>> = [];
  for (const line of trimmed.split(/\r?\n/)) {
    const clean = line.trim();
    if (!clean) continue;
    try {
      const item = JSON.parse(clean);
      if (item && typeof item === "object") {
        rows.push(item as Record<string, unknown>);
      }
    } catch {
      // Skip malformed line
    }
  }
  return rows;
}

export function parseDockerLabels(rawLabels: string): Record<string, string> {
  const labels: Record<string, string> = {};
  if (!rawLabels) return labels;
  for (const pair of rawLabels.split(",")) {
    const idx = pair.indexOf("=");
    if (idx <= 0) continue;
    labels[pair.slice(0, idx).trim()] = pair.slice(idx + 1).trim();
  }
  return labels;
}

export function parseDockerPorts(rawPorts: string): PortBinding[] {
  if (!rawPorts) return [];
  const seen = new Set<string>();
  const bindings: PortBinding[] = [];

  for (const part of rawPorts.split(",").map((s) => s.trim()).filter(Boolean)) {
    const match = part.match(/^(.+):(\d+)->(\d+)\/(\w+)$/);
    if (!match) continue;
    const [, hostIpRaw, hostPortStr, containerPortStr, protocol] = match;
    const hostPort = Number.parseInt(hostPortStr, 10);
    const containerPort = Number.parseInt(containerPortStr, 10);
    const hostIp = hostIpRaw === "::" || hostIpRaw === "[::]" ? "0.0.0.0" : hostIpRaw;
    const dedupeKey = `${hostIp}:${hostPort}:${containerPort}:${protocol}`;
    if (seen.has(dedupeKey)) continue;
    seen.add(dedupeKey);
    const urlHost = hostIp === "0.0.0.0" || hostIp === "::" ? "localhost" : hostIp;
    const url = protocol === "tcp" ? `http://${urlHost}:${hostPort}` : null;
    bindings.push({ hostIp, hostPort, containerPort, protocol, url });
  }
  return bindings;
}

function toGb(bytesValue: unknown): number {
  if (typeof bytesValue !== "number" || !Number.isFinite(bytesValue) || bytesValue <= 0) {
    return 0;
  }
  return Math.round((bytesValue / (1024 * 1024 * 1024)) * 100) / 100;
}

export async function diagnoseRuntime(profile?: string): Promise<RuntimeDiagnostics> {
  const targetProfile = profile || "default";
  const rawErrors: string[] = [];
  const recommendations: string[] = [];

  const [colimaVerRes, dockerVerRes, contextRes, dockerPingRes, colimaListRes] = await Promise.all([
    runCli("colima", ["version"], 25_000),
    runCli("docker", ["--version"], 10_000),
    runCli("docker", ["context", "show"], 8_000),
    runCli("docker", ["info", "--format", "{{.ServerVersion}}"], 10_000),
    runCli("colima", ["list", "--json"], 25_000)
  ]);

  const colimaBinExists = resolveLocalBin("colima") !== null;
  const colimaInstalled = colimaBinExists || colimaVerRes.code === 0 || colimaListRes.code === 0;
  const colimaVersion =
    colimaVerRes.code === 0
      ? (colimaVerRes.stdout.match(/colima version ([^\s\n]+)/i)?.[1] ?? colimaVerRes.stdout.split("\n")[0]?.trim() ?? null)
      : null;

  const dockerInstalled = dockerVerRes.code === 0;
  const dockerVersion = dockerInstalled ? dockerVerRes.stdout.trim() : null;
  const wslAvailable = process.platform === "win32" && resolveLocalBin("wsl") !== null;
  const dockerContext = contextRes.code === 0 ? contextRes.stdout.trim() : null;
  const dockerDaemonReachable = dockerPingRes.code === 0 && dockerPingRes.stdout.trim().length > 0;

  if (!colimaInstalled && colimaVerRes.stderr.trim()) {
    rawErrors.push(`colima: ${redactInlineSecrets(colimaVerRes.stderr.trim())}`);
  }
  if (!dockerDaemonReachable && dockerPingRes.stderr.trim()) {
    rawErrors.push(`docker: ${redactInlineSecrets(dockerPingRes.stderr.trim())}`);
  }

  const profileRows = colimaListRes.code === 0 ? decodeNdjsonOrArray(colimaListRes.stdout) : [];
  const profiles = profileRows.map((row) => ({
    name: String(row.name ?? "default"),
    status: String(row.status ?? "Unknown"),
    arch: String(row.arch ?? process.arch),
    cpus: Number(row.cpus ?? 0),
    memoryGb: toGb(Number(row.memory ?? 0)),
    diskGb: toGb(Number(row.disk ?? 0)),
    runtime: String(row.runtime ?? "docker"),
    kubernetes: Boolean(row.kubernetes ?? false),
    vmType: typeof row.vm_type === "string" ? row.vm_type : (typeof row.vmType === "string" ? row.vmType : null)
  }));

  const home = os.homedir();
  const candidateSocket = path.join(home, ".colima", targetProfile, "docker.sock");
  const fallbackSocket = "/var/run/docker.sock";
  const socketPath = fs.existsSync(candidateSocket)
    ? candidateSocket
    : fs.existsSync(fallbackSocket)
      ? fallbackSocket
      : candidateSocket;
  const socketExists = fs.existsSync(socketPath);

  if (!colimaInstalled) {
    if (process.platform === "darwin") {
      recommendations.push("Install Colima and Docker CLI via Homebrew: brew install colima docker docker-compose");
    } else if (process.platform === "win32") {
      recommendations.push("Install Colima inside your default WSL2 Ubuntu distro or run Docker Engine inside WSL2.");
    } else {
      recommendations.push("Colima CLI not found; using native Docker Engine if installed, or install Colima for isolated Linux VMs.");
    }
  }

  if (!dockerInstalled) {
    recommendations.push("Install Docker CLI (docker) so Colima Desktop and MCP tools can inspect containers.");
  }

  const activeEntry = profiles.find((p) => p.name === targetProfile);
  if (colimaInstalled && (!activeEntry || activeEntry.status.toLowerCase() !== "running")) {
    recommendations.push(
      `Colima profile '${targetProfile}' is not running. Use colima_manage_lifecycle with target='colima', action='start', profile='${targetProfile}' to boot it.`
    );
  } else if (!dockerDaemonReachable) {
    if (dockerContext && dockerContext !== "colima" && profiles.some((p) => p.status.toLowerCase() === "running")) {
      recommendations.push(`Docker context is currently '${dockerContext}'. Switch to Colima with: docker context use colima`);
    } else {
      recommendations.push("Docker daemon did not respond. Verify DOCKER_HOST / active docker context or start the runtime.");
    }
  }

  if (recommendations.length === 0) {
    recommendations.push("Runtime is healthy and ready.");
  }

  return {
    host: {
      platform: process.platform,
      arch: process.arch,
      cpus: os.cpus().length,
      totalMemoryGb: Math.round((os.totalmem() / (1024 * 1024 * 1024)) * 100) / 100
    },
    tools: {
      colimaInstalled,
      colimaVersion,
      dockerInstalled,
      dockerVersion,
      wslAvailable
    },
    dockerContext,
    dockerDaemonReachable,
    activeProfile: targetProfile,
    profiles,
    socketPath,
    socketExists,
    recommendations,
    rawErrors
  };
}

export async function listStacksAndPorts(options: {
  includeStopped?: boolean;
  limit?: number;
  offset?: number;
}): Promise<{
  totalContainers: number;
  returnedContainers: number;
  offset: number;
  hasMore: boolean;
  nextOffset: number | null;
  stacks: StackGroup[];
  publishedEndpoints: Array<{
    containerName: string;
    stack: string;
    hostPort: number;
    containerPort: number;
    protocol: string;
    url: string | null;
  }>;
}> {
  const includeStopped = options.includeStopped ?? true;
  const limit = Math.min(Math.max(options.limit ?? 50, 1), 200);
  const offset = Math.max(options.offset ?? 0, 0);

  const args = ["ps", "--format", "json"];
  if (includeStopped) args.splice(1, 0, "-a");

  const res = await runCli("docker", args, 15_000);
  if (res.code !== 0) {
    throw new Error(redactInlineSecrets(res.stderr.trim() || "Failed to run docker ps. Ensure Docker/Colima is running."));
  }

  const rawRows = decodeNdjsonOrArray(res.stdout);
  const allContainers: ContainerSummary[] = rawRows.map((row) => {
    const labels = parseDockerLabels(String(row.Labels ?? ""));
    const stack = labels["com.docker.compose.project"] || "standalone";
    const service = labels["com.docker.compose.service"] || null;
    const name = String(row.Names ?? "").replace(/^\//, "");
    return {
      id: String(row.ID ?? ""),
      name,
      image: String(row.Image ?? ""),
      state: String(row.State ?? "unknown").toLowerCase(),
      status: String(row.Status ?? ""),
      stack,
      service,
      ports: parseDockerPorts(String(row.Ports ?? "")),
      createdAt: String(row.CreatedAt ?? "")
    };
  });

  const sliced = allContainers.slice(offset, offset + limit);
  const groupMap = new Map<string, ContainerSummary[]>();
  for (const container of sliced) {
    const list = groupMap.get(container.stack) ?? [];
    list.push(container);
    groupMap.set(container.stack, list);
  }

  const stacks: StackGroup[] = Array.from(groupMap.entries())
    .map(([stack, containers]) => ({
      stack,
      runningCount: containers.filter((c) => c.state === "running").length,
      totalCount: containers.length,
      containers
    }))
    .sort((a, b) => {
      if (a.stack === "standalone") return 1;
      if (b.stack === "standalone") return -1;
      return a.stack.localeCompare(b.stack);
    });

  const publishedEndpoints: Array<{
    containerName: string;
    stack: string;
    hostPort: number;
    containerPort: number;
    protocol: string;
    url: string | null;
  }> = [];

  for (const c of sliced) {
    for (const p of c.ports) {
      publishedEndpoints.push({
        containerName: c.name,
        stack: c.stack,
        hostPort: p.hostPort,
        containerPort: p.containerPort,
        protocol: p.protocol,
        url: p.url
      });
    }
  }

  const hasMore = offset + sliced.length < allContainers.length;
  return {
    totalContainers: allContainers.length,
    returnedContainers: sliced.length,
    offset,
    hasMore,
    nextOffset: hasMore ? offset + sliced.length : null,
    stacks,
    publishedEndpoints
  };
}

export async function diagnoseContainer(container: string, logLines = 60): Promise<ContainerDiagnostics> {
  const safeContainer = container.trim();
  if (!safeContainer) {
    throw new Error("Container name or ID must not be empty.");
  }

  const [inspectRes, logsRes] = await Promise.all([
    runCli("docker", ["inspect", safeContainer], 15_000),
    runCli("docker", ["logs", "--tail", String(Math.min(Math.max(logLines, 1), 300)), safeContainer], 15_000)
  ]);

  if (inspectRes.code !== 0) {
    throw new Error(redactInlineSecrets(inspectRes.stderr.trim() || `Container '${safeContainer}' not found.`));
  }

  const parsed = JSON.parse(inspectRes.stdout);
  const item = Array.isArray(parsed) ? parsed[0] : parsed;
  if (!item || typeof item !== "object") {
    throw new Error(`Unexpected docker inspect payload for '${safeContainer}'.`);
  }

  const config = (item.Config as Record<string, unknown>) ?? {};
  const state = (item.State as Record<string, unknown>) ?? {};
  const hostConfig = (item.HostConfig as Record<string, unknown>) ?? {};
  const netSettings = (item.NetworkSettings as Record<string, unknown>) ?? {};
  const labels = (config.Labels as Record<string, string>) ?? {};
  const health = (state.Health as Record<string, unknown> | undefined) ?? undefined;

  const portBindingsRaw = (netSettings.Ports as Record<string, Array<{ HostIp?: string; HostPort?: string }> | null>) ?? {};
  const ports: PortBinding[] = [];
  for (const [containerPortProto, entries] of Object.entries(portBindingsRaw)) {
    if (!Array.isArray(entries)) continue;
    const [cPortStr, proto = "tcp"] = containerPortProto.split("/");
    const containerPort = Number.parseInt(cPortStr, 10);
    for (const entry of entries) {
      const hostPort = Number.parseInt(String(entry.HostPort ?? "0"), 10);
      if (!hostPort) continue;
      const hostIp = entry.HostIp || "0.0.0.0";
      const urlHost = hostIp === "0.0.0.0" || hostIp === "::" ? "localhost" : hostIp;
      ports.push({
        hostIp,
        hostPort,
        containerPort,
        protocol: proto,
        url: proto === "tcp" ? `http://${urlHost}:${hostPort}` : null
      });
    }
  }

  const mountsRaw = Array.isArray(item.Mounts) ? (item.Mounts as Array<Record<string, unknown>>) : [];
  const mounts = mountsRaw.map((m) => ({
    type: String(m.Type ?? "bind"),
    source: String(m.Source ?? ""),
    destination: String(m.Destination ?? ""),
    mode: String(m.Mode ?? ""),
    rw: Boolean(m.RW ?? true)
  }));

  const envArray = Array.isArray(config.Env) ? (config.Env as string[]) : [];
  const env = redactEnvList(envArray);

  const combinedLogs = [logsRes.stdout, logsRes.stderr].filter(Boolean).join("\n");
  const recentLogs = combinedLogs
    .split(/\r?\n/)
    .filter((line) => line.length > 0)
    .slice(-Math.min(Math.max(logLines, 1), 300))
    .map((line) => redactInlineSecrets(line));

  const exitCode = Number(state.ExitCode ?? 0);
  const oomKilled = Boolean(state.OOMKilled ?? false);
  const running = Boolean(state.Running ?? false);
  const restartCount = Number(item.RestartCount ?? 0);
  const healthStatus = health ? String(health.Status ?? null) : null;

  const diagnosticHints: string[] = [];
  if (oomKilled) {
    diagnosticHints.push("Container was OOM-killed (exit code 137). Increase Colima VM memory or container memory limits.");
  } else if (!running && exitCode !== 0) {
    diagnosticHints.push(`Container exited with non-zero code ${exitCode}. Check recentLogs below for startup failure details.`);
  }
  if (healthStatus === "unhealthy") {
    diagnosticHints.push("Container healthcheck reports 'unhealthy'. Inspect dependencies, ports, or recentLogs.");
  }
  if (restartCount > 3) {
    diagnosticHints.push(`Container has restarted ${restartCount} times (possible crash loop).`);
  }
  if (diagnosticHints.length === 0 && running) {
    diagnosticHints.push("Container is running normally.");
  }

  return {
    id: String(item.Id ?? "").slice(0, 12),
    name: String(item.Name ?? safeContainer).replace(/^\//, ""),
    image: String(config.Image ?? ""),
    stack: labels["com.docker.compose.project"] || null,
    service: labels["com.docker.compose.service"] || null,
    state: {
      status: String(state.Status ?? "unknown"),
      running,
      exitCode,
      oomKilled,
      error: redactInlineSecrets(String(state.Error ?? "")),
      startedAt: String(state.StartedAt ?? ""),
      finishedAt: String(state.FinishedAt ?? ""),
      restartCount,
      healthStatus
    },
    networkMode: typeof hostConfig.NetworkMode === "string" ? hostConfig.NetworkMode : null,
    ports,
    mounts,
    env,
    recentLogs,
    diagnosticHints
  };
}

export async function tailLogs(options: {
  target: "container" | "colima" | "docker-events";
  name?: string;
  profile?: string;
  lines?: number;
  since?: string;
}): Promise<{
  target: string;
  linesReturned: number;
  lines: string[];
}> {
  const lineLimit = Math.min(Math.max(options.lines ?? 100, 1), 500);

  if (options.target === "container") {
    if (!options.name?.trim()) {
      throw new Error("Parameter 'name' is required when target='container'.");
    }
    const args = ["logs", "--tail", String(lineLimit), "--timestamps"];
    if (options.since?.trim()) {
      args.push("--since", options.since.trim());
    }
    args.push(options.name.trim());
    const res = await runCli("docker", args, 15_000);
    if (res.code !== 0) {
      throw new Error(redactInlineSecrets(res.stderr.trim() || `Unable to read logs for '${options.name}'.`));
    }
    const lines = [res.stdout, res.stderr]
      .filter(Boolean)
      .join("\n")
      .split(/\r?\n/)
      .filter(Boolean)
      .slice(-lineLimit)
      .map((l) => redactInlineSecrets(l));
    return { target: `container:${options.name.trim()}`, linesReturned: lines.length, lines };
  }

  if (options.target === "docker-events") {
    const since = options.since?.trim() || "15m";
    const res = await runCli(
      "docker",
      ["events", "--since", since, "--until", "0s", "--format", "{{json .}}"],
      15_000
    );
    if (res.code !== 0) {
      throw new Error(redactInlineSecrets(res.stderr.trim() || "Unable to read Docker events."));
    }
    const lines = res.stdout
      .split(/\r?\n/)
      .filter(Boolean)
      .slice(-lineLimit)
      .map((l) => redactInlineSecrets(l));
    return { target: "docker-events", linesReturned: lines.length, lines };
  }

  // target === "colima"
  const profile = options.profile?.trim() || "default";
  const home = os.homedir();
  const candidates = [
    path.join(home, ".colima", profile, "colima.log"),
    path.join(home, ".colima", "_lima", `colima-${profile}`, "ha.stderr.log"),
    path.join(home, ".colima", "_lima", profile === "default" ? "colima" : `colima-${profile}`, "ha.stderr.log")
  ];

  for (const filePath of candidates) {
    if (fs.existsSync(filePath)) {
      const content = fs.readFileSync(filePath, "utf8");
      const lines = content
        .split(/\r?\n/)
        .filter(Boolean)
        .slice(-lineLimit)
        .map((l) => redactInlineSecrets(l));
      return { target: `colima:${profile} (${path.basename(filePath)})`, linesReturned: lines.length, lines };
    }
  }

  const statusRes = await runCli("colima", ["status", "--profile", profile], 10_000);
  const lines = [statusRes.stdout, statusRes.stderr]
    .filter(Boolean)
    .join("\n")
    .split(/\r?\n/)
    .filter(Boolean)
    .map((l) => redactInlineSecrets(l));
  return { target: `colima:${profile}`, linesReturned: lines.length, lines };
}

export async function manageLifecycle(options: {
  target: "colima" | "container";
  action: "start" | "stop" | "restart";
  name?: string;
  profile?: string;
  cpu?: number;
  memoryGb?: number;
  diskGb?: number;
  runtime?: "docker" | "containerd";
}): Promise<{
  target: string;
  action: string;
  success: boolean;
  output: string;
}> {
  if (options.target === "container") {
    if (!options.name?.trim()) {
      throw new Error("Parameter 'name' is required when target='container'.");
    }
    const containerName = options.name.trim();
    const res = await runCli("docker", [options.action, containerName], 60_000);
    const output = redactInlineSecrets([res.stdout, res.stderr].filter(Boolean).join("\n").trim());
    if (res.code !== 0) {
      throw new Error(output || `Failed to ${options.action} container '${containerName}'.`);
    }
    return {
      target: `container:${containerName}`,
      action: options.action,
      success: true,
      output: output || `Container '${containerName}' ${options.action} succeeded.`
    };
  }

  const profile = options.profile?.trim() || "default";
  const args: string[] = [options.action, "--profile", profile];
  if (options.action === "start") {
    if (options.cpu !== undefined) args.push("--cpu", String(options.cpu));
    if (options.memoryGb !== undefined) args.push("--memory", String(options.memoryGb));
    if (options.diskGb !== undefined) args.push("--disk", String(options.diskGb));
    if (options.runtime !== undefined) args.push("--runtime", options.runtime);
  }

  const res = await runCli("colima", args, 180_000);
  const output = redactInlineSecrets([res.stdout, res.stderr].filter(Boolean).join("\n").trim());
  if (res.code !== 0) {
    throw new Error(output || `Failed to ${options.action} Colima profile '${profile}'.`);
  }
  return {
    target: `colima:${profile}`,
    action: options.action,
    success: true,
    output: output || `Colima profile '${profile}' ${options.action} succeeded.`
  };
}

export async function getPrunePreview(): Promise<{
  summary: Array<{ type: string; totalCount: string; active: string; size: string; reclaimable: string }>;
}> {
  const res = await runCli("docker", ["system", "df", "--format", "{{json .}}"], 15_000);
  if (res.code !== 0) {
    return { summary: [] };
  }
  const rows = decodeNdjsonOrArray(res.stdout).map((r) => ({
    type: String(r.Type ?? ""),
    totalCount: String(r.TotalCount ?? "0"),
    active: String(r.Active ?? "0"),
    size: String(r.Size ?? "0B"),
    reclaimable: String(r.Reclaimable ?? "0B")
  }));
  return { summary: rows };
}

export async function pruneUnused(scope: "containers" | "images" | "volumes" | "build-cache" | "system"): Promise<{
  scope: string;
  reclaimedOutput: string;
}> {
  const argsMap: Record<typeof scope, string[]> = {
    containers: ["container", "prune", "-f"],
    images: ["image", "prune", "-f"],
    volumes: ["volume", "prune", "-f"],
    "build-cache": ["builder", "prune", "-f"],
    system: ["system", "prune", "-f"]
  };
  const res = await runCli("docker", argsMap[scope], 60_000);
  const output = redactInlineSecrets([res.stdout, res.stderr].filter(Boolean).join("\n").trim());
  if (res.code !== 0) {
    throw new Error(output || `Failed to prune unused ${scope}.`);
  }
  return {
    scope,
    reclaimedOutput: output || `Pruned unused ${scope}.`
  };
}
