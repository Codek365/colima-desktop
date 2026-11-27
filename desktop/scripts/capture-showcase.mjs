import { app, BrowserWindow, ipcMain } from 'electron';
import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const desktopDir = path.resolve(__dirname, '..');
const outDir = path.resolve(desktopDir, '../docs/assets');
fs.mkdirSync(outDir, { recursive: true });

// Copy app icon into docs/assets/icon.png
fs.copyFileSync(path.join(desktopDir, 'build', 'icon.png'), path.join(outDir, 'icon.png'));

const demoContainers = [
  {
    id: 'c101a001',
    name: 'commerce-api-1',
    image: 'ghcr.io/colima-demo/commerce-api:2.4.0',
    command: 'node dist/server.js',
    createdAt: '2026-11-27 09:14:00',
    state: 'running',
    status: 'Up 4 hours (healthy)',
    healthStatus: 'healthy',
    ports: [
      {
        id: '0.0.0.0:8080->8080/tcp',
        hostIP: '0.0.0.0',
        hostPort: 8080,
        containerPort: 8080,
        proto: 'tcp',
        isPublished: true,
        displayBadge: ':8080/tcp',
        isLikelyHTTP: true,
        localhostURL: 'http://localhost:8080'
      }
    ],
    labels: {
      'com.docker.compose.project': 'commerce-core',
      'com.docker.compose.service': 'api'
    },
    runningFor: '4 hours ago',
    mountsSummary: 'commerce_uploads',
    networksSummary: 'commerce-core_default',
    composeProject: 'commerce-core',
    composeService: 'api',
    composeWorkingDir: '/workspace/commerce-core'
  },
  {
    id: 'c101a002',
    name: 'commerce-postgres-1',
    image: 'postgres:17-alpine',
    command: 'docker-entrypoint.sh postgres',
    createdAt: '2026-11-27 09:14:00',
    state: 'running',
    status: 'Up 4 hours (healthy)',
    healthStatus: 'healthy',
    ports: [
      {
        id: '127.0.0.1:5432->5432/tcp',
        hostIP: '127.0.0.1',
        hostPort: 5432,
        containerPort: 5432,
        proto: 'tcp',
        isPublished: true,
        displayBadge: ':5432/tcp',
        isLikelyHTTP: false,
        localhostURL: 'http://localhost:5432'
      }
    ],
    labels: {
      'com.docker.compose.project': 'commerce-core',
      'com.docker.compose.service': 'postgres'
    },
    runningFor: '4 hours ago',
    mountsSummary: 'commerce_pgdata',
    networksSummary: 'commerce-core_default',
    composeProject: 'commerce-core',
    composeService: 'postgres',
    composeWorkingDir: '/workspace/commerce-core'
  },
  {
    id: 'c101a003',
    name: 'commerce-redis-1',
    image: 'redis:7.4-alpine',
    command: 'redis-server --appendonly yes',
    createdAt: '2026-11-27 09:14:00',
    state: 'running',
    status: 'Up 4 hours (healthy)',
    healthStatus: 'healthy',
    ports: [
      {
        id: '127.0.0.1:6379->6379/tcp',
        hostIP: '127.0.0.1',
        hostPort: 6379,
        containerPort: 6379,
        proto: 'tcp',
        isPublished: true,
        displayBadge: ':6379/tcp',
        isLikelyHTTP: false,
        localhostURL: 'http://localhost:6379'
      }
    ],
    labels: {
      'com.docker.compose.project': 'commerce-core',
      'com.docker.compose.service': 'redis'
    },
    runningFor: '4 hours ago',
    mountsSummary: 'commerce_redis',
    networksSummary: 'commerce-core_default',
    composeProject: 'commerce-core',
    composeService: 'redis',
    composeWorkingDir: '/workspace/commerce-core'
  },
  {
    id: 'c101a004',
    name: 'commerce-worker-1',
    image: 'python:3.12-slim',
    command: 'celery -A tasks worker -l info',
    createdAt: '2026-11-27 09:14:00',
    state: 'running',
    status: 'Up 4 hours',
    healthStatus: 'none',
    ports: [],
    labels: {
      'com.docker.compose.project': 'commerce-core',
      'com.docker.compose.service': 'worker'
    },
    runningFor: '4 hours ago',
    mountsSummary: '',
    networksSummary: 'commerce-core_default',
    composeProject: 'commerce-core',
    composeService: 'worker',
    composeWorkingDir: '/workspace/commerce-core'
  },
  {
    id: 'c202b001',
    name: 'edge-nginx-1',
    image: 'nginx:1.27-alpine',
    command: 'nginx -g "daemon off;"',
    createdAt: '2026-11-27 10:02:00',
    state: 'running',
    status: 'Up 3 hours (healthy)',
    healthStatus: 'healthy',
    ports: [
      {
        id: '0.0.0.0:3000->80/tcp',
        hostIP: '0.0.0.0',
        hostPort: 3000,
        containerPort: 80,
        proto: 'tcp',
        isPublished: true,
        displayBadge: ':3000 → 80',
        isLikelyHTTP: true,
        localhostURL: 'http://localhost:3000'
      }
    ],
    labels: {
      'com.docker.compose.project': 'edge-proxy',
      'com.docker.compose.service': 'gateway'
    },
    runningFor: '3 hours ago',
    mountsSummary: '',
    networksSummary: 'edge-proxy_default',
    composeProject: 'edge-proxy',
    composeService: 'gateway',
    composeWorkingDir: '/workspace/edge-proxy'
  },
  {
    id: 'c202b002',
    name: 'edge-tunnel-1',
    image: 'cloudflare/cloudflared:latest',
    command: 'cloudflared tunnel run',
    createdAt: '2026-11-27 10:02:00',
    state: 'exited',
    status: 'Exited (0) 42 minutes ago',
    healthStatus: 'none',
    ports: [],
    labels: {
      'com.docker.compose.project': 'edge-proxy',
      'com.docker.compose.service': 'tunnel'
    },
    runningFor: '3 hours ago',
    mountsSummary: '',
    networksSummary: 'edge-proxy_default',
    composeProject: 'edge-proxy',
    composeService: 'tunnel',
    composeWorkingDir: '/workspace/edge-proxy'
  },
  {
    id: 'c303c001',
    name: 'storefront-web',
    image: 'node:22-alpine',
    command: 'npm run start',
    createdAt: '2026-11-27 11:20:00',
    state: 'running',
    status: 'Up 2 hours',
    healthStatus: 'none',
    ports: [
      {
        id: '127.0.0.1:4321->4321/tcp',
        hostIP: '127.0.0.1',
        hostPort: 4321,
        containerPort: 4321,
        proto: 'tcp',
        isPublished: true,
        displayBadge: ':4321/tcp',
        isLikelyHTTP: true,
        localhostURL: 'http://localhost:4321'
      }
    ],
    labels: {},
    runningFor: '2 hours ago',
    mountsSummary: '',
    networksSummary: 'bridge'
  }
];

const demoImages = [
  {
    id: 'img-1',
    imageID: 'sha256:9f82b1c409e2',
    repository: 'ghcr.io/colima-demo/commerce-api',
    tag: '2.4.0',
    displayReference: 'ghcr.io/colima-demo/commerce-api:2.4.0',
    size: '284MB',
    createdSince: '4 hours ago',
    createdAt: '2026-11-27 09:10:00',
    containersCount: 1,
    isInUse: true
  },
  {
    id: 'img-2',
    imageID: 'sha256:c69930380214',
    repository: 'postgres',
    tag: '17-alpine',
    displayReference: 'postgres:17-alpine',
    size: '268MB',
    createdSince: '2 days ago',
    createdAt: '2026-11-25 14:20:00',
    containersCount: 1,
    isInUse: true
  },
  {
    id: 'img-3',
    imageID: 'sha256:41aa78be3910',
    repository: 'redis',
    tag: '7.4-alpine',
    displayReference: 'redis:7.4-alpine',
    size: '41.2MB',
    createdSince: '3 days ago',
    createdAt: '2026-11-24 11:00:00',
    containersCount: 1,
    isInUse: true
  },
  {
    id: 'img-4',
    imageID: 'sha256:65645c7bb6a0',
    repository: 'nginx',
    tag: '1.27-alpine',
    displayReference: 'nginx:1.27-alpine',
    size: '47.1MB',
    createdSince: '5 days ago',
    createdAt: '2026-11-22 18:10:00',
    containersCount: 1,
    isInUse: true
  },
  {
    id: 'img-5',
    imageID: 'sha256:d3b910e4a120',
    repository: 'python',
    tag: '3.12-slim',
    displayReference: 'python:3.12-slim',
    size: '132MB',
    createdSince: '1 week ago',
    createdAt: '2026-11-20 08:40:00',
    containersCount: 1,
    isInUse: true
  },
  {
    id: 'img-6',
    imageID: 'sha256:8e41aa01b922',
    repository: 'node',
    tag: '22-alpine',
    displayReference: 'node:22-alpine',
    size: '148MB',
    createdSince: '2 weeks ago',
    createdAt: '2026-11-13 16:00:00',
    containersCount: 1,
    isInUse: true
  }
];

const demoLogs = [
  '2026-11-27T17:10:01Z [info] commerce-api v2.4.0 booting on :8080 (runtime=docker, arch=arm64)',
  '2026-11-27T17:10:01Z [info] connected to postgres://postgres:5432/commerce (pool=16, tls=disable)',
  '2026-11-27T17:10:01Z [info] connected to redis://redis:6379/0 (latency=0.31ms)',
  '2026-11-27T17:10:02Z [info] mounted 14 routes (/v1/catalog, /v1/checkout, /v1/orders, /healthz)',
  '2026-11-27T17:12:18Z [http] GET /healthz 200 OK 1.4ms',
  '2026-11-27T17:14:42Z [http] GET /v1/catalog?category=containers 200 OK 4.8ms',
  '2026-11-27T17:15:09Z [http] POST /v1/orders 201 Created 11.2ms',
  '2026-11-27T17:16:33Z [queue] dispatched job order.receipt#9481 -> commerce-worker-1',
  '2026-11-27T17:18:02Z [http] GET /v1/orders/9481 200 OK 2.1ms',
  '2026-11-27T17:20:00Z [health] readiness probe passed (postgres=ok, redis=ok)'
];

const demoYAML = `cpu: 4
disk: 60
memory: 8
arch: aarch64
runtime: docker
vmType: vz
mountType: virtiofs
kubernetes:
  enabled: true
  version: v1.35.0+k3s1
network:
  address: true
`;

function registerMockIPC() {
  ipcMain.handle('runtime:fastState', () => ({
    platform: 'darwin',
    arch: 'arm64',
    hasColima: true,
    hasDocker: true,
    hasWSL: false,
    profiles: [
      {
        name: 'default',
        status: 'Running',
        arch: 'aarch64',
        cpus: 4,
        memory: 8 * 1073741824,
        disk: 60 * 1073741824,
        runtime: 'docker',
        address: '192.168.106.2'
      },
      {
        name: 'k8s-dev',
        status: 'Stopped',
        arch: 'aarch64',
        cpus: 4,
        memory: 6 * 1073741824,
        disk: 40 * 1073741824,
        runtime: 'containerd'
      }
    ],
    activeProfileName: 'default',
    activeStatus: {
      display_name: 'colima',
      driver: 'macOS Virtualization.Framework',
      arch: 'aarch64',
      runtime: 'docker',
      mount_type: 'virtiofs',
      docker_socket: 'unix:///Users/developer/.colima/default/docker.sock',
      kubernetes: true,
      cpu: 4,
      memory: 8 * 1073741824,
      disk: 60 * 1073741824
    },
    containers: demoContainers,
    stacks: [],
    standaloneContainers: []
  }));

  ipcMain.handle('runtime:resources', () => ({
    images: demoImages,
    volumes: [
      {
        name: 'commerce_pgdata',
        driver: 'local',
        scope: 'local',
        mountpoint: '/var/lib/docker/volumes/commerce_pgdata/_data',
        labels: { 'com.docker.compose.project': 'commerce-core' },
        composeProject: 'commerce-core',
        isAnonymous: false
      },
      {
        name: 'commerce_redis',
        driver: 'local',
        scope: 'local',
        mountpoint: '/var/lib/docker/volumes/commerce_redis/_data',
        labels: { 'com.docker.compose.project': 'commerce-core' },
        composeProject: 'commerce-core',
        isAnonymous: false
      }
    ],
    networks: [
      {
        id: 'net-commerce',
        name: 'commerce-core_default',
        driver: 'bridge',
        scope: 'local',
        ipv4: true,
        ipv6: false,
        isInternal: false,
        createdAt: '2026-11-27',
        labels: { 'com.docker.compose.project': 'commerce-core' },
        isBuiltIn: false,
        composeProject: 'commerce-core'
      },
      {
        id: 'net-bridge',
        name: 'bridge',
        driver: 'bridge',
        scope: 'local',
        ipv4: true,
        ipv6: false,
        isInternal: false,
        createdAt: '2026-11-27',
        labels: {},
        isBuiltIn: true
      }
    ],
    diskUsage: [],
    reclaimableSummary: '2.48 GB'
  }));

  let tick = 0;
  ipcMain.handle('runtime:liveMetrics', () => {
    tick += 1;
    const wave = (base, amp) => Number((base + Math.sin(tick * 0.9) * amp).toFixed(2));
    return {
      vmStats: {
        load1: 0.72,
        load5: 0.64,
        load15: 0.58,
        cpuCores: 4,
        memTotalBytes: 8 * 1073741824,
        memUsedBytes: Math.round(2.9 * 1073741824),
        diskTotalBytes: 60 * 1073741824,
        diskUsedBytes: Math.round(14.2 * 1073741824)
      },
      stats: [
        {
          id: 'c101a001',
          name: 'commerce-api-1',
          cpuPercent: wave(14.8, 4.2),
          memUsageText: '184MiB / 8GiB',
          memPercent: wave(18.4, 1.8),
          netIO: '48.2MB / 19.6MB',
          blockIO: '12.4MB / 3.1MB',
          pids: 14
        },
        {
          id: 'c101a002',
          name: 'commerce-postgres-1',
          cpuPercent: wave(3.4, 0.9),
          memUsageText: '312MiB / 8GiB',
          memPercent: 3.9,
          netIO: '14.8MB / 28.4MB',
          blockIO: '190MB / 44.2MB',
          pids: 11
        },
        {
          id: 'c101a003',
          name: 'commerce-redis-1',
          cpuPercent: wave(1.1, 0.4),
          memUsageText: '38.4MiB / 8GiB',
          memPercent: 0.48,
          netIO: '9.2MB / 8.9MB',
          blockIO: '4.0MB / 12.1MB',
          pids: 6
        },
        {
          id: 'c101a004',
          name: 'commerce-worker-1',
          cpuPercent: wave(6.2, 1.5),
          memUsageText: '142MiB / 8GiB',
          memPercent: 1.77,
          netIO: '5.1MB / 3.4MB',
          blockIO: '8.2MB / 1.4MB',
          pids: 8
        },
        {
          id: 'c202b001',
          name: 'edge-nginx-1',
          cpuPercent: 0.42,
          memUsageText: '18.2MiB / 8GiB',
          memPercent: 0.23,
          netIO: '62.1MB / 61.9MB',
          blockIO: '2.1MB / 0B',
          pids: 5
        },
        {
          id: 'c303c001',
          name: 'storefront-web',
          cpuPercent: wave(4.5, 1.1),
          memUsageText: '118MiB / 8GiB',
          memPercent: 1.48,
          netIO: '22.7MB / 18.9MB',
          blockIO: '34.5MB / 0B',
          pids: 10
        }
      ]
    };
  });

  ipcMain.handle('image:history', () => [
    { layerID: 'sha256:a1', createdBy: 'CMD ["node", "dist/server.js"]', createdSince: '4 hours ago', size: '0B', comment: '' },
    { layerID: 'sha256:a2', createdBy: 'COPY --from=builder /app/dist ./dist', createdSince: '4 hours ago', size: '24.6MB', comment: '' },
    { layerID: 'sha256:a3', createdBy: 'RUN npm ci --omit=dev', createdSince: '4 hours ago', size: '112MB', comment: '' },
    { layerID: 'sha256:a4', createdBy: 'FROM node:22-alpine', createdSince: '2 weeks ago', size: '147.4MB', comment: '' }
  ]);

  ipcMain.handle('machine:readYAML', () => demoYAML);

  ipcMain.handle('stream:start', (event, p) => {
    if (p.streamId === 'container-logs') {
      setTimeout(() => {
        for (const line of demoLogs) {
          event.sender.send('stream:line', { streamId: p.streamId, line });
        }
      }, 60);
    }
  });
  ipcMain.handle('stream:stop', () => {});
  ipcMain.handle('container:inspect', () => ({}));
  ipcMain.handle('container:files', () => []);
  ipcMain.handle('container:action', () => {});
  ipcMain.handle('network:inspect', () => ({}));
}

async function captureOGCard() {
  const iconB64 = fs.readFileSync(path.join(desktopDir, 'build', 'icon.png')).toString('base64');
  const ogWin = new BrowserWindow({
    width: 1200,
    height: 630,
    show: false,
    frame: false,
    backgroundColor: '#0B0E16',
    webPreferences: { offscreen: true }
  });

  const html = `<!doctype html>
  <html><head><meta charset="utf-8"><style>
  * { box-sizing: border-box; margin: 0; padding: 0; font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif; }
  body {
    width: 1200px; height: 630px; overflow: hidden; color: #F1F5F9;
    background: radial-gradient(circle at 80% 25%, rgba(16,185,129,0.22), transparent 45%),
                radial-gradient(circle at 18% 85%, rgba(99,102,241,0.24), transparent 50%),
                #0B0E16;
    display: flex; flex-direction: column; justify-content: space-between; padding: 56px 64px;
    border: 1px solid rgba(255,255,255,0.08);
  }
  .top { display: flex; align-items: center; gap: 18px; }
  .icon { width: 64px; height: 64px; border-radius: 16px; }
  .brand { font-size: 26px; font-weight: 700; letter-spacing: -0.02em; }
  .pill { margin-left: auto; border: 1px solid rgba(16,185,129,0.4); background: rgba(16,185,129,0.14); color: #34D399; padding: 8px 18px; border-radius: 999px; font-size: 16px; font-weight: 600; }
  h1 { font-size: 62px; line-height: 1.08; letter-spacing: -0.03em; max-width: 960px; margin-bottom: 20px; }
  .accent { color: #34D399; }
  p { font-size: 24px; line-height: 1.45; color: #94A3B8; max-width: 900px; }
  .chips { display: flex; gap: 14px; margin-top: 28px; }
  .chip { background: #161C2C; border: 1px solid rgba(255,255,255,0.12); padding: 10px 18px; border-radius: 10px; font-size: 17px; font-weight: 600; color: #E2E8F0; }
  .foot { display: flex; justify-content: space-between; align-items: center; border-top: 1px solid rgba(255,255,255,0.1); padding-top: 22px; color: #94A3B8; font-size: 18px; font-family: ui-monospace, Menlo, monospace; }
  </style></head>
  <body>
    <div class="top">
      <img class="icon" src="data:image/png;base64,${iconB64}" />
      <span class="brand">Colima Desktop</span>
      <span class="pill">MIT License • Open Source</span>
    </div>
    <div>
      <h1>OrbStack-style desktop UI.<br><span class="accent">Powered by Colima & Docker.</span></h1>
      <p>Manage Compose stacks, live container logs, embedded terminals, image layers, and Colima VMs across macOS, Windows (WSL2), and Linux.</p>
      <div class="chips">
        <div class="chip">macOS Apple Silicon & Intel</div>
        <div class="chip">Windows x64 & ARM64</div>
        <div class="chip">Linux x64 & ARM64</div>
      </div>
    </div>
    <div class="foot">
      <span>github.com/Codek365/colima-desktop</span>
      <span>v1.0.0 • Native SwiftUI + Cross-Platform</span>
    </div>
  </body></html>`;

  await ogWin.loadURL(`data:text/html;charset=utf-8,${encodeURIComponent(html)}`);
  await new Promise((r) => setTimeout(r, 250));
  const img = await ogWin.webContents.capturePage();
  fs.writeFileSync(path.join(outDir, 'og-card.png'), img.toPNG());
  ogWin.destroy();
}

async function run() {
  app.on('window-all-closed', (e) => {
    e.preventDefault();
  });
  await app.whenReady();
  registerMockIPC();

  await captureOGCard();

  const distDir = path.join(desktopDir, 'dist');
  const mimeTypes = {
    '.html': 'text/html; charset=utf-8',
    '.js': 'application/javascript; charset=utf-8',
    '.css': 'text/css; charset=utf-8',
    '.png': 'image/png',
    '.svg': 'image/svg+xml'
  };
  const server = http.createServer((req, res) => {
    const reqPath = (req.url || '/').split('?')[0];
    const rel = reqPath === '/' ? 'index.html' : reqPath.replace(/^\/+/, '');
    const fullPath = path.join(distDir, rel);
    if (!fs.existsSync(fullPath) || fs.statSync(fullPath).isDirectory()) {
      res.writeHead(404);
      res.end('Not found');
      return;
    }
    const ext = path.extname(fullPath);
    res.writeHead(200, { 'Content-Type': mimeTypes[ext] || 'application/octet-stream' });
    fs.createReadStream(fullPath).pipe(res);
  });
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  const { port } = server.address();

  const win = new BrowserWindow({
    width: 1240,
    height: 780,
    show: false,
    frame: true,
    backgroundColor: '#0E111A',
    webPreferences: {
      preload: path.join(desktopDir, 'dist-electron', 'preload.js'),
      contextIsolation: true,
      nodeIntegration: false,
      offscreen: true
    }
  });

  await win.loadURL(`http://127.0.0.1:${port}/`);
  await new Promise((r) => setTimeout(r, 900));

  // Trigger extra live metric polls so sparklines show rich curves
  await win.webContents.executeJavaScript(`
    (async () => {
      const btns = Array.from(document.querySelectorAll('button'));
      const refreshBtn = btns.find((b) => b.getAttribute('title') === 'Refresh');
      for (let i = 0; i < 12; i++) {
        if (refreshBtn) refreshBtn.click();
        await new Promise((r) => setTimeout(r, 40));
      }
    })();
  `);
  await new Promise((r) => setTimeout(r, 350));

  // 1. Containers + Logs
  let shot = await win.webContents.capturePage();
  fs.writeFileSync(path.join(outDir, 'showcase-containers.png'), shot.toPNG());

  // 2. Stats Tab (sparklines)
  await win.webContents.executeJavaScript(`
    (() => {
      const btn = Array.from(document.querySelectorAll('button')).find((b) => b.textContent?.trim() === 'Stats');
      if (btn) btn.click();
    })();
  `);
  await new Promise((r) => setTimeout(r, 350));
  shot = await win.webContents.capturePage();
  fs.writeFileSync(path.join(outDir, 'showcase-stats.png'), shot.toPNG());

  // 3. Images section
  await win.webContents.executeJavaScript(`
    (() => {
      const btn = Array.from(document.querySelectorAll('nav button')).find((b) => b.textContent?.includes('Images'));
      if (btn) btn.click();
    })();
  `);
  await new Promise((r) => setTimeout(r, 400));
  shot = await win.webContents.capturePage();
  fs.writeFileSync(path.join(outDir, 'showcase-images.png'), shot.toPNG());

  // 4. Machines section (Config YAML tab)
  await win.webContents.executeJavaScript(`
    (() => {
      const btn = Array.from(document.querySelectorAll('nav button')).find((b) => b.textContent?.includes('Machines'));
      if (btn) btn.click();
    })();
  `);
  await new Promise((r) => setTimeout(r, 250));
  await win.webContents.executeJavaScript(`
    (() => {
      const tab = Array.from(document.querySelectorAll('button')).find((b) => b.textContent?.trim() === 'Config YAML');
      if (tab) tab.click();
    })();
  `);
  await new Promise((r) => setTimeout(r, 350));
  shot = await win.webContents.capturePage();
  fs.writeFileSync(path.join(outDir, 'showcase-machines.png'), shot.toPNG());

  win.destroy();
  server.close();
  console.log('Captured showcase assets:', fs.readdirSync(outDir).join(', '));
  app.quit();
}

run().catch((err) => {
  console.error(err);
  process.exit(1);
});
