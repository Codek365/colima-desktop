import { app, BrowserWindow, clipboard, dialog, ipcMain, Menu, shell, Tray } from 'electron';
import fs from 'node:fs';
import path from 'node:path';
import { RuntimeBridge } from './runtime';
import { ColimaMachineConfig } from './types';

let mainWindow: BrowserWindow | null = null;
let tray: Tray | null = null;
const bridge = new RuntimeBridge();

function resolveAssetPath(filename: string): string {
  const candidates = [
    path.join(app.getAppPath(), 'build', filename),
    path.join(__dirname, '..', 'build', filename)
  ];
  for (const c of candidates) {
    if (fs.existsSync(c)) return c;
  }
  return candidates[0];
}

function createWindow(): void {
  mainWindow = new BrowserWindow({
    width: 1260,
    height: 800,
    minWidth: 960,
    minHeight: 620,
    title: 'Colima Desktop',
    backgroundColor: '#0E111A',
    titleBarStyle: process.platform === 'darwin' ? 'hiddenInset' : 'default',
    icon: resolveAssetPath('icon.png'),
    webPreferences: {
      preload: path.join(__dirname, 'preload.js'),
      contextIsolation: true,
      nodeIntegration: false
    }
  });

  const devURL = process.env.VITE_DEV_SERVER_URL;
  if (devURL) {
    void mainWindow.loadURL(devURL);
  } else {
    void mainWindow.loadFile(path.join(__dirname, '..', 'dist', 'index.html'));
  }

  mainWindow.on('closed', () => {
    mainWindow = null;
  });
}

function createTray(): void {
  const iconPath = resolveAssetPath('trayTemplate.png');
  if (!fs.existsSync(iconPath)) return;
  tray = new Tray(iconPath);
  tray.setToolTip('Colima Desktop');
  const menu = Menu.buildFromTemplate([
    {
      label: 'Open Colima Desktop',
      click: () => {
        if (!mainWindow) createWindow();
        mainWindow?.show();
        mainWindow?.focus();
      }
    },
    { type: 'separator' },
    {
      label: 'Quit',
      click: () => {
        bridge.cleanupAll();
        app.quit();
      }
    }
  ]);
  tray.setContextMenu(menu);
  tray.on('click', () => {
    if (!mainWindow) createWindow();
    mainWindow?.show();
    mainWindow?.focus();
  });
}

function registerIPC(): void {
  ipcMain.handle('runtime:fastState', (_, profile: string) => bridge.fetchFastState(profile));
  ipcMain.handle('runtime:resources', (_, dockerHost?: string | null) => bridge.fetchResources(dockerHost));
  ipcMain.handle('runtime:liveMetrics', (_, p: { profile: string; hasColima: boolean; dockerHost?: string | null }) =>
    bridge.fetchLiveMetrics(p.profile, p.hasColima, p.dockerHost)
  );

  ipcMain.handle(
    'container:action',
    (_, p: { action: 'start' | 'stop' | 'restart' | 'pause' | 'unpause' | 'rm'; ids: string[]; dockerHost?: string | null }) =>
      bridge.containerAction(p.action, p.ids, p.dockerHost)
  );
  ipcMain.handle('container:inspect', (_, p: { id: string; dockerHost?: string | null }) =>
    bridge.inspectContainer(p.id, p.dockerHost)
  );
  ipcMain.handle('container:files', (_, p: { id: string; dirPath: string; dockerHost?: string | null }) =>
    bridge.listContainerFiles(p.id, p.dirPath, p.dockerHost)
  );
  ipcMain.handle('container:readFile', (_, p: { id: string; filePath: string; dockerHost?: string | null }) =>
    bridge.readContainerFile(p.id, p.filePath, p.dockerHost)
  );
  ipcMain.handle(
    'container:export',
    async (_, p: { id: string; containerPath: string; defaultName: string; dockerHost?: string | null }) => {
      if (!mainWindow) return false;
      const res = await dialog.showSaveDialog(mainWindow, {
        defaultPath: p.defaultName
      });
      if (res.canceled || !res.filePath) return false;
      await bridge.exportContainerPath(p.id, p.containerPath, res.filePath, p.dockerHost);
      return true;
    }
  );

  ipcMain.handle('image:history', (_, p: { id: string; dockerHost?: string | null }) =>
    bridge.imageHistory(p.id, p.dockerHost)
  );
  ipcMain.handle(
    'image:run',
    (
      _,
      p: {
        opts: { image: string; name?: string; ports: string[]; envVars: string[]; command?: string };
        dockerHost?: string | null;
      }
    ) => bridge.runContainer(p.opts, p.dockerHost)
  );
  ipcMain.handle('image:remove', (_, p: { target: string; force: boolean; dockerHost?: string | null }) =>
    bridge.removeImage(p.target, p.force, p.dockerHost)
  );

  ipcMain.handle('volume:remove', (_, p: { name: string; dockerHost?: string | null }) =>
    bridge.removeVolume(p.name, p.dockerHost)
  );
  ipcMain.handle('network:inspect', (_, p: { id: string; dockerHost?: string | null }) =>
    bridge.inspectNetwork(p.id, p.dockerHost)
  );
  ipcMain.handle('network:remove', (_, p: { id: string; dockerHost?: string | null }) =>
    bridge.removeNetwork(p.id, p.dockerHost)
  );

  ipcMain.handle('machine:readYAML', (_, profile: string) => bridge.readColimaYAML(profile));
  ipcMain.handle('machine:writeYAML', (_, p: { profile: string; content: string }) =>
    bridge.writeColimaYAML(p.profile, p.content)
  );

  ipcMain.handle(
    'stream:start',
    (event, p: { streamId: string; cmd: string; args: string[]; dockerHost?: string | null }) => {
      const env: Record<string, string> = p.dockerHost ? { DOCKER_HOST: p.dockerHost } : {};
      bridge.startStream(
        p.streamId,
        p.cmd,
        p.args,
        env,
        (line) => event.sender.send('stream:line', { streamId: p.streamId, line }),
        (error) => event.sender.send('stream:done', { streamId: p.streamId, error })
      );
    }
  );

  ipcMain.handle(
    'stream:machine',
    (
      event,
      p: {
        streamId: string;
        kind: 'start' | 'stop' | 'restart' | 'delete' | 'apply';
        payload: { profile: string; config?: ColimaMachineConfig };
      }
    ) => {
      bridge.startMachineStream(
        p.streamId,
        p.kind,
        p.payload,
        (line) => event.sender.send('stream:line', { streamId: p.streamId, line }),
        (error) => event.sender.send('stream:done', { streamId: p.streamId, error })
      );
    }
  );

  ipcMain.handle('stream:stop', (_, streamId: string) => {
    bridge.stopStream(streamId);
  });

  ipcMain.handle(
    'shell:start',
    (event, p: { sessionId: string; mode: 'container' | 'colima'; target: string; dockerHost?: string | null }) => {
      bridge.createShellSession(
        p.sessionId,
        p.mode,
        p.target,
        p.dockerHost,
        (data) => event.sender.send('shell:data', { sessionId: p.sessionId, data }),
        (code) => event.sender.send('shell:exit', { sessionId: p.sessionId, code })
      );
    }
  );

  ipcMain.handle('shell:write', (_, p: { sessionId: string; data: string }) => {
    bridge.writeShellSession(p.sessionId, p.data);
  });

  ipcMain.handle('shell:kill', (_, sessionId: string) => {
    bridge.killShellSession(sessionId);
  });

  ipcMain.handle('os:openExternal', (_, url: string) => shell.openExternal(url));
  ipcMain.handle('os:revealPath', (_, targetPath: string) => shell.showItemInFolder(targetPath));
  ipcMain.handle('os:copy', (_, text: string) => clipboard.writeText(text));
}

app.whenReady().then(() => {
  registerIPC();
  createWindow();
  createTray();

  app.on('activate', () => {
    if (BrowserWindow.getAllWindows().length === 0) createWindow();
  });
});

app.on('before-quit', () => {
  bridge.cleanupAll();
});

app.on('window-all-closed', () => {
  if (process.platform !== 'darwin') app.quit();
});
