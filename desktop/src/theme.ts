export type WorkloadKind =
  | 'postgres'
  | 'mysql'
  | 'redis'
  | 'proxy'
  | 'cloudflared'
  | 'python'
  | 'web'
  | 'mongo'
  | 'linux'
  | 'generic';

export interface WorkloadStyle {
  kind: WorkloadKind;
  gradient: string;
  accentHex: string;
  badgeClass: string;
}

export function resolveWorkloadStyle(image: string, name: string): WorkloadStyle {
  const key = `${image.toLowerCase()} ${name.toLowerCase()}`;

  if (key.includes('postgres') || key.includes('postgis') || key.includes('-pg') || key.endsWith('pg')) {
    return {
      kind: 'postgres',
      gradient: 'from-blue-500 to-indigo-700',
      accentHex: '#3B82F6',
      badgeClass: 'bg-blue-500/15 text-blue-400 border-blue-500/30'
    };
  }
  if (key.includes('mysql') || key.includes('mariadb')) {
    return {
      kind: 'mysql',
      gradient: 'from-cyan-500 to-amber-500',
      accentHex: '#06B6D4',
      badgeClass: 'bg-cyan-500/15 text-cyan-400 border-cyan-500/30'
    };
  }
  if (key.includes('redis') || key.includes('valkey') || key.includes('memcached')) {
    return {
      kind: 'redis',
      gradient: 'from-rose-500 to-red-700',
      accentHex: '#F43F5E',
      badgeClass: 'bg-rose-500/15 text-rose-400 border-rose-500/30'
    };
  }
  if (
    key.includes('nginx') ||
    key.includes('caddy') ||
    key.includes('traefik') ||
    key.includes('gateway') ||
    key.includes('proxy')
  ) {
    return {
      kind: 'proxy',
      gradient: 'from-emerald-400 to-teal-700',
      accentHex: '#10B981',
      badgeClass: 'bg-emerald-500/15 text-emerald-400 border-emerald-500/30'
    };
  }
  if (key.includes('cloudflared') || key.includes('cloudflare')) {
    return {
      kind: 'cloudflared',
      gradient: 'from-amber-400 to-orange-600',
      accentHex: '#F59E0B',
      badgeClass: 'bg-amber-500/15 text-amber-400 border-amber-500/30'
    };
  }
  if (key.includes('python') || key.includes('django') || key.includes('fastapi') || key.includes('sync')) {
    return {
      kind: 'python',
      gradient: 'from-indigo-500 to-violet-600',
      accentHex: '#6366F1',
      badgeClass: 'bg-indigo-500/15 text-indigo-400 border-indigo-500/30'
    };
  }
  if (key.includes('node') || key.includes('bun') || key.includes('next') || key.includes('web') || key.includes('storefront')) {
    return {
      kind: 'web',
      gradient: 'from-cyan-400 to-blue-600',
      accentHex: '#06B6D4',
      badgeClass: 'bg-cyan-500/15 text-cyan-400 border-cyan-500/30'
    };
  }
  if (key.includes('mongo')) {
    return {
      kind: 'mongo',
      gradient: 'from-emerald-500 to-green-700',
      accentHex: '#10B981',
      badgeClass: 'bg-emerald-500/15 text-emerald-400 border-emerald-500/30'
    };
  }
  if (key.includes('ubuntu') || key.includes('debian') || key.includes('alpine') || key.includes('busybox')) {
    return {
      kind: 'linux',
      gradient: 'from-purple-500 to-indigo-700',
      accentHex: '#8B5CF6',
      badgeClass: 'bg-purple-500/15 text-purple-400 border-purple-500/30'
    };
  }

  const fallbacks: WorkloadStyle[] = [
    {
      kind: 'generic',
      gradient: 'from-indigo-500 to-purple-600',
      accentHex: '#6366F1',
      badgeClass: 'bg-indigo-500/15 text-indigo-400 border-indigo-500/30'
    },
    {
      kind: 'generic',
      gradient: 'from-cyan-500 to-blue-600',
      accentHex: '#06B6D4',
      badgeClass: 'bg-cyan-500/15 text-cyan-400 border-cyan-500/30'
    },
    {
      kind: 'generic',
      gradient: 'from-emerald-500 to-cyan-600',
      accentHex: '#10B981',
      badgeClass: 'bg-emerald-500/15 text-emerald-400 border-emerald-500/30'
    },
    {
      kind: 'generic',
      gradient: 'from-amber-500 to-rose-600',
      accentHex: '#F59E0B',
      badgeClass: 'bg-amber-500/15 text-amber-400 border-amber-500/30'
    }
  ];
  let hash = 0;
  for (let i = 0; i < key.length; i++) hash = (hash * 31 + key.charCodeAt(i)) | 0;
  return fallbacks[Math.abs(hash) % fallbacks.length];
}

export function formatGiB(bytes: number): string {
  if (!bytes || bytes <= 0) return '0 GiB';
  const gib = bytes / 1073741824;
  return gib >= 10 ? `${gib.toFixed(0)} GiB` : `${gib.toFixed(1)} GiB`;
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
  return `${v >= 10 || u === 0 ? v.toFixed(0) : v.toFixed(1)} ${units[u]}`;
}
