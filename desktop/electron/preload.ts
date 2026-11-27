import { contextBridge, ipcRenderer } from 'electron';

export const colimaAPI = {
  fetchFastState: (profile: string) => ipcRenderer.invoke('runtime:fastState', profile),
  fetchResources: (dockerHost?: string | null) => ipcRenderer.invoke('runtime:resources', dockerHost),
  fetchLiveMetrics: (profile: string, hasColima: boolean, dockerHost?: string | null) =>
    ipcRenderer.invoke('runtime:liveMetrics', { profile, hasColima, dockerHost }),

  containerAction: (action: string, ids: string[], dockerHost?: string | null) =>
    ipcRenderer.invoke('container:action', { action, ids, dockerHost }),
  inspectContainer: (id: string, dockerHost?: string | null) =>
    ipcRenderer.invoke('container:inspect', { id, dockerHost }),
  listContainerFiles: (id: string, dirPath: string, dockerHost?: string | null) =>
    ipcRenderer.invoke('container:files', { id, dirPath, dockerHost }),
  readContainerFile: (id: string, filePath: string, dockerHost?: string | null) =>
    ipcRenderer.invoke('container:readFile', { id, filePath, dockerHost }),
  exportContainerPath: (id: string, containerPath: string, defaultName: string, dockerHost?: string | null) =>
    ipcRenderer.invoke('container:export', { id, containerPath, defaultName, dockerHost }),

  imageHistory: (id: string, dockerHost?: string | null) => ipcRenderer.invoke('image:history', { id, dockerHost }),
  runContainer: (opts: unknown, dockerHost?: string | null) => ipcRenderer.invoke('image:run', { opts, dockerHost }),
  removeImage: (target: string, force: boolean, dockerHost?: string | null) =>
    ipcRenderer.invoke('image:remove', { target, force, dockerHost }),

  removeVolume: (name: string, dockerHost?: string | null) => ipcRenderer.invoke('volume:remove', { name, dockerHost }),
  inspectNetwork: (id: string, dockerHost?: string | null) => ipcRenderer.invoke('network:inspect', { id, dockerHost }),
  removeNetwork: (id: string, dockerHost?: string | null) => ipcRenderer.invoke('network:remove', { id, dockerHost }),

  readColimaYAML: (profile: string) => ipcRenderer.invoke('machine:readYAML', profile),
  writeColimaYAML: (profile: string, content: string) => ipcRenderer.invoke('machine:writeYAML', { profile, content }),

  startStream: (streamId: string, cmd: string, args: string[], dockerHost?: string | null) =>
    ipcRenderer.invoke('stream:start', { streamId, cmd, args, dockerHost }),
  startMachineStream: (streamId: string, kind: string, payload: unknown) =>
    ipcRenderer.invoke('stream:machine', { streamId, kind, payload }),
  stopStream: (streamId: string) => ipcRenderer.invoke('stream:stop', streamId),
  onStreamLine: (cb: (payload: { streamId: string; line: string }) => void) => {
    const handler = (_: unknown, payload: { streamId: string; line: string }) => cb(payload);
    ipcRenderer.on('stream:line', handler);
    return () => ipcRenderer.removeListener('stream:line', handler);
  },
  onStreamDone: (cb: (payload: { streamId: string; error?: string }) => void) => {
    const handler = (_: unknown, payload: { streamId: string; error?: string }) => cb(payload);
    ipcRenderer.on('stream:done', handler);
    return () => ipcRenderer.removeListener('stream:done', handler);
  },

  startShell: (sessionId: string, mode: 'container' | 'colima', target: string, dockerHost?: string | null) =>
    ipcRenderer.invoke('shell:start', { sessionId, mode, target, dockerHost }),
  writeShell: (sessionId: string, data: string) => ipcRenderer.invoke('shell:write', { sessionId, data }),
  killShell: (sessionId: string) => ipcRenderer.invoke('shell:kill', sessionId),
  onShellData: (cb: (payload: { sessionId: string; data: string }) => void) => {
    const handler = (_: unknown, payload: { sessionId: string; data: string }) => cb(payload);
    ipcRenderer.on('shell:data', handler);
    return () => ipcRenderer.removeListener('shell:data', handler);
  },
  onShellExit: (cb: (payload: { sessionId: string; code: number }) => void) => {
    const handler = (_: unknown, payload: { sessionId: string; code: number }) => cb(payload);
    ipcRenderer.on('shell:exit', handler);
    return () => ipcRenderer.removeListener('shell:exit', handler);
  },

  openExternalURL: (url: string) => ipcRenderer.invoke('os:openExternal', url),
  revealInFolder: (targetPath: string) => ipcRenderer.invoke('os:revealPath', targetPath),
  copyText: (text: string) => ipcRenderer.invoke('os:copy', text)
};

contextBridge.exposeInMainWorld('colimaAPI', colimaAPI);
