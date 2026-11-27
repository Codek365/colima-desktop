import { ChildProcess, spawn } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import {
  buildColimaStartArgs,
  decodeNDJSON,
  formatBytes,
  groupContainersByStack,
  normalizeContainerRow,
  normalizeImageRow,
  normalizeNetworkRow,
  normalizeVolumeRow,
  parseContainerLs,
  parseHumanBytes,
  parseStatsRow,
  parseVMStats
} from './parsers';
import {
  ColimaMachineConfig,
  ColimaProfile,
  ColimaStatusDetail,
  ColimaVMStats,
  ContainerFileEntry,
  ContainerStatsSample,
  FastStateSnapshot,
  ImageHistoryLayer,
  ResourcesSnapshot,
  SystemDiskUsageItem
} from './types';

function shellQuote(arg: string): string {
  return `'${arg.replace(/'/g, `'\\''`)}'`;
}

export function getEnrichedEnv(extra: Record<string, string> = {}): NodeJS.ProcessEnv {
  const home = os.homedir();
  const preferred = [
    '/opt/homebrew/bin',
    '/opt/homebrew/sbin',
    '/usr/local/bin',
    '/usr/local/sbin',
    path.join(home, '.local/bin'),
    path.join(home, '.docker/bin'),
    '/usr/bin',
    '/bin',
    '/usr/sbin',
    '/sbin'
  ];
  const sep = process.platform === 'win32' ? ';' : ':';
  const existing = (process.env.PATH || '').split(sep).filter(Boolean);
  const merged = Array.from(new Set([...preferred, ...existing]));
  return {
    ...process.env,
    PATH: merged.join(sep),
    ...extra
  };
}

interface ExecOutput {
  code: number;
  stdout: string;
  stderr: string;
}

export class RuntimeBridge {
  private activeStreams = new Map<string, ChildProcess>();
  private activeShells = new Map<string, ChildProcess>();

  private isWindows(): boolean {
    return process.platform === 'win32';
  }

  private resolveLocalBin(name: string): string | null {
    const env = getEnrichedEnv();
    const sep = this.isWindows() ? ';' : ':';
    const exts = this.isWindows() ? ['.exe', '.cmd', '.bat', ''] : [''];
    for (const dir of (env.PATH || '').split(sep)) {
      if (!dir) continue;
      for (const ext of exts) {
        const candidate = path.join(dir, name + ext);
        if (fs.existsSync(candidate)) return candidate;
      }
    }
    return null;
  }

  private hasWSL(): boolean {
    return this.isWindows() && this.resolveLocalBin('wsl') !== null;
  }

  private runCommand(
    cmd: string,
    args: string[],
    extraEnv: Record<string, string> = {},
    timeoutMs = 15000
  ): Promise<ExecOutput> {
    return new Promise((resolve, reject) => {
      let spawnCmd = cmd;
      let spawnArgs = args;

      if (this.isWindows() && (cmd === 'colima' || this.hasWSL())) {
        const envPrefix = Object.entries(extraEnv)
          .map(([k, v]) => `${k}=${shellQuote(v)}`)
          .join(' ');
        const full = `${envPrefix ? envPrefix + ' ' : ''}${shellQuote(cmd)} ${args.map(shellQuote).join(' ')}`;
        spawnCmd = 'wsl.exe';
        spawnArgs = ['--', 'sh', '-lc', `PATH="$HOME/.local/bin:/usr/local/bin:/opt/homebrew/bin:$PATH" ${full}`];
      } else {
        const resolved = this.resolveLocalBin(cmd);
        if (resolved) spawnCmd = resolved;
      }

      const child = spawn(spawnCmd, spawnArgs, {
        env: getEnrichedEnv(extraEnv),
        stdio: ['ignore', 'pipe', 'pipe']
      });

      let stdout = '';
      let stderr = '';
      const timer = setTimeout(() => {
        child.kill('SIGTERM');
        reject(new Error(`Command timed out: ${cmd} ${args.join(' ')}`));
      }, timeoutMs);

      child.stdout?.on('data', (d) => {
        stdout += d.toString('utf8');
      });
      child.stderr?.on('data', (d) => {
        stderr += d.toString('utf8');
      });
      child.on('error', (err) => {
        clearTimeout(timer);
        reject(err);
      });
      child.on('close', (code) => {
        clearTimeout(timer);
        resolve({ code: code ?? 1, stdout, stderr });
      });
    });
  }

  private async runChecked(
    cmd: string,
    args: string[],
    extraEnv: Record<string, string> = {},
    timeoutMs = 20000
  ): Promise<string> {
    const res = await this.runCommand(cmd, args, extraEnv, timeoutMs);
    if (res.code !== 0) {
      throw new Error((res.stderr || res.stdout || `${cmd} exited with ${res.code}`).trim());
    }
    return res.stdout;
  }

  private dockerEnv(dockerHost?: string | null): Record<string, string> {
    return dockerHost ? { DOCKER_HOST: dockerHost } : {};
  }

  private resolveSocketForProfile(profile: string, status: ColimaStatusDetail | null): string | null {
    if (status?.docker_socket) return status.docker_socket;
    if (process.platform === 'darwin' || process.platform === 'linux') {
      const sock = path.join(os.homedir(), '.colima', profile, 'docker.sock');
      if (fs.existsSync(sock)) return `unix://${sock}`;
    }
    return null;
  }

  async checkColimaAvailable(): Promise<boolean> {
    if (this.isWindows()) {
      if (!this.hasWSL()) return false;
      const res = await this.runCommand('which', ['colima'], {}, 5000).catch(() => ({ code: 1, stdout: '', stderr: '' }));
      return res.code === 0;
    }
    return this.resolveLocalBin('colima') !== null;
  }

  async checkDockerAvailable(): Promise<boolean> {
    if (this.isWindows()) {
      if (this.hasWSL()) {
        const res = await this.runCommand('which', ['docker'], {}, 5000).catch(() => ({ code: 1, stdout: '', stderr: '' }));
        if (res.code === 0) return true;
      }
      return this.resolveLocalBin('docker') !== null;
    }
    return this.resolveLocalBin('docker') !== null;
  }

  async fetchFastState(requestedProfile: string): Promise<FastStateSnapshot> {
    const hasColima = await this.checkColimaAvailable();
    const hasDocker = await this.checkDockerAvailable();
    const hasWSL = this.hasWSL();

    let profiles: ColimaProfile[] = [];
    let activeProfileName = requestedProfile || 'default';
    let activeStatus: ColimaStatusDetail | null = null;
    let dockerHost: string | null = null;
    let dockerReady = false;
    let error: string | undefined;

    if (hasColima) {
      try {
        const out = await this.runChecked('colima', ['list', '--json']);
        profiles = decodeNDJSON<ColimaProfile>(out).sort((a, b) => {
          if (a.name === 'default') return -1;
          if (b.name === 'default') return 1;
          return a.name.localeCompare(b.name);
        });
        if (!profiles.some((p) => p.name === activeProfileName) && profiles[0]) {
          activeProfileName = profiles[0].name;
        }
        const active = profiles.find((p) => p.name === activeProfileName);
        if (active && active.status.toLowerCase() === 'running') {
          const stOut = await this.runCommand('colima', ['status', '-p', active.name, '--json']);
          const rawSt = (stOut.stdout || stOut.stderr).trim();
          if (rawSt.startsWith('{')) {
            activeStatus = JSON.parse(rawSt) as ColimaStatusDetail;
          }
          dockerHost = this.resolveSocketForProfile(active.name, activeStatus);
          dockerReady = true;
        }
      } catch (err) {
        error = err instanceof Error ? err.message : String(err);
      }
    } else if (hasDocker) {
      // Linux native Docker Engine or Windows Docker fallback
      const ping = await this.runCommand('docker', ['info', '--format', '{{.ServerVersion}}'], {}, 6000).catch(() => ({
        code: 1,
        stdout: '',
        stderr: ''
      }));
      dockerReady = ping.code === 0;
      const hostName = process.platform === 'linux' ? 'linux-docker' : 'local-docker';
      activeProfileName = hostName;
      profiles = [
        {
          name: hostName,
          status: dockerReady ? 'Running' : 'Stopped',
          arch: os.arch(),
          cpus: os.cpus().length,
          memory: os.totalmem(),
          disk: 0,
          runtime: 'docker',
          isVirtual: true
        }
      ];
    }

    let containers = [] as FastStateSnapshot['containers'];
    if (dockerReady && hasDocker) {
      try {
        const psOut = await this.runChecked('docker', ['ps', '-a', '--no-trunc', '--format', 'json'], this.dockerEnv(dockerHost));
        containers = decodeNDJSON<Record<string, string>>(psOut).map(normalizeContainerRow);
      } catch (err) {
        error = err instanceof Error ? err.message : String(err);
      }
    }

    const grouped = groupContainersByStack(containers);

    return {
      platform: process.platform,
      arch: process.arch,
      hasColima,
      hasDocker,
      hasWSL,
      profiles,
      activeProfileName,
      activeStatus,
      containers,
      stacks: grouped.stacks,
      standaloneContainers: grouped.standalone,
      error
    };
  }

  async fetchResources(dockerHost?: string | null): Promise<ResourcesSnapshot> {
    const env = this.dockerEnv(dockerHost);
    const [imgOut, volOut, netOut, dfOut] = await Promise.all([
      this.runChecked('docker', ['images', '--format', 'json'], env).catch(() => ''),
      this.runChecked('docker', ['volume', 'ls', '--format', 'json'], env).catch(() => ''),
      this.runChecked('docker', ['network', 'ls', '--no-trunc', '--format', 'json'], env).catch(() => ''),
      this.runChecked('docker', ['system', 'df', '--format', 'json'], env).catch(() => '')
    ]);

    const images = decodeNDJSON<Record<string, string>>(imgOut).map(normalizeImageRow);
    const volumes = decodeNDJSON<Record<string, string>>(volOut)
      .map(normalizeVolumeRow)
      .sort((a, b) => a.name.localeCompare(b.name));
    const networks = decodeNDJSON<Record<string, string>>(netOut)
      .map(normalizeNetworkRow)
      .sort((a, b) => {
        if (a.isBuiltIn !== b.isBuiltIn) return a.isBuiltIn ? 1 : -1;
        return a.name.localeCompare(b.name);
      });
    const diskUsage = decodeNDJSON<SystemDiskUsageItem>(dfOut);
    const reclaimTotal = diskUsage.reduce((acc, item) => acc + parseHumanBytes(item.Reclaimable), 0);

    return {
      images,
      volumes,
      networks,
      diskUsage,
      reclaimableSummary: formatBytes(reclaimTotal)
    };
  }

  async fetchLiveMetrics(profile: string, hasColima: boolean, dockerHost?: string | null): Promise<{
    stats: ContainerStatsSample[];
    vmStats: ColimaVMStats | null;
  }> {
    const env = this.dockerEnv(dockerHost);
    const statsPromise = this.runCommand('docker', ['stats', '--no-stream', '--no-trunc', '--format', 'json'], env, 10000)
      .then((res) => (res.code === 0 ? decodeNDJSON<Record<string, string>>(res.stdout).map(parseStatsRow) : []))
      .catch(() => []);

    const vmPromise = hasColima
      ? this.runCommand(
          'colima',
          ['ssh', '-p', profile, '--', 'sh', '-c', "cat /proc/loadavg; grep -E '^(MemTotal|MemFree|MemAvailable):' /proc/meminfo; df -B1 / | tail -n 1; nproc"],
          {},
          9000
        )
          .then((res) => (res.code === 0 ? parseVMStats(res.stdout) : null))
          .catch(() => null)
      : Promise.resolve(null);

    const [stats, vmStats] = await Promise.all([statsPromise, vmPromise]);
    return { stats, vmStats };
  }

  async containerAction(action: 'start' | 'stop' | 'restart' | 'pause' | 'unpause' | 'rm', ids: string[], dockerHost?: string | null): Promise<void> {
    if (!ids.length) return;
    const args = action === 'rm' ? ['rm', '-f', ...ids] : [action, ...ids];
    await this.runChecked('docker', args, this.dockerEnv(dockerHost), 60000);
  }

  async inspectContainer(id: string, dockerHost?: string | null): Promise<Record<string, unknown>> {
    const out = await this.runChecked('docker', ['inspect', id], this.dockerEnv(dockerHost));
    const arr = JSON.parse(out) as Record<string, unknown>[];
    return arr[0] || {};
  }

  async listContainerFiles(id: string, dirPath: string, dockerHost?: string | null): Promise<ContainerFileEntry[]> {
    const out = await this.runChecked(
      'docker',
      ['exec', id, '/bin/sh', '-c', `ls -lap ${shellQuote(dirPath)}`],
      this.dockerEnv(dockerHost)
    );
    return parseContainerLs(out, dirPath);
  }

  async readContainerFile(id: string, filePath: string, dockerHost?: string | null): Promise<string> {
    return this.runChecked(
      'docker',
      ['exec', id, '/bin/sh', '-c', `head -c 131072 ${shellQuote(filePath)}`],
      this.dockerEnv(dockerHost)
    );
  }

  async exportContainerPath(id: string, containerPath: string, destinationPath: string, dockerHost?: string | null): Promise<void> {
    await this.runChecked('docker', ['cp', `${id}:${containerPath}`, destinationPath], this.dockerEnv(dockerHost), 120000);
  }

  async imageHistory(id: string, dockerHost?: string | null): Promise<ImageHistoryLayer[]> {
    const out = await this.runChecked('docker', ['history', '--no-trunc', '--format', 'json', id], this.dockerEnv(dockerHost));
    return decodeNDJSON<Record<string, string>>(out).map((r) => ({
      layerID: r.ID || '<missing>',
      createdBy: r.CreatedBy || '',
      createdSince: r.CreatedSince || '',
      size: r.Size || '0B',
      comment: r.Comment || ''
    }));
  }

  async runContainer(
    opts: { image: string; name?: string; ports: string[]; envVars: string[]; command?: string },
    dockerHost?: string | null
  ): Promise<string> {
    const args = ['run', '-d'];
    if (opts.name?.trim()) args.push('--name', opts.name.trim());
    for (const p of opts.ports) {
      if (p.trim()) args.push('-p', p.trim());
    }
    for (const e of opts.envVars) {
      if (e.trim()) args.push('-e', e.trim());
    }
    args.push(opts.image.trim());
    if (opts.command?.trim()) args.push('/bin/sh', '-c', opts.command.trim());
    const out = await this.runChecked('docker', args, this.dockerEnv(dockerHost), 60000);
    return out.trim();
  }

  async removeImage(target: string, force: boolean, dockerHost?: string | null): Promise<void> {
    await this.runChecked('docker', force ? ['rmi', '-f', target] : ['rmi', target], this.dockerEnv(dockerHost), 45000);
  }

  async removeVolume(name: string, dockerHost?: string | null): Promise<void> {
    await this.runChecked('docker', ['volume', 'rm', name], this.dockerEnv(dockerHost));
  }

  async inspectNetwork(id: string, dockerHost?: string | null): Promise<Record<string, unknown>> {
    const out = await this.runChecked('docker', ['network', 'inspect', id], this.dockerEnv(dockerHost));
    const arr = JSON.parse(out) as Record<string, unknown>[];
    return arr[0] || {};
  }

  async removeNetwork(id: string, dockerHost?: string | null): Promise<void> {
    await this.runChecked('docker', ['network', 'rm', id], this.dockerEnv(dockerHost));
  }

  async readColimaYAML(profile: string): Promise<string> {
    if (this.isWindows()) {
      return this.runChecked('sh', ['-c', `cat "$HOME/.colima/${profile}/colima.yaml"`]).catch(() => '');
    }
    const p = path.join(os.homedir(), '.colima', profile, 'colima.yaml');
    return fs.existsSync(p) ? fs.readFileSync(p, 'utf8') : '';
  }

  async writeColimaYAML(profile: string, content: string): Promise<void> {
    if (this.isWindows()) {
      await this.runChecked('sh', ['-c', `mkdir -p "$HOME/.colima/${profile}" && cat > "$HOME/.colima/${profile}/colima.yaml" <<'__COLIMA_EOF__'\n${content}\n__COLIMA_EOF__`]);
      return;
    }
    const p = path.join(os.homedir(), '.colima', profile, 'colima.yaml');
    fs.mkdirSync(path.dirname(p), { recursive: true });
    fs.writeFileSync(p, content, 'utf8');
  }

  startStream(
    streamId: string,
    cmd: string,
    args: string[],
    extraEnv: Record<string, string>,
    onLine: (line: string) => void,
    onDone: (err?: string) => void
  ): void {
    this.stopStream(streamId);

    let spawnCmd = cmd;
    let spawnArgs = args;
    if (this.isWindows() && (cmd === 'colima' || this.hasWSL())) {
      const envPrefix = Object.entries(extraEnv)
        .map(([k, v]) => `${k}=${shellQuote(v)}`)
        .join(' ');
      const full = `${envPrefix ? envPrefix + ' ' : ''}${shellQuote(cmd)} ${args.map(shellQuote).join(' ')}`;
      spawnCmd = 'wsl.exe';
      spawnArgs = ['--', 'sh', '-lc', `PATH="$HOME/.local/bin:/usr/local/bin:/opt/homebrew/bin:$PATH" ${full}`];
    } else {
      const resolved = this.resolveLocalBin(cmd);
      if (resolved) spawnCmd = resolved;
    }

    const child = spawn(spawnCmd, spawnArgs, {
      env: getEnrichedEnv(extraEnv),
      stdio: ['ignore', 'pipe', 'pipe']
    });
    this.activeStreams.set(streamId, child);

    let buf = '';
    const recent: string[] = [];
    const handleChunk = (chunk: Buffer) => {
      buf += chunk.toString('utf8');
      const lines = buf.split(/\r?\n/);
      buf = lines.pop() ?? '';
      for (const l of lines) {
        recent.push(l);
        if (recent.length > 15) recent.shift();
        onLine(l);
      }
    };

    child.stdout?.on('data', handleChunk);
    child.stderr?.on('data', handleChunk);
    child.on('error', (err) => {
      this.activeStreams.delete(streamId);
      onDone(err.message);
    });
    child.on('close', (code) => {
      if (buf) onLine(buf);
      this.activeStreams.delete(streamId);
      if (code === 0 || code === null) {
        onDone();
      } else {
        onDone(recent.slice(-4).join('\n') || `${cmd} exited with code ${code}`);
      }
    });
  }

  stopStream(streamId: string): void {
    const existing = this.activeStreams.get(streamId);
    if (existing) {
      existing.kill('SIGTERM');
      this.activeStreams.delete(streamId);
    }
  }

  startMachineStream(
    streamId: string,
    kind: 'start' | 'stop' | 'restart' | 'delete' | 'apply',
    payload: { profile: string; config?: ColimaMachineConfig },
    onLine: (line: string) => void,
    onDone: (err?: string) => void
  ): void {
    if (kind === 'apply' && payload.config) {
      const args = buildColimaStartArgs(payload.config);
      this.startStream(streamId, 'colima', args, {}, onLine, onDone);
      return;
    }
    const map: Record<string, string[]> = {
      start: ['start', '-p', payload.profile],
      stop: ['stop', '-p', payload.profile],
      restart: ['restart', '-p', payload.profile],
      delete: ['delete', '-p', payload.profile, '--force']
    };
    this.startStream(streamId, 'colima', map[kind], {}, onLine, onDone);
  }

  createShellSession(
    sessionId: string,
    mode: 'container' | 'colima',
    target: string,
    dockerHost: string | null | undefined,
    onData: (chunk: string) => void,
    onExit: (code: number) => void
  ): void {
    this.killShellSession(sessionId);

    const innerCmd =
      mode === 'container'
        ? `${dockerHost ? `DOCKER_HOST=${shellQuote(dockerHost)} ` : ''}docker exec -it ${shellQuote(target)} /bin/sh -c 'if command -v bash >/dev/null 2>&1; then exec bash; else exec sh; fi'`
        : `colima ssh -p ${shellQuote(target)}`;

    let cmd: string;
    let args: string[];

    if (process.platform === 'darwin') {
      cmd = '/usr/bin/script';
      args = ['-q', '/dev/null', '/bin/sh', '-c', `PATH="/opt/homebrew/bin:/usr/local/bin:$PATH" ${innerCmd}`];
    } else if (process.platform === 'linux') {
      cmd = 'script';
      args = ['-qefc', `PATH="$HOME/.local/bin:/usr/local/bin:$PATH" ${innerCmd}`, '/dev/null'];
    } else {
      // Windows WSL2 PTY wrapper
      cmd = 'wsl.exe';
      args = ['--', 'script', '-qefc', `PATH="$HOME/.local/bin:/usr/local/bin:$PATH" ${innerCmd}`, '/dev/null'];
    }

    const child = spawn(cmd, args, {
      env: getEnrichedEnv({ TERM: 'xterm-256color' }),
      stdio: ['pipe', 'pipe', 'pipe']
    });
    this.activeShells.set(sessionId, child);

    child.stdout?.on('data', (d) => onData(d.toString('utf8')));
    child.stderr?.on('data', (d) => onData(d.toString('utf8')));
    child.on('error', (err) => {
      onData(`\r\n[Shell error: ${err.message}]\r\n`);
      onExit(1);
    });
    child.on('close', (code) => {
      this.activeShells.delete(sessionId);
      onExit(code ?? 0);
    });
  }

  writeShellSession(sessionId: string, data: string): void {
    const child = this.activeShells.get(sessionId);
    if (child?.stdin?.writable) {
      child.stdin.write(data);
    }
  }

  killShellSession(sessionId: string): void {
    const child = this.activeShells.get(sessionId);
    if (child) {
      child.kill('SIGTERM');
      this.activeShells.delete(sessionId);
    }
  }

  cleanupAll(): void {
    for (const id of Array.from(this.activeStreams.keys())) this.stopStream(id);
    for (const id of Array.from(this.activeShells.keys())) this.killShellSession(id);
  }
}
