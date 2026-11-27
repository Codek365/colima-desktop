import {
  ColimaMachineConfig,
  ColimaVMStats,
  ComposeStackGroup,
  ContainerFileEntry,
  ContainerStatsSample,
  ContainerSummary,
  ImageSummary,
  NetworkSummary,
  PortMapping,
  VolumeSummary
} from './types';

export function decodeNDJSON<T = Record<string, unknown>>(text: string): T[] {
  const trimmed = (text || '').trim();
  if (!trimmed) return [];

  if (trimmed.startsWith('[')) {
    return JSON.parse(trimmed) as T[];
  }

  const results: T[] = [];
  for (const rawLine of trimmed.split(/\r?\n/)) {
    const line = rawLine.trim();
    if (!line || !line.startsWith('{')) continue;
    results.push(JSON.parse(line) as T);
  }
  return results;
}

export function parseDockerLabels(raw: string): Record<string, string> {
  const trimmed = (raw || '').trim();
  if (!trimmed) return {};
  const parts = trimmed.split(/,(?=[A-Za-z0-9][A-Za-z0-9._/-]*=)/);
  const out: Record<string, string> = {};
  for (const part of parts) {
    const eq = part.indexOf('=');
    if (eq <= 0) continue;
    const key = part.slice(0, eq).trim();
    const val = part.slice(eq + 1);
    if (key) out[key] = val;
  }
  return out;
}

const NON_HTTP_PORTS = new Set([
  22, 25, 53, 389, 636, 1433, 1521, 3306, 3307, 5432, 5433, 5672, 6379, 6380, 9200, 11211, 27017, 33060
]);

function isLikelyHTTPPort(hostPort: number | undefined, containerPort: number, proto: string): boolean {
  if (proto.toLowerCase() !== 'tcp' || hostPort === undefined) return false;
  if (NON_HTTP_PORTS.has(hostPort) || NON_HTTP_PORTS.has(containerPort)) return false;
  if (hostPort === 80 || hostPort === 443 || containerPort === 80 || containerPort === 443) return true;
  const ranges: Array<[number, number]> = [
    [3000, 3999],
    [4000, 4999],
    [5000, 5199],
    [8000, 8999],
    [9000, 9099]
  ];
  return ranges.some(([lo, hi]) => (hostPort >= lo && hostPort <= hi) || (containerPort >= lo && containerPort <= hi));
}

export function parsePortMappings(raw: string): PortMapping[] {
  const trimmed = (raw || '').trim();
  if (!trimmed) return [];

  const parsed: PortMapping[] = [];
  const seenPublished = new Set<string>();
  const seenUnpublished = new Set<string>();

  for (const piece of trimmed.split(',')) {
    const item = piece.trim();
    if (!item) continue;

    const slashIdx = item.indexOf('/');
    const endpoint = slashIdx >= 0 ? item.slice(0, slashIdx) : item;
    const proto = slashIdx >= 0 ? item.slice(slashIdx + 1) : 'tcp';

    const arrowIdx = endpoint.indexOf('->');
    if (arrowIdx >= 0) {
      const hostSide = endpoint.slice(0, arrowIdx);
      const containerSide = endpoint.slice(arrowIdx + 2);
      const cPort = parseInt(containerSide.split('-')[0], 10);
      if (Number.isNaN(cPort)) continue;

      const lastColon = hostSide.lastIndexOf(':');
      let hostIP: string | undefined;
      let hostPort: number | undefined;
      if (lastColon >= 0) {
        hostIP = hostSide.slice(0, lastColon);
        const p = parseInt(hostSide.slice(lastColon + 1).split('-')[0], 10);
        if (!Number.isNaN(p)) hostPort = p;
      } else {
        const p = parseInt(hostSide, 10);
        if (!Number.isNaN(p)) hostPort = p;
      }

      const key = `${hostPort ?? -1}->${cPort}/${proto}`;
      if (seenPublished.has(key)) continue;
      seenPublished.add(key);

      const likelyHTTP = isLikelyHTTPPort(hostPort, cPort, proto);
      const scheme = hostPort === 443 || cPort === 443 ? 'https' : 'http';
      parsed.push({
        id: `${hostIP ?? ''}:${key}`,
        hostIP,
        hostPort,
        containerPort: cPort,
        proto,
        isPublished: hostPort !== undefined,
        displayBadge:
          hostPort !== undefined
            ? hostPort === cPort
              ? `:${hostPort}/${proto}`
              : `:${hostPort} → ${cPort}`
            : `${cPort}/${proto}`,
        isLikelyHTTP: likelyHTTP,
        localhostURL: hostPort !== undefined ? `${scheme}://localhost:${hostPort}` : undefined
      });
    } else {
      const cPort = parseInt(endpoint.split('-')[0], 10);
      if (Number.isNaN(cPort)) continue;
      const key = `${cPort}/${proto}`;
      if (seenUnpublished.has(key)) continue;
      seenUnpublished.add(key);
      parsed.push({
        id: key,
        containerPort: cPort,
        proto,
        isPublished: false,
        displayBadge: `${cPort}/${proto}`,
        isLikelyHTTP: false
      });
    }
  }

  return parsed.sort((a, b) => {
    if (a.isPublished !== b.isPublished) return a.isPublished ? -1 : 1;
    return (a.hostPort ?? a.containerPort) - (b.hostPort ?? b.containerPort);
  });
}

export function normalizeContainerRow(raw: Record<string, string>): ContainerSummary {
  const namesRaw = raw.Names || '';
  const primaryName = (namesRaw.split(',')[0] || namesRaw).replace(/^\//, '');
  const labels = parseDockerLabels(raw.Labels || '');
  const composeProject = labels['com.docker.compose.project']?.trim() || undefined;
  const composeService = labels['com.docker.compose.service']?.trim() || undefined;
  const composeWorkingDir = labels['com.docker.compose.project.working_dir']?.trim() || undefined;

  return {
    id: raw.ID || primaryName,
    name: primaryName,
    image: raw.Image || '',
    command: raw.Command || '',
    createdAt: raw.CreatedAt || '',
    state: (raw.State || 'unknown').toLowerCase(),
    status: raw.Status || '',
    healthStatus: (raw.HealthStatus || 'none').toLowerCase(),
    ports: parsePortMappings(raw.Ports || ''),
    labels,
    runningFor: raw.RunningFor || '',
    mountsSummary: raw.Mounts || '',
    networksSummary: raw.Networks || '',
    composeProject,
    composeService,
    composeWorkingDir
  };
}

export function groupContainersByStack(containers: ContainerSummary[]): {
  stacks: ComposeStackGroup[];
  standalone: ContainerSummary[];
} {
  const byProject = new Map<string, ContainerSummary[]>();
  const standalone: ContainerSummary[] = [];

  for (const c of containers) {
    if (c.composeProject) {
      const arr = byProject.get(c.composeProject) || [];
      arr.push(c);
      byProject.set(c.composeProject, arr);
    } else {
      standalone.push(c);
    }
  }

  const stacks: ComposeStackGroup[] = Array.from(byProject.keys())
    .sort((a, b) => a.localeCompare(b))
    .map((name) => {
      const items = (byProject.get(name) || []).sort((a, b) => {
        if ((a.state === 'running') !== (b.state === 'running')) {
          return a.state === 'running' ? -1 : 1;
        }
        return (a.composeService || a.name).localeCompare(b.composeService || b.name);
      });
      return {
        name,
        workingDir: items.find((i) => i.composeWorkingDir)?.composeWorkingDir,
        containers: items,
        runningCount: items.filter((i) => i.state === 'running').length
      };
    });

  standalone.sort((a, b) => {
    if ((a.state === 'running') !== (b.state === 'running')) {
      return a.state === 'running' ? -1 : 1;
    }
    return a.name.localeCompare(b.name);
  });

  return { stacks, standalone };
}

export function parseStatsRow(raw: Record<string, string>): ContainerStatsSample {
  const parsePct = (v?: string) => parseFloat((v || '0').replace('%', '').trim()) || 0;
  return {
    id: raw.Container || raw.ID || '',
    name: raw.Name || raw.ID || '',
    cpuPercent: parsePct(raw.CPUPerc),
    memUsageText: raw.MemUsage || '0B / 0B',
    memPercent: parsePct(raw.MemPerc),
    netIO: raw.NetIO || '0B / 0B',
    blockIO: raw.BlockIO || '0B / 0B',
    pids: parseInt((raw.PIDs || '0').trim(), 10) || 0
  };
}

export function parseVMStats(raw: string): ColimaVMStats | null {
  const lines = (raw || '')
    .split(/\r?\n/)
    .map((l) => l.trim())
    .filter(Boolean);
  if (!lines.length) return null;

  let load1 = 0,
    load5 = 0,
    load15 = 0,
    cpuCores = 1;
  let memTotalKB = 0,
    memAvailKB = 0,
    memFreeKB = 0;
  let diskTotal = 0,
    diskUsed = 0;

  for (const line of lines) {
    if (line.startsWith('MemTotal:')) {
      memTotalKB = parseInt(line.replace(/\D+/g, ''), 10) || 0;
    } else if (line.startsWith('MemAvailable:')) {
      memAvailKB = parseInt(line.replace(/\D+/g, ''), 10) || 0;
    } else if (line.startsWith('MemFree:')) {
      memFreeKB = parseInt(line.replace(/\D+/g, ''), 10) || 0;
    } else if (line.startsWith('/dev/')) {
      const cols = line.split(/\s+/);
      if (cols.length >= 4) {
        diskTotal = parseInt(cols[1], 10) || diskTotal;
        diskUsed = parseInt(cols[2], 10) || diskUsed;
      }
    } else if (/^\d+$/.test(line)) {
      const n = parseInt(line, 10);
      if (n > 0 && n <= 256) cpuCores = n;
    } else {
      const parts = line.split(/\s+/);
      if (parts.length >= 5 && parts[3].includes('/')) {
        load1 = parseFloat(parts[0]) || 0;
        load5 = parseFloat(parts[1]) || 0;
        load15 = parseFloat(parts[2]) || 0;
      }
    }
  }

  const avail = memAvailKB > 0 ? memAvailKB : memFreeKB;
  return {
    load1,
    load5,
    load15,
    cpuCores,
    memTotalBytes: memTotalKB * 1024,
    memUsedBytes: Math.max(0, (memTotalKB - avail) * 1024),
    diskTotalBytes: diskTotal,
    diskUsedBytes: diskUsed
  };
}

export function normalizeImageRow(raw: Record<string, string>): ImageSummary {
  const repo = raw.Repository || '<none>';
  const tag = raw.Tag || '<none>';
  const imageID = raw.ID || '';
  const displayReference =
    repo === '<none>' && tag === '<none>'
      ? `<dangling> (${imageID.slice(0, 12)})`
      : tag && tag !== '<none>'
      ? `${repo}:${tag}`
      : repo;
  const containersCount = parseInt((raw.Containers || '0').trim(), 10) || 0;
  return {
    id: `${imageID}-${repo}-${tag}`,
    imageID,
    repository: repo,
    tag,
    displayReference,
    size: raw.Size || '0B',
    createdSince: raw.CreatedSince || '',
    createdAt: raw.CreatedAt || '',
    containersCount,
    isInUse: containersCount > 0
  };
}

export function normalizeVolumeRow(raw: Record<string, string>): VolumeSummary {
  const name = raw.Name || '';
  const labels = parseDockerLabels(raw.Labels || '');
  const isAnonymous = labels['com.docker.volume.anonymous'] !== undefined || /^[0-9a-f]{64}$/i.test(name);
  return {
    name,
    driver: raw.Driver || 'local',
    scope: raw.Scope || 'local',
    mountpoint: raw.Mountpoint || '',
    labels,
    composeProject: labels['com.docker.compose.project']?.trim() || undefined,
    isAnonymous
  };
}

export function normalizeNetworkRow(raw: Record<string, string>): NetworkSummary {
  const name = raw.Name || '';
  const labels = parseDockerLabels(raw.Labels || '');
  return {
    id: raw.ID || name,
    name,
    driver: raw.Driver || 'bridge',
    scope: raw.Scope || 'local',
    ipv4: (raw.IPv4 || 'true').toLowerCase() === 'true',
    ipv6: (raw.IPv6 || 'false').toLowerCase() === 'true',
    isInternal: (raw.Internal || 'false').toLowerCase() === 'true',
    createdAt: raw.CreatedAt || '',
    labels,
    isBuiltIn: name === 'bridge' || name === 'host' || name === 'none',
    composeProject: labels['com.docker.compose.project']?.trim() || undefined
  };
}

export function parseContainerLs(raw: string, parentDir: string): ContainerFileEntry[] {
  const parent = parentDir === '/' ? '/' : parentDir.replace(/\/+$/, '');
  const entries: ContainerFileEntry[] = [];

  for (const rawLine of (raw || '').split(/\r?\n/)) {
    const line = rawLine.trimEnd();
    if (!line || line.startsWith('total ')) continue;

    const match = line.match(/^(\S+)\s+\S+\s+\S+\s+\S+\s+(\d+)\s+(\S+\s+\S+\s+\S+)\s+(.+)$/);
    if (!match) continue;
    const [, permissions, sizeStr, modifiedText, rest] = match;
    let name = rest;
    const isDirectory = permissions.startsWith('d');
    const isSymlink = permissions.startsWith('l');
    let linkTarget: string | undefined;

    if (isSymlink && name.includes(' -> ')) {
      const idx = name.indexOf(' -> ');
      linkTarget = name.slice(idx + 4);
      name = name.slice(0, idx);
    }
    if (isDirectory && name.endsWith('/') && name.length > 1) {
      name = name.slice(0, -1);
    }
    if (!name || name === '.' || name === '..') continue;

    const fullPath = parent === '/' ? `/${name}` : `${parent}/${name}`;
    entries.push({
      name,
      path: fullPath,
      isDirectory,
      isSymlink,
      linkTarget,
      permissions,
      sizeBytes: parseInt(sizeStr, 10) || 0,
      modifiedText
    });
  }

  return entries.sort((a, b) => {
    if (a.isDirectory !== b.isDirectory) return a.isDirectory ? -1 : 1;
    return a.name.localeCompare(b.name);
  });
}

export function buildColimaStartArgs(config: ColimaMachineConfig): string[] {
  const trimmed = config.name.trim();
  const args = ['start'];
  if (trimmed && trimmed !== 'default') {
    args.push(trimmed);
  } else if (config.isExisting && trimmed === 'default') {
    args.push('default');
  }

  const disk = Math.max(config.minDiskGiB || 10, config.diskGiB);
  const memStr = Number.isInteger(config.memoryGiB) ? String(config.memoryGiB) : config.memoryGiB.toFixed(1);

  args.push('--cpus', String(Math.max(1, config.cpus)), '--memory', memStr, '--disk', String(disk), '--save-config');

  if (config.kubernetes) args.push('--kubernetes');

  if (!config.isExisting) {
    args.push('--arch', config.arch, '--runtime', config.runtime, '--vm-type', config.vmType, '--mount-type', config.mountType);
    if (config.networkAddress) args.push('--network-address');
  }

  return args;
}

export function parseHumanBytes(raw: string): number {
  const token = (raw || '').trim().split(/\s+/)[0] || '';
  const m = token.match(/^([\d.]+)([a-zA-Z]+)?$/);
  if (!m) return 0;
  const val = parseFloat(m[1]) || 0;
  const unit = (m[2] || 'b').toLowerCase();
  const table: Record<string, number> = {
    b: 1,
    kb: 1e3,
    kib: 1024,
    mb: 1e6,
    mib: 1048576,
    gb: 1e9,
    gib: 1073741824,
    tb: 1e12,
    tib: 1099511627776
  };
  return val * (table[unit] ?? 1);
}

export function formatBytes(bytes: number): string {
  if (!bytes || bytes <= 0) return '0 B';
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  let v = bytes;
  let u = 0;
  while (v >= 1024 && u < units.length - 1) {
    v /= 1024;
    u++;
  }
  return `${v >= 10 || u === 0 ? v.toFixed(0) : v.toFixed(2)} ${units[u]}`;
}

export function stripANSI(text: string): string {
  return (text || '')
    .replace(/\u001b\][^\u0007\u001b]*(?:\u0007|\u001b\\)/g, '')
    .replace(/\u001b\[[0-9;?]*[A-Za-z]/g, '');
}
