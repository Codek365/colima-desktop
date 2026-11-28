import React, { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import {
  Activity,
  ArrowUpRight,
  Box,
  ChevronDown,
  ChevronRight,
  Cpu,
  Download,
  FileText,
  Folder,
  HardDrive,
  Info,
  Layers,
  Network,
  Play,
  Plus,
  RefreshCw,
  RotateCw,
  Search,
  Sparkles,
  Square,
  Sun,
  Moon,
  Terminal as TerminalIcon,
  Trash2,
  X
} from 'lucide-react';
import type {
  ColimaMachineConfig,
  ColimaProfile,
  ColimaVMStats,
  ContainerFileEntry,
  ContainerStatsSample,
  ContainerSummary,
  FastStateSnapshot,
  ImageHistoryLayer,
  ImageSummary,
  NetworkSummary,
  ResourcesSnapshot,
  VolumeSummary
} from '../electron/types';
import { SquircleIcon } from './components/SquircleIcon';
import { TerminalPane } from './components/TerminalPane';
import { formatBytes, formatGiB, resolveWorkloadStyle } from './theme';

type Section = 'containers' | 'images' | 'volumes' | 'networks' | 'machines';
type ContainerTab = 'logs' | 'terminal' | 'info' | 'stats' | 'files';
type MachineTab = 'overview' | 'terminal' | 'config';

const Sparkline: React.FC<{ values: number[]; color: string }> = ({ values, color }) => {
  const pts = values.length > 1 ? values : [0, values[0] ?? 0];
  const max = Math.max(100, ...pts, 1);
  const w = 260;
  const h = 72;
  const coords = pts
    .map((v, i) => {
      const x = (i / (pts.length - 1)) * w;
      const y = h - Math.min(1, Math.max(0, v / max)) * (h - 10) - 5;
      return `${x.toFixed(1)},${y.toFixed(1)}`;
    })
    .join(' ');
  const areaCoords = `0,${h} ${coords} ${w},${h}`;

  return (
    <svg viewBox={`0 0 ${w} ${h}`} className="h-20 w-full overflow-visible">
      <defs>
        <linearGradient id={`grad-${color.replace('#', '')}`} x1="0" y1="0" x2="0" y2="1">
          <stop offset="0%" stopColor={color} stopOpacity="0.36" />
          <stop offset="100%" stopColor={color} stopOpacity="0.02" />
        </linearGradient>
      </defs>
      <polygon points={areaCoords} fill={`url(#grad-${color.replace('#', '')})`} />
      <polyline points={coords} fill="none" stroke={color} strokeWidth="2.2" strokeLinejoin="round" />
    </svg>
  );
};

export default function App() {
  const [darkMode, setDarkMode] = useState(true);
  const [section, setSection] = useState<Section>('containers');
  const [selectedProfile, setSelectedProfile] = useState('default');
  const [fast, setFast] = useState<FastStateSnapshot | null>(null);
  const [resources, setResources] = useState<ResourcesSnapshot>({
    images: [],
    volumes: [],
    networks: [],
    diskUsage: [],
    reclaimableSummary: '0 B'
  });
  const [vmStats, setVmStats] = useState<ColimaVMStats | null>(null);
  const [statsMap, setStatsMap] = useState<Record<string, ContainerStatsSample>>({});
  const [cpuHistory, setCpuHistory] = useState<Record<string, number[]>>({});
  const [memHistory, setMemHistory] = useState<Record<string, number[]>>({});

  // Selections & filters
  const [containerSearch, setContainerSearch] = useState('');
  const [containerFilter, setContainerFilter] = useState<'all' | 'running' | 'stopped'>('all');
  const [collapsedStacks, setCollapsedStacks] = useState<Record<string, boolean>>({});
  const [selectedContainerId, setSelectedContainerId] = useState<string | null>(null);
  const [containerTab, setContainerTab] = useState<ContainerTab>('logs');

  const [imageSearch, setImageSearch] = useState('');
  const [selectedImageId, setSelectedImageId] = useState<string | null>(null);
  const [imageLayers, setImageLayers] = useState<ImageHistoryLayer[]>([]);

  const [volumeSearch, setVolumeSearch] = useState('');
  const [selectedVolumeName, setSelectedVolumeName] = useState<string | null>(null);

  const [networkSearch, setNetworkSearch] = useState('');
  const [selectedNetworkId, setSelectedNetworkId] = useState<string | null>(null);
  const [networkInspect, setNetworkInspect] = useState<Record<string, unknown> | null>(null);

  const [selectedMachineName, setSelectedMachineName] = useState<string | null>(null);
  const [machineTab, setMachineTab] = useState<MachineTab>('overview');
  const [yamlText, setYamlText] = useState('');
  const [yamlNote, setYamlNote] = useState<string | null>(null);

  // Container tabs state
  const [logLines, setLogLines] = useState<string[]>([]);
  const [logSearch, setLogSearch] = useState('');
  const [inspectData, setInspectData] = useState<Record<string, unknown> | null>(null);
  const [revealSecrets, setRevealSecrets] = useState(false);
  const [filesPath, setFilesPath] = useState('/');
  const [filesList, setFilesList] = useState<ContainerFileEntry[]>([]);
  const [selectedFile, setSelectedFile] = useState<ContainerFileEntry | null>(null);
  const [filePreview, setFilePreview] = useState<string>('');

  // Operation streaming drawer
  const [opTitle, setOpTitle] = useState<string | null>(null);
  const [opRunning, setOpRunning] = useState(false);
  const [opLogs, setOpLogs] = useState<string[]>([]);
  const [opExpanded, setOpExpanded] = useState(false);
  const [errorBanner, setErrorBanner] = useState<string | null>(null);

  // Modals
  const [pullModalOpen, setPullModalOpen] = useState(false);
  const [pullRef, setPullRef] = useState('alpine:latest');
  const [runModalImage, setRunModalImage] = useState<string | null>(null);
  const [runName, setRunName] = useState('');
  const [runPorts, setRunPorts] = useState('');
  const [runEnv, setRunEnv] = useState('');
  const [machineModalConfig, setMachineModalConfig] = useState<ColimaMachineConfig | null>(null);
  const [showMCPModal, setShowMCPModal] = useState(false);
  const [mcpCopiedKey, setMcpCopiedKey] = useState<string | null>(null);

  const logBottomRef = useRef<HTMLDivElement>(null);

  useEffect(() => {
    document.documentElement.classList.toggle('dark', darkMode);
  }, [darkMode]);

  const activeProfile = useMemo<ColimaProfile | undefined>(() => {
    return fast?.profiles.find((p) => p.name === selectedProfile) ?? fast?.profiles[0];
  }, [fast, selectedProfile]);

  const isVMRunning = activeProfile?.status.toLowerCase() === 'running';
  const dockerHost = useMemo(() => {
    if (!isVMRunning) return null;
    return fast?.activeStatus?.docker_socket ?? null;
  }, [fast, isVMRunning]);

  const refreshFast = useCallback(async () => {
    try {
      const snap = await window.colimaAPI.fetchFastState(selectedProfile);
      setFast(snap);
      if (snap.activeProfileName && snap.activeProfileName !== selectedProfile) {
        setSelectedProfile(snap.activeProfileName);
      }
      if (!selectedMachineName && snap.profiles[0]) {
        setSelectedMachineName(snap.activeProfileName || snap.profiles[0].name);
      }
      if (!selectedContainerId || !snap.containers.some((c) => c.id === selectedContainerId)) {
        const preferred = snap.containers.find((c) => c.state === 'running') ?? snap.containers[0];
        setSelectedContainerId(preferred?.id ?? null);
      }
      if (snap.error) setErrorBanner(snap.error);
    } catch (err) {
      setErrorBanner(err instanceof Error ? err.message : String(err));
    }
  }, [selectedProfile, selectedMachineName, selectedContainerId]);

  const refreshResources = useCallback(async () => {
    if (!isVMRunning) return;
    try {
      const res = await window.colimaAPI.fetchResources(dockerHost);
      setResources(res);
      if (!selectedImageId && res.images[0]) setSelectedImageId(res.images[0].id);
      if (!selectedVolumeName && res.volumes[0]) setSelectedVolumeName(res.volumes[0].name);
      if (!selectedNetworkId && res.networks[0]) setSelectedNetworkId(res.networks[0].id);
    } catch {
      // ignore transient errors
    }
  }, [isVMRunning, dockerHost, selectedImageId, selectedVolumeName, selectedNetworkId]);

  const refreshMetrics = useCallback(async () => {
    if (!isVMRunning || !activeProfile) return;
    try {
      const m = await window.colimaAPI.fetchLiveMetrics(activeProfile.name, Boolean(fast?.hasColima), dockerHost);
      if (m.vmStats) setVmStats(m.vmStats);
      const nextStats: Record<string, ContainerStatsSample> = {};
      for (const s of m.stats) {
        nextStats[s.id] = s;
      }
      setStatsMap(nextStats);
      setCpuHistory((prev) => {
        const next = { ...prev };
        for (const s of m.stats) {
          next[s.id] = [...(next[s.id] || []), s.cpuPercent].slice(-30);
        }
        return next;
      });
      setMemHistory((prev) => {
        const next = { ...prev };
        for (const s of m.stats) {
          next[s.id] = [...(next[s.id] || []), s.memPercent].slice(-30);
        }
        return next;
      });
    } catch {
      // ignore
    }
  }, [isVMRunning, activeProfile, fast?.hasColima, dockerHost]);

  useEffect(() => {
    void refreshFast();
    const t1 = setInterval(() => void refreshFast(), 3000);
    return () => clearInterval(t1);
  }, [refreshFast]);

  useEffect(() => {
    void refreshResources();
    void refreshMetrics();
    const t2 = setInterval(() => void refreshMetrics(), 5000);
    return () => clearInterval(t2);
  }, [refreshResources, refreshMetrics]);

  // Global stream listeners for operation drawer + logs
  useEffect(() => {
    const offLine = window.colimaAPI.onStreamLine(({ streamId, line }) => {
      if (streamId === 'op') {
        setOpLogs((prev) => [...prev.slice(-300), line]);
      } else if (streamId === 'container-logs') {
        setLogLines((prev) => [...prev.slice(-2000), line]);
      }
    });
    const offDone = window.colimaAPI.onStreamDone(({ streamId, error }) => {
      if (streamId === 'op') {
        setOpRunning(false);
        setOpLogs((prev) => [...prev, error ? `✕ Error: ${error}` : '✓ Completed']);
        if (error) setErrorBanner(error);
        void refreshFast();
        void refreshResources();
      }
    });
    return () => {
      offLine();
      offDone();
    };
  }, [refreshFast, refreshResources]);

  const runOperation = (title: string, starter: () => Promise<unknown>) => {
    setOpTitle(title);
    setOpRunning(true);
    setOpLogs([`▶ ${title}`]);
    setOpExpanded(true);
    void starter();
  };

  const selectedContainer = useMemo(
    () => fast?.containers.find((c) => c.id === selectedContainerId) ?? fast?.containers[0] ?? null,
    [fast, selectedContainerId]
  );

  // Stream container logs when logs tab is active
  useEffect(() => {
    if (section !== 'containers' || containerTab !== 'logs' || !selectedContainer) return;
    setLogLines([]);
    void window.colimaAPI.startStream('container-logs', 'docker', ['logs', '-f', '--tail', '350', selectedContainer.id], dockerHost);
    return () => {
      void window.colimaAPI.stopStream('container-logs');
    };
  }, [section, containerTab, selectedContainer?.id, dockerHost]);

  useEffect(() => {
    logBottomRef.current?.scrollIntoView({ behavior: 'auto' });
  }, [logLines.length]);

  // Load inspect data
  useEffect(() => {
    if (section !== 'containers' || containerTab !== 'info' || !selectedContainer) return;
    setInspectData(null);
    void window.colimaAPI.inspectContainer(selectedContainer.id, dockerHost).then(setInspectData).catch(() => {});
  }, [section, containerTab, selectedContainer?.id, dockerHost]);

  // Load files root
  const loadFilesDir = useCallback(
    async (dirPath: string) => {
      if (!selectedContainer || selectedContainer.state !== 'running') return;
      try {
        const list = await window.colimaAPI.listContainerFiles(selectedContainer.id, dirPath, dockerHost);
        setFilesPath(dirPath);
        setFilesList(list);
        setSelectedFile(null);
        setFilePreview('');
      } catch (err) {
        setErrorBanner(err instanceof Error ? err.message : String(err));
      }
    },
    [selectedContainer, dockerHost]
  );

  useEffect(() => {
    if (section === 'containers' && containerTab === 'files' && selectedContainer?.state === 'running') {
      void loadFilesDir('/');
    }
  }, [section, containerTab, selectedContainer?.id, selectedContainer?.state, loadFilesDir]);

  // Load image history
  const selectedImage: ImageSummary | null = useMemo(
    () => resources.images.find((i) => i.id === selectedImageId) ?? resources.images[0] ?? null,
    [resources.images, selectedImageId]
  );
  useEffect(() => {
    if (section !== 'images' || !selectedImage) return;
    void window.colimaAPI.imageHistory(selectedImage.imageID, dockerHost).then(setImageLayers).catch(() => setImageLayers([]));
  }, [section, selectedImage?.id, dockerHost]);

  // Load network inspect
  const selectedNetwork: NetworkSummary | null = useMemo(
    () => resources.networks.find((n) => n.id === selectedNetworkId) ?? resources.networks[0] ?? null,
    [resources.networks, selectedNetworkId]
  );
  useEffect(() => {
    if (section !== 'networks' || !selectedNetwork) return;
    void window.colimaAPI.inspectNetwork(selectedNetwork.id, dockerHost).then(setNetworkInspect).catch(() => setNetworkInspect(null));
  }, [section, selectedNetwork?.id, dockerHost]);

  // Load machine YAML
  const selectedMachine = useMemo(
    () => fast?.profiles.find((p) => p.name === selectedMachineName) ?? activeProfile ?? null,
    [fast, selectedMachineName, activeProfile]
  );
  useEffect(() => {
    if (section !== 'machines' || !selectedMachine || selectedMachine.isVirtual) return;
    void window.colimaAPI.readColimaYAML(selectedMachine.name).then(setYamlText).catch(() => setYamlText(''));
    setYamlNote(null);
  }, [section, selectedMachine?.name, selectedMachine?.isVirtual]);

  // Filtered collections
  const filteredContainers = useMemo(() => {
    const q = containerSearch.trim().toLowerCase();
    return (fast?.containers || []).filter((c) => {
      if (containerFilter === 'running' && c.state !== 'running') return false;
      if (containerFilter === 'stopped' && c.state === 'running') return false;
      if (!q) return true;
      return (
        c.name.toLowerCase().includes(q) ||
        c.image.toLowerCase().includes(q) ||
        (c.composeProject || '').toLowerCase().includes(q) ||
        (c.composeService || '').toLowerCase().includes(q)
      );
    });
  }, [fast, containerSearch, containerFilter]);

  const groupedView = useMemo(() => {
    const byStack = new Map<string, ContainerSummary[]>();
    const standalone: ContainerSummary[] = [];
    for (const c of filteredContainers) {
      if (c.composeProject) {
        const arr = byStack.get(c.composeProject) || [];
        arr.push(c);
        byStack.set(c.composeProject, arr);
      } else {
        standalone.push(c);
      }
    }
    return {
      stacks: Array.from(byStack.entries()).map(([name, items]) => ({
        name,
        containers: items,
        runningCount: items.filter((i) => i.state === 'running').length
      })),
      standalone
    };
  }, [filteredContainers]);

  const runningCount = useMemo(() => (fast?.containers || []).filter((c) => c.state === 'running').length, [fast]);

  const filteredImages = useMemo(() => {
    const q = imageSearch.trim().toLowerCase();
    return resources.images.filter((i) => !q || i.displayReference.toLowerCase().includes(q) || i.imageID.toLowerCase().includes(q));
  }, [resources.images, imageSearch]);

  const filteredVolumes = useMemo(() => {
    const q = volumeSearch.trim().toLowerCase();
    return resources.volumes.filter((v) => !q || v.name.toLowerCase().includes(q) || (v.composeProject || '').toLowerCase().includes(q));
  }, [resources.volumes, volumeSearch]);

  const selectedVolume: VolumeSummary | null = useMemo(
    () => filteredVolumes.find((v) => v.name === selectedVolumeName) ?? filteredVolumes[0] ?? null,
    [filteredVolumes, selectedVolumeName]
  );

  const filteredNetworks = useMemo(() => {
    const q = networkSearch.trim().toLowerCase();
    return resources.networks.filter((n) => !q || n.name.toLowerCase().includes(q) || n.driver.toLowerCase().includes(q));
  }, [resources.networks, networkSearch]);

  const navItems: Array<{ id: Section; label: string; badge?: number; gradient: string; badgeClass: string; icon: React.ReactNode }> = [
    {
      id: 'containers',
      label: 'Containers',
      badge: runningCount || undefined,
      gradient: 'from-blue-500 to-indigo-600',
      badgeClass: 'bg-emerald-500/15 text-emerald-400',
      icon: <Box size={12} className="text-white" />
    },
    {
      id: 'images',
      label: 'Images',
      badge: resources.images.length || undefined,
      gradient: 'from-purple-500 to-pink-600',
      badgeClass: 'bg-purple-500/15 text-purple-400',
      icon: <Layers size={12} className="text-white" />
    },
    {
      id: 'volumes',
      label: 'Volumes',
      badge: resources.volumes.length || undefined,
      gradient: 'from-amber-400 to-orange-600',
      badgeClass: 'bg-amber-500/15 text-amber-400',
      icon: <HardDrive size={12} className="text-white" />
    },
    {
      id: 'networks',
      label: 'Networks',
      badge: resources.networks.length || undefined,
      gradient: 'from-cyan-400 to-blue-600',
      badgeClass: 'bg-cyan-500/15 text-cyan-400',
      icon: <Network size={12} className="text-white" />
    },
    {
      id: 'machines',
      label: 'Machines',
      badge: fast?.profiles.length || undefined,
      gradient: 'from-emerald-400 to-cyan-600',
      badgeClass: 'bg-emerald-500/15 text-emerald-400',
      icon: <Cpu size={12} className="text-white" />
    }
  ];

  const shellSurface = darkMode ? 'bg-[#0E111A] text-slate-100' : 'bg-[#EEF2FA] text-slate-900';
  const listSurface = darkMode ? 'bg-[#121622] border-white/10' : 'bg-[#F5F7FC] border-slate-200';
  const detailSurface = darkMode ? 'bg-[#0F131E]' : 'bg-[#FAFBFD]';
  const cardSurface = darkMode ? 'bg-[#181E2E] border-white/10' : 'bg-white border-slate-200';

  return (
    <div className={`flex h-screen flex-col ${shellSurface}`}>
      {/* Top Bar */}
      <header className={`drag-region flex h-11 shrink-0 items-center justify-between border-b px-4 ${darkMode ? 'border-white/10 bg-[#0E111A]' : 'border-slate-200 bg-[#EEF2FA]'}`}>
        <div className="flex items-center gap-2.5 pl-16 sm:pl-0">
          <SquircleIcon gradient="from-emerald-400 via-cyan-500 to-indigo-500" size={22} customIcon={<Box size={11} className="text-white" />} />
          <span className="text-xs font-semibold tracking-wide">Colima Desktop</span>
          {fast && (
            <span className="rounded-full bg-indigo-500/15 px-2 py-0.5 text-[10px] font-medium text-indigo-400">
              {fast.platform}/{fast.arch}
            </span>
          )}
        </div>
        <div className="no-drag flex items-center gap-2">
          {opRunning && (
            <span className="inline-flex items-center gap-1.5 rounded-full bg-amber-500/15 px-2.5 py-0.5 text-[11px] font-medium text-amber-400">
              <RefreshCw size={11} className="animate-spin" />
              {opTitle}
            </span>
          )}
          <button
            onClick={() => setShowMCPModal(true)}
            className="inline-flex items-center gap-1 rounded-md border border-indigo-500/35 bg-indigo-500/15 px-2.5 py-1 text-[11px] font-semibold text-indigo-300 hover:bg-indigo-500/25"
            title="Connect AI coding agents via MCP"
          >
            <Sparkles size={12} />
            AI / MCP
          </button>
          <button
            onClick={() => setDarkMode((d) => !d)}
            className="rounded-md border border-white/10 bg-white/5 p-1.5 text-slate-400 hover:text-white"
            title="Toggle Dark/Light Theme"
          >
            {darkMode ? <Sun size={14} /> : <Moon size={14} />}
          </button>
          <button
            onClick={() => {
              void refreshFast();
              void refreshResources();
              void refreshMetrics();
            }}
            className="rounded-md border border-white/10 bg-white/5 p-1.5 text-slate-400 hover:text-white"
            title="Refresh"
          >
            <RefreshCw size={14} />
          </button>
        </div>
      </header>

      {errorBanner && (
        <div className="flex items-center justify-between bg-amber-500/15 px-4 py-1.5 text-xs text-amber-300">
          <span className="truncate">{errorBanner}</span>
          <button onClick={() => setErrorBanner(null)} className="ml-3 font-semibold hover:underline">
            Dismiss
          </button>
        </div>
      )}

      {/* Main 3-Pane Workspace */}
      <div className="flex min-h-0 flex-1">
        {/* Sidebar */}
        <aside className={`flex w-60 shrink-0 flex-col border-r ${darkMode ? 'border-white/10 bg-[#0E111A]' : 'border-slate-200 bg-[#EEF2FA]'}`}>
          {/* Active VM Card */}
          <div className="p-2.5">
            <div
              className={`rounded-xl border p-3 ${
                isVMRunning
                  ? 'border-emerald-500/35 bg-gradient-to-br from-emerald-500/15 to-[#181E2E]'
                  : cardSurface
              }`}
            >
              <div className="flex items-center gap-2.5">
                <SquircleIcon
                  gradient={isVMRunning ? 'from-emerald-400 to-cyan-500' : 'from-slate-500 to-slate-600'}
                  size={28}
                  running={isVMRunning}
                  showDot
                  customIcon={<Cpu size={14} className="text-white" />}
                />
                <div className="min-w-0 flex-1">
                  <div className="truncate text-xs font-semibold">{activeProfile?.name || 'default'}</div>
                  <div className={`text-[10.5px] font-medium ${isVMRunning ? 'text-emerald-400' : 'text-slate-400'}`}>
                    {activeProfile?.status || (fast?.hasColima ? 'Stopped' : 'CLI Missing')}
                  </div>
                </div>
                {activeProfile && !activeProfile.isVirtual && (
                  <div className="flex items-center gap-1">
                    <button
                      onClick={() =>
                        runOperation(isVMRunning ? `Stopping ${activeProfile.name}` : `Starting ${activeProfile.name}`, () =>
                          window.colimaAPI.startMachineStream('op', isVMRunning ? 'stop' : 'start', { profile: activeProfile.name })
                        )
                      }
                      disabled={opRunning}
                      className={`rounded-md p-1.5 ${
                        isVMRunning ? 'bg-rose-500/15 text-rose-400 hover:bg-rose-500/25' : 'bg-emerald-500/15 text-emerald-400 hover:bg-emerald-500/25'
                      }`}
                      title={isVMRunning ? 'Stop VM' : 'Start VM'}
                    >
                      {isVMRunning ? <Square size={11} /> : <Play size={11} />}
                    </button>
                    {isVMRunning && (
                      <button
                        onClick={() =>
                          runOperation(`Restarting ${activeProfile.name}`, () =>
                            window.colimaAPI.startMachineStream('op', 'restart', { profile: activeProfile.name })
                          )
                        }
                        disabled={opRunning}
                        className="rounded-md bg-amber-500/15 p-1.5 text-amber-400 hover:bg-amber-500/25"
                        title="Restart VM"
                      >
                        <RotateCw size={11} />
                      </button>
                    )}
                  </div>
                )}
              </div>

              {activeProfile && (
                <div className="mt-2.5 flex flex-wrap gap-1">
                  <span className="rounded-full bg-indigo-500/15 px-2 py-0.5 text-[10px] font-semibold text-indigo-400">
                    {activeProfile.runtime}
                  </span>
                  <span className="rounded-full bg-purple-500/15 px-2 py-0.5 text-[10px] font-semibold text-purple-400">
                    {activeProfile.arch}
                  </span>
                  {fast?.activeStatus?.mount_type && (
                    <span className="rounded-full bg-cyan-500/15 px-2 py-0.5 text-[10px] font-semibold text-cyan-400">
                      {fast.activeStatus.mount_type}
                    </span>
                  )}
                </div>
              )}

              {vmStats && isVMRunning && (
                <div className="mt-2.5 space-y-2 text-[10.5px] font-mono">
                  <div>
                    <div className="mb-1 flex justify-between">
                      <span className="text-slate-400">CPU Load</span>
                      <span className="text-emerald-400">
                        {vmStats.load1.toFixed(2)} / {vmStats.cpuCores}c
                      </span>
                    </div>
                    <div className="h-1.5 overflow-hidden rounded-full bg-white/10">
                      <div
                        className="h-full rounded-full bg-gradient-to-r from-emerald-400 to-cyan-400"
                        style={{ width: `${Math.min(100, (vmStats.load1 / vmStats.cpuCores) * 100)}%` }}
                      />
                    </div>
                  </div>
                  <div>
                    <div className="mb-1 flex justify-between">
                      <span className="text-slate-400">RAM</span>
                      <span className="text-indigo-300">
                        {formatGiB(vmStats.memUsedBytes)} / {formatGiB(vmStats.memTotalBytes)}
                      </span>
                    </div>
                    <div className="h-1.5 overflow-hidden rounded-full bg-white/10">
                      <div
                        className="h-full rounded-full bg-gradient-to-r from-indigo-500 to-purple-500"
                        style={{
                          width: `${vmStats.memTotalBytes ? Math.min(100, (vmStats.memUsedBytes / vmStats.memTotalBytes) * 100) : 0}%`
                        }}
                      />
                    </div>
                  </div>
                </div>
              )}
            </div>
          </div>

          {/* Nav */}
          <nav className="flex-1 space-y-1 overflow-y-auto px-2.5 py-1">
            <div className="px-2 pb-1 pt-1 text-[10px] font-bold tracking-widest text-slate-500">DOCKER</div>
            {navItems.slice(0, 4).map((item) => {
              const active = section === item.id;
              return (
                <button
                  key={item.id}
                  onClick={() => setSection(item.id)}
                  className={`flex w-full items-center gap-2.5 rounded-lg px-2 py-1.5 text-left text-[13px] transition ${
                    active
                      ? 'border border-indigo-500/45 bg-gradient-to-r from-indigo-500/25 to-blue-500/10 font-semibold'
                      : 'border border-transparent text-slate-400 hover:bg-white/5 hover:text-slate-200'
                  }`}
                >
                  <SquircleIcon gradient={item.gradient} size={22} customIcon={item.icon} />
                  <span className="flex-1">{item.label}</span>
                  {item.badge !== undefined && (
                    <span className={`rounded-full px-2 py-0.5 text-[10.5px] font-bold ${item.badgeClass}`}>{item.badge}</span>
                  )}
                </button>
              );
            })}

            <div className="px-2 pb-1 pt-3 text-[10px] font-bold tracking-widest text-slate-500">COLIMA</div>
            {navItems.slice(4).map((item) => {
              const active = section === item.id;
              return (
                <button
                  key={item.id}
                  onClick={() => setSection(item.id)}
                  className={`flex w-full items-center gap-2.5 rounded-lg px-2 py-1.5 text-left text-[13px] transition ${
                    active
                      ? 'border border-indigo-500/45 bg-gradient-to-r from-indigo-500/25 to-blue-500/10 font-semibold'
                      : 'border border-transparent text-slate-400 hover:bg-white/5 hover:text-slate-200'
                  }`}
                >
                  <SquircleIcon gradient={item.gradient} size={22} customIcon={item.icon} />
                  <span className="flex-1">{item.label}</span>
                  {item.badge !== undefined && (
                    <span className={`rounded-full px-2 py-0.5 text-[10.5px] font-bold ${item.badgeClass}`}>{item.badge}</span>
                  )}
                </button>
              );
            })}
          </nav>

          {/* Footer */}
          <div className="border-t border-white/10 p-2.5 space-y-2">
            {opLogs.length > 0 && (
              <button
                onClick={() => setOpExpanded((e) => !e)}
                className="flex w-full items-center justify-between rounded-lg border border-white/10 bg-[#181E2E] px-2.5 py-1.5 text-[11px] text-slate-300"
              >
                <span className="flex items-center gap-1.5 truncate">
                  <TerminalIcon size={12} className="text-cyan-400" />
                  <span className="truncate">{opTitle || 'Task Output'}</span>
                </span>
                <ChevronDown size={12} />
              </button>
            )}
            <div className="flex items-center justify-between rounded-lg border border-white/10 bg-[#181E2E] p-2.5">
              <div>
                <div className="text-[10px] text-slate-400">Reclaimable</div>
                <div className="font-mono text-xs font-semibold text-amber-400">{resources.reclaimableSummary}</div>
              </div>
              <button
                disabled={!isVMRunning || opRunning}
                onClick={() =>
                  runOperation('Cleaning up unused Docker data', () =>
                    window.colimaAPI.startStream('op', 'docker', ['system', 'prune', '-f'], dockerHost)
                  )
                }
                className="rounded-md border border-amber-500/35 bg-amber-500/15 px-2.5 py-1 text-[11px] font-semibold text-amber-300 hover:bg-amber-500/25 disabled:opacity-40"
              >
                Prune
              </button>
            </div>
          </div>
        </aside>

        {/* Middle + Right Section */}
        {section === 'containers' && (
          <div className="flex min-w-0 flex-1">
            {/* Container list */}
            <div className={`flex w-[360px] shrink-0 flex-col border-r ${listSurface}`}>
              <div className="space-y-2 border-b border-white/10 p-2.5">
                <div className="flex items-center gap-2">
                  <div className={`flex flex-1 items-center gap-2 rounded-lg border px-2.5 py-1.5 ${cardSurface}`}>
                    <Search size={13} className="text-indigo-400" />
                    <input
                      value={containerSearch}
                      onChange={(e) => setContainerSearch(e.target.value)}
                      placeholder="Filter containers or stacks…"
                      className="w-full bg-transparent text-xs outline-none placeholder:text-slate-500"
                    />
                  </div>
                  <button
                    disabled={!isVMRunning}
                    onClick={() => setRunModalImage('')}
                    className="rounded-lg border border-indigo-500/35 bg-indigo-500/15 p-1.5 text-indigo-300 hover:bg-indigo-500/25 disabled:opacity-40"
                    title="Run Container"
                  >
                    <Plus size={15} />
                  </button>
                </div>
                <div className="grid grid-cols-3 gap-1 rounded-lg bg-black/20 p-0.5 text-[11px]">
                  {(['all', 'running', 'stopped'] as const).map((f) => (
                    <button
                      key={f}
                      onClick={() => setContainerFilter(f)}
                      className={`rounded-md py-1 font-medium capitalize transition ${
                        containerFilter === f ? 'bg-indigo-600 text-white' : 'text-slate-400 hover:text-slate-200'
                      }`}
                    >
                      {f}
                    </button>
                  ))}
                </div>
              </div>

              <div className="flex-1 space-y-2 overflow-y-auto p-2">
                {groupedView.stacks.map((stack) => {
                  const collapsed = Boolean(collapsedStacks[stack.name]);
                  return (
                    <div key={stack.name} className="space-y-1">
                      <div className="flex items-center justify-between rounded-lg border border-white/10 bg-[#181E2E]/70 px-2.5 py-1.5">
                        <button
                          onClick={() => setCollapsedStacks((s) => ({ ...s, [stack.name]: !collapsed }))}
                          className="flex items-center gap-2 text-left"
                        >
                          {collapsed ? <ChevronRight size={13} className="text-slate-400" /> : <ChevronDown size={13} className="text-slate-400" />}
                          <SquircleIcon
                            gradient={stack.runningCount > 0 ? 'from-indigo-500 to-purple-600' : 'from-slate-600 to-slate-700'}
                            size={20}
                            running={stack.runningCount > 0}
                            customIcon={<Layers size={10} className="text-white" />}
                          />
                          <span className="text-xs font-semibold">{stack.name}</span>
                          <span
                            className={`rounded-full px-1.5 py-0.5 text-[10px] font-bold ${
                              stack.runningCount > 0 ? 'bg-emerald-500/15 text-emerald-400' : 'bg-slate-500/15 text-slate-400'
                            }`}
                          >
                            {stack.runningCount}/{stack.containers.length}
                          </span>
                        </button>
                        <div className="flex items-center gap-1">
                          <button
                            onClick={() =>
                              void window.colimaAPI
                                .containerAction(stack.runningCount > 0 ? 'stop' : 'start', stack.containers.map((c) => c.id), dockerHost)
                                .then(refreshFast)
                            }
                            className={`rounded p-1 ${
                              stack.runningCount > 0 ? 'text-rose-400 hover:bg-rose-500/15' : 'text-emerald-400 hover:bg-emerald-500/15'
                            }`}
                          >
                            {stack.runningCount > 0 ? <Square size={11} /> : <Play size={11} />}
                          </button>
                          <button
                            onClick={() =>
                              void window.colimaAPI
                                .containerAction('restart', stack.containers.map((c) => c.id), dockerHost)
                                .then(refreshFast)
                            }
                            className="rounded p-1 text-amber-400 hover:bg-amber-500/15"
                          >
                            <RotateCw size={11} />
                          </button>
                        </div>
                      </div>

                      {!collapsed && (
                        <div className="flex">
                          <div
                            className={`ml-3 mr-1.5 w-0.5 rounded-full ${
                              stack.runningCount > 0 ? 'bg-indigo-500/45' : 'bg-white/10'
                            }`}
                          />
                          <div className="min-w-0 flex-1 space-y-1">
                            {stack.containers.map((c) => (
                              <ContainerRow
                                key={c.id}
                                container={c}
                                selected={selectedContainer?.id === c.id}
                                stats={statsMap[c.id]}
                                onSelect={() => setSelectedContainerId(c.id)}
                                onToggle={() =>
                                  void window.colimaAPI
                                    .containerAction(c.state === 'running' ? 'stop' : 'start', [c.id], dockerHost)
                                    .then(refreshFast)
                                }
                                onTerminal={() => {
                                  setSelectedContainerId(c.id);
                                  setContainerTab('terminal');
                                }}
                              />
                            ))}
                          </div>
                        </div>
                      )}
                    </div>
                  );
                })}

                {groupedView.standalone.length > 0 && (
                  <div className="space-y-1 pt-1">
                    {groupedView.stacks.length > 0 && (
                      <div className="px-2 text-[10px] font-bold tracking-widest text-slate-500">STANDALONE</div>
                    )}
                    {groupedView.standalone.map((c) => (
                      <ContainerRow
                        key={c.id}
                        container={c}
                        selected={selectedContainer?.id === c.id}
                        stats={statsMap[c.id]}
                        onSelect={() => setSelectedContainerId(c.id)}
                        onToggle={() =>
                          void window.colimaAPI
                            .containerAction(c.state === 'running' ? 'stop' : 'start', [c.id], dockerHost)
                            .then(refreshFast)
                        }
                        onTerminal={() => {
                          setSelectedContainerId(c.id);
                          setContainerTab('terminal');
                        }}
                      />
                    ))}
                  </div>
                )}
              </div>
            </div>

            {/* Container detail */}
            <div className={`flex min-w-0 flex-1 flex-col ${detailSurface}`}>
              {selectedContainer ? (
                <>
                  <div
                    className="border-b border-white/10 px-5 py-3.5"
                    style={{
                      background: `linear-gradient(135deg, ${resolveWorkloadStyle(selectedContainer.image, selectedContainer.name).accentHex}24 0%, transparent 60%)`
                    }}
                  >
                    <div className="flex items-center justify-between gap-4">
                      <div className="flex min-w-0 items-center gap-3">
                        <SquircleIcon
                          kind={resolveWorkloadStyle(selectedContainer.image, selectedContainer.name).kind}
                          gradient={resolveWorkloadStyle(selectedContainer.image, selectedContainer.name).gradient}
                          size={38}
                          running={selectedContainer.state === 'running'}
                          showDot
                        />
                        <div className="min-w-0">
                          <div className="flex items-center gap-2">
                            <h2 className="truncate text-base font-semibold">{selectedContainer.name}</h2>
                            <span
                              className={`rounded-full px-2 py-0.5 text-[10.5px] font-semibold ${
                                selectedContainer.state === 'running'
                                  ? 'bg-emerald-500/15 text-emerald-400'
                                  : 'bg-slate-500/15 text-slate-400'
                              }`}
                            >
                              {selectedContainer.state}
                            </span>
                            {selectedContainer.composeProject && (
                              <span className="rounded-full bg-purple-500/15 px-2 py-0.5 text-[10.5px] font-semibold text-purple-300">
                                stack: {selectedContainer.composeProject}
                              </span>
                            )}
                          </div>
                          <div className="truncate text-xs text-slate-400">
                            {selectedContainer.image} • {selectedContainer.status}
                          </div>
                        </div>
                      </div>

                      <div className="flex shrink-0 items-center gap-2">
                        <button
                          onClick={() =>
                            void window.colimaAPI
                              .containerAction(selectedContainer.state === 'running' ? 'stop' : 'start', [selectedContainer.id], dockerHost)
                              .then(refreshFast)
                          }
                          className={`inline-flex items-center gap-1.5 rounded-lg px-3 py-1.5 text-xs font-semibold text-white ${
                            selectedContainer.state === 'running' ? 'bg-rose-600 hover:bg-rose-500' : 'bg-emerald-600 hover:bg-emerald-500'
                          }`}
                        >
                          {selectedContainer.state === 'running' ? <Square size={12} /> : <Play size={12} />}
                          {selectedContainer.state === 'running' ? 'Stop' : 'Start'}
                        </button>
                        <button
                          onClick={() =>
                            void window.colimaAPI.containerAction('restart', [selectedContainer.id], dockerHost).then(refreshFast)
                          }
                          className="inline-flex items-center gap-1.5 rounded-lg border border-amber-500/35 bg-amber-500/15 px-2.5 py-1.5 text-xs font-semibold text-amber-300 hover:bg-amber-500/25"
                        >
                          <RotateCw size={12} />
                          Restart
                        </button>
                        <button
                          onClick={() =>
                            void window.colimaAPI.containerAction('rm', [selectedContainer.id], dockerHost).then(refreshFast)
                          }
                          className="rounded-lg border border-rose-500/35 bg-rose-500/15 p-1.5 text-rose-400 hover:bg-rose-500/25"
                          title="Delete container"
                        >
                          <Trash2 size={14} />
                        </button>
                      </div>
                    </div>

                    {selectedContainer.ports.length > 0 && (
                      <div className="mt-2.5 flex flex-wrap gap-1.5">
                        {selectedContainer.ports.map((p) => (
                          <button
                            key={p.id}
                            onClick={() => {
                              if (p.isLikelyHTTP && p.localhostURL) void window.colimaAPI.openExternalURL(p.localhostURL);
                              else if (p.hostPort) void window.colimaAPI.copyText(`localhost:${p.hostPort}`);
                            }}
                            className={`inline-flex items-center gap-1 rounded-md border px-2 py-0.5 font-mono text-[11px] font-semibold ${
                              p.isLikelyHTTP
                                ? 'border-cyan-500/40 bg-cyan-500/15 text-cyan-300 hover:bg-cyan-500/25'
                                : p.isPublished
                                ? 'border-indigo-500/30 bg-indigo-500/15 text-indigo-300'
                                : 'border-white/10 bg-white/5 text-slate-400'
                            }`}
                          >
                            {p.isLikelyHTTP && <ArrowUpRight size={11} />}
                            {p.displayBadge}
                          </button>
                        ))}
                      </div>
                    )}
                  </div>

                  {/* Tabs */}
                  <div className={`flex items-center gap-1.5 border-b px-4 py-2 ${listSurface}`}>
                    {(
                      [
                        ['logs', 'Logs', <FileText size={13} />],
                        ['terminal', 'Terminal', <TerminalIcon size={13} />],
                        ['info', 'Info', <Info size={13} />],
                        ['stats', 'Stats', <Activity size={13} />],
                        ['files', 'Files', <Folder size={13} />]
                      ] as Array<[ContainerTab, string, React.ReactNode]>
                    ).map(([id, label, icon]) => (
                      <button
                        key={id}
                        onClick={() => setContainerTab(id)}
                        className={`inline-flex items-center gap-1.5 rounded-lg px-3 py-1 text-xs font-medium transition ${
                          containerTab === id
                            ? 'bg-gradient-to-r from-indigo-600 to-blue-600 text-white shadow-sm'
                            : 'text-slate-400 hover:bg-white/5 hover:text-slate-200'
                        }`}
                      >
                        {icon}
                        {label}
                      </button>
                    ))}
                  </div>

                  {/* Tab content */}
                  <div className="min-h-0 flex-1 overflow-hidden">
                    {containerTab === 'logs' && (
                      <div className="flex h-full flex-col">
                        <div className="flex items-center justify-between border-b border-white/10 px-3 py-2 text-xs">
                          <input
                            value={logSearch}
                            onChange={(e) => setLogSearch(e.target.value)}
                            placeholder="Search logs…"
                            className="w-64 rounded-md border border-white/10 bg-[#181E2E] px-2.5 py-1 text-xs outline-none"
                          />
                          <div className="flex items-center gap-2">
                            <button
                              onClick={() => void window.colimaAPI.copyText(logLines.join('\n'))}
                              className="rounded border border-white/10 px-2 py-1 text-[11px] hover:bg-white/5"
                            >
                              Copy
                            </button>
                            <button onClick={() => setLogLines([])} className="rounded border border-white/10 px-2 py-1 text-[11px] hover:bg-white/5">
                              Clear
                            </button>
                          </div>
                        </div>
                        <div className="flex-1 overflow-y-auto bg-[#0B0E16] p-3 font-mono text-[11.5px] leading-relaxed text-slate-200">
                          {logLines
                            .filter((l) => !logSearch || l.toLowerCase().includes(logSearch.toLowerCase()))
                            .map((line, i) => (
                              <div key={i} className="whitespace-pre-wrap break-all">
                                {line}
                              </div>
                            ))}
                          <div ref={logBottomRef} />
                        </div>
                      </div>
                    )}

                    {containerTab === 'terminal' &&
                      (selectedContainer.state === 'running' ? (
                        <TerminalPane
                          sessionId={`exec-${selectedContainer.id}`}
                          mode="container"
                          target={selectedContainer.id}
                          dockerHost={dockerHost}
                        />
                      ) : (
                        <div className="flex h-full items-center justify-center text-sm text-slate-400">
                          Start container to open interactive shell
                        </div>
                      ))}

                    {containerTab === 'info' && (
                      <div className="h-full space-y-4 overflow-y-auto p-4 text-xs">
                        {inspectData ? (
                          <>
                            <div className={`rounded-xl border p-4 ${cardSurface}`}>
                              <div className="mb-2 font-semibold text-indigo-400">Environment Variables</div>
                              <div className="mb-2 flex justify-end">
                                <label className="flex items-center gap-1.5 text-[11px] text-slate-400">
                                  <input type="checkbox" checked={revealSecrets} onChange={(e) => setRevealSecrets(e.target.checked)} />
                                  Reveal secrets
                                </label>
                              </div>
                              <div className="space-y-1 font-mono text-[11px]">
                                {(((inspectData.Config as Record<string, unknown>)?.Env as string[]) || []).map((entry, idx) => {
                                  const eq = entry.indexOf('=');
                                  const k = eq >= 0 ? entry.slice(0, eq) : entry;
                                  const v = eq >= 0 ? entry.slice(eq + 1) : '';
                                  const sensitive = /PASSWORD|SECRET|TOKEN|KEY/i.test(k);
                                  return (
                                    <div key={idx} className="flex gap-3 border-b border-white/5 py-1">
                                      <span className="w-56 shrink-0 font-semibold text-cyan-400">{k}</span>
                                      <span className="break-all text-slate-200">{sensitive && !revealSecrets ? '••••••••••••' : v}</span>
                                    </div>
                                  );
                                })}
                              </div>
                            </div>
                            <div className={`rounded-xl border p-4 ${cardSurface}`}>
                              <div className="mb-2 font-semibold text-amber-400">Mounts</div>
                              <div className="space-y-1.5 font-mono text-[11px]">
                                {((inspectData.Mounts as Array<Record<string, unknown>>) || []).map((m, i) => (
                                  <div key={i} className="flex items-center justify-between gap-2 border-b border-white/5 py-1">
                                    <span className="text-slate-200">{String(m.Destination || '')}</span>
                                    <span className="truncate text-slate-400">{String(m.Name || m.Source || '')}</span>
                                  </div>
                                ))}
                              </div>
                            </div>
                          </>
                        ) : (
                          <div className="text-slate-400">Loading inspect details…</div>
                        )}
                      </div>
                    )}

                    {containerTab === 'stats' && (
                      <div className="h-full overflow-y-auto p-4">
                        {selectedContainer.state !== 'running' ? (
                          <div className="text-sm text-slate-400">Container is stopped</div>
                        ) : statsMap[selectedContainer.id] ? (
                          <div className="grid grid-cols-2 gap-4">
                            <div className={`rounded-xl border p-4 ${cardSurface}`}>
                              <div className="mb-1 text-xs font-semibold text-emerald-400">CPU Usage</div>
                              <div className="text-2xl font-bold text-emerald-400">
                                {statsMap[selectedContainer.id].cpuPercent.toFixed(2)}%
                              </div>
                              <Sparkline values={cpuHistory[selectedContainer.id] || []} color="#10B981" />
                            </div>
                            <div className={`rounded-xl border p-4 ${cardSurface}`}>
                              <div className="mb-1 text-xs font-semibold text-indigo-400">Memory Usage</div>
                              <div className="text-2xl font-bold text-indigo-300">
                                {statsMap[selectedContainer.id].memPercent.toFixed(2)}%
                              </div>
                              <div className="text-xs text-slate-400">{statsMap[selectedContainer.id].memUsageText}</div>
                              <Sparkline values={memHistory[selectedContainer.id] || []} color="#818CF8" />
                            </div>
                            <div className={`rounded-xl border p-4 ${cardSurface}`}>
                              <div className="text-xs font-semibold text-cyan-400">Network I/O</div>
                              <div className="mt-1 font-mono text-base font-semibold text-cyan-300">{statsMap[selectedContainer.id].netIO}</div>
                            </div>
                            <div className={`rounded-xl border p-4 ${cardSurface}`}>
                              <div className="text-xs font-semibold text-amber-400">Block I/O</div>
                              <div className="mt-1 font-mono text-base font-semibold text-amber-300">{statsMap[selectedContainer.id].blockIO}</div>
                            </div>
                          </div>
                        ) : (
                          <div className="text-sm text-slate-400">Sampling live stats…</div>
                        )}
                      </div>
                    )}

                    {containerTab === 'files' && (
                      <div className="flex h-full flex-col">
                        <div className="flex items-center justify-between border-b border-white/10 px-3 py-2 text-xs">
                          <div className="flex items-center gap-2 font-mono">
                            <button
                              disabled={filesPath === '/'}
                              onClick={() => {
                                const up = filesPath.split('/').slice(0, -1).join('/') || '/';
                                void loadFilesDir(up);
                              }}
                              className="rounded border border-white/10 px-2 py-0.5 disabled:opacity-40"
                            >
                              Up
                            </button>
                            <span className="text-cyan-300">{filesPath}</span>
                          </div>
                          {selectedFile && (
                            <button
                              onClick={() =>
                                void window.colimaAPI.exportContainerPath(
                                  selectedContainer.id,
                                  selectedFile.path,
                                  selectedFile.name,
                                  dockerHost
                                )
                              }
                              className="inline-flex items-center gap-1 rounded bg-indigo-600 px-2.5 py-1 text-[11px] font-semibold text-white"
                            >
                              <Download size={12} />
                              Save to Computer
                            </button>
                          )}
                        </div>
                        <div className="grid min-h-0 flex-1 grid-cols-2">
                          <div className="overflow-y-auto border-r border-white/10 p-2 text-xs">
                            {filesList.map((entry) => (
                              <button
                                key={entry.path}
                                onClick={() => {
                                  if (entry.isDirectory) {
                                    void loadFilesDir(entry.path);
                                  } else {
                                    setSelectedFile(entry);
                                    void window.colimaAPI
                                      .readContainerFile(selectedContainer.id, entry.path, dockerHost)
                                      .then(setFilePreview)
                                      .catch(() => setFilePreview('Unable to preview file'));
                                  }
                                }}
                                className={`flex w-full items-center justify-between rounded-md px-2.5 py-1.5 text-left hover:bg-white/5 ${
                                  selectedFile?.path === entry.path ? 'bg-indigo-500/20' : ''
                                }`}
                              >
                                <span className="flex items-center gap-2 truncate">
                                  {entry.isDirectory ? <Folder size={13} className="text-indigo-400" /> : <FileText size={13} className="text-slate-400" />}
                                  <span className="truncate">{entry.name}</span>
                                </span>
                                <span className="font-mono text-[10px] text-slate-500">
                                  {entry.isDirectory ? '' : formatBytes(entry.sizeBytes)}
                                </span>
                              </button>
                            ))}
                          </div>
                          <div className="overflow-y-auto bg-[#0B0E16] p-3 font-mono text-[11px] text-slate-200 whitespace-pre-wrap">
                            {filePreview || 'Select a file to preview or export'}
                          </div>
                        </div>
                      </div>
                    )}
                  </div>
                </>
              ) : (
                <div className="flex h-full items-center justify-center text-sm text-slate-400">
                  {isVMRunning ? 'No container selected' : 'Start Colima VM to inspect containers'}
                </div>
              )}
            </div>
          </div>
        )}

        {section === 'images' && (
          <div className="flex min-w-0 flex-1">
            <div className={`flex w-[360px] shrink-0 flex-col border-r ${listSurface}`}>
              <div className="flex items-center gap-2 border-b border-white/10 p-2.5">
                <input
                  value={imageSearch}
                  onChange={(e) => setImageSearch(e.target.value)}
                  placeholder="Filter images…"
                  className={`flex-1 rounded-lg border px-2.5 py-1.5 text-xs outline-none ${cardSurface}`}
                />
                <button
                  disabled={!isVMRunning}
                  onClick={() => setPullModalOpen(true)}
                  className="rounded-lg bg-purple-600 px-3 py-1.5 text-xs font-semibold text-white hover:bg-purple-500 disabled:opacity-40"
                >
                  Pull
                </button>
              </div>
              <div className="flex-1 space-y-1 overflow-y-auto p-2">
                {filteredImages.map((img) => {
                  const style = resolveWorkloadStyle(img.repository, img.tag);
                  return (
                    <button
                      key={img.id}
                      onClick={() => setSelectedImageId(img.id)}
                      className={`flex w-full items-center gap-2.5 rounded-lg border p-2 text-left transition ${
                        selectedImage?.id === img.id
                          ? 'border-purple-500/50 bg-purple-500/15'
                          : 'border-transparent hover:bg-white/5'
                      }`}
                    >
                      <SquircleIcon kind={style.kind} gradient={style.gradient} size={28} running={img.isInUse} showDot={img.isInUse} />
                      <div className="min-w-0 flex-1">
                        <div className="truncate text-xs font-semibold">{img.displayReference}</div>
                        <div className="text-[10.5px] text-slate-400">
                          <span className="text-purple-400">{img.size}</span> • {img.createdSince}
                        </div>
                      </div>
                      {img.isInUse && (
                        <span className="rounded-full bg-emerald-500/15 px-2 py-0.5 text-[10px] font-semibold text-emerald-400">In Use</span>
                      )}
                    </button>
                  );
                })}
              </div>
            </div>
            <div className={`flex-1 overflow-y-auto p-5 ${detailSurface}`}>
              {selectedImage ? (
                <div className="space-y-4">
                  <div className="flex items-center justify-between">
                    <div>
                      <h2 className="text-base font-semibold">{selectedImage.displayReference}</h2>
                      <div className="text-xs text-slate-400">
                        {selectedImage.size} • {selectedImage.imageID}
                      </div>
                    </div>
                    <div className="flex gap-2">
                      <button
                        onClick={() => setRunModalImage(selectedImage.displayReference)}
                        className="rounded-lg bg-emerald-600 px-3 py-1.5 text-xs font-semibold text-white hover:bg-emerald-500"
                      >
                        Run Container…
                      </button>
                      <button
                        onClick={() =>
                          void window.colimaAPI.removeImage(selectedImage.displayReference, selectedImage.isInUse, dockerHost).then(refreshResources)
                        }
                        className="rounded-lg border border-rose-500/35 bg-rose-500/15 px-2.5 py-1.5 text-xs font-semibold text-rose-300"
                      >
                        Delete
                      </button>
                    </div>
                  </div>
                  <div className={`rounded-xl border p-4 ${cardSurface}`}>
                    <div className="mb-2 text-xs font-semibold text-indigo-400">Layers ({imageLayers.length})</div>
                    <div className="space-y-2 font-mono text-[11px]">
                      {imageLayers.map((l, idx) => (
                        <div key={idx} className="flex gap-3 border-b border-white/5 pb-1.5">
                          <span className="w-20 shrink-0 text-right text-cyan-400">{l.size}</span>
                          <span className="break-all text-slate-300">{l.createdBy}</span>
                        </div>
                      ))}
                    </div>
                  </div>
                </div>
              ) : (
                <div className="text-sm text-slate-400">No image selected</div>
              )}
            </div>
          </div>
        )}

        {section === 'volumes' && (
          <div className="flex min-w-0 flex-1">
            <div className={`flex w-[360px] shrink-0 flex-col border-r ${listSurface}`}>
              <div className="flex items-center gap-2 border-b border-white/10 p-2.5">
                <input
                  value={volumeSearch}
                  onChange={(e) => setVolumeSearch(e.target.value)}
                  placeholder="Filter volumes…"
                  className={`flex-1 rounded-lg border px-2.5 py-1.5 text-xs outline-none ${cardSurface}`}
                />
                <button
                  disabled={!isVMRunning}
                  onClick={() =>
                    runOperation('Pruning unused volumes', () =>
                      window.colimaAPI.startStream('op', 'docker', ['volume', 'prune', '-f'], dockerHost)
                    )
                  }
                  className="rounded-lg border border-amber-500/35 bg-amber-500/15 px-2.5 py-1.5 text-xs font-semibold text-amber-300"
                >
                  Prune
                </button>
              </div>
              <div className="flex-1 space-y-1 overflow-y-auto p-2">
                {filteredVolumes.map((v) => (
                  <button
                    key={v.name}
                    onClick={() => setSelectedVolumeName(v.name)}
                    className={`flex w-full items-center gap-2.5 rounded-lg border p-2 text-left transition ${
                      selectedVolume?.name === v.name ? 'border-amber-500/50 bg-amber-500/15' : 'border-transparent hover:bg-white/5'
                    }`}
                  >
                    <SquircleIcon
                      gradient="from-amber-400 to-orange-600"
                      size={26}
                      customIcon={<HardDrive size={13} className="text-white" />}
                    />
                    <div className="min-w-0 flex-1">
                      <div className="truncate text-xs font-semibold">{v.name}</div>
                      <div className="text-[10.5px] text-amber-400">{v.composeProject || v.driver}</div>
                    </div>
                  </button>
                ))}
              </div>
            </div>
            <div className={`flex-1 p-5 ${detailSurface}`}>
              {selectedVolume ? (
                <div className={`rounded-xl border p-4 space-y-2 ${cardSurface}`}>
                  <div className="flex items-center justify-between">
                    <h2 className="font-mono text-sm font-semibold">{selectedVolume.name}</h2>
                    <button
                      onClick={() => void window.colimaAPI.removeVolume(selectedVolume.name, dockerHost).then(refreshResources)}
                      className="rounded border border-rose-500/35 bg-rose-500/15 px-2.5 py-1 text-xs text-rose-300"
                    >
                      Delete
                    </button>
                  </div>
                  <div className="font-mono text-xs text-slate-400">Mountpoint: {selectedVolume.mountpoint}</div>
                </div>
              ) : (
                <div className="text-sm text-slate-400">No volume selected</div>
              )}
            </div>
          </div>
        )}

        {section === 'networks' && (
          <div className="flex min-w-0 flex-1">
            <div className={`flex w-[360px] shrink-0 flex-col border-r ${listSurface}`}>
              <div className="border-b border-white/10 p-2.5">
                <input
                  value={networkSearch}
                  onChange={(e) => setNetworkSearch(e.target.value)}
                  placeholder="Filter networks…"
                  className={`w-full rounded-lg border px-2.5 py-1.5 text-xs outline-none ${cardSurface}`}
                />
              </div>
              <div className="flex-1 space-y-1 overflow-y-auto p-2">
                {filteredNetworks.map((n) => (
                  <button
                    key={n.id}
                    onClick={() => setSelectedNetworkId(n.id)}
                    className={`flex w-full items-center gap-2.5 rounded-lg border p-2 text-left transition ${
                      selectedNetwork?.id === n.id ? 'border-cyan-500/50 bg-cyan-500/15' : 'border-transparent hover:bg-white/5'
                    }`}
                  >
                    <SquircleIcon
                      gradient={n.isBuiltIn ? 'from-slate-600 to-slate-700' : 'from-cyan-400 to-blue-600'}
                      size={26}
                      running={!n.isBuiltIn}
                      customIcon={<Network size={13} className="text-white" />}
                    />
                    <div className="min-w-0 flex-1">
                      <div className="truncate text-xs font-semibold">{n.name}</div>
                      <div className="text-[10.5px] text-cyan-400">
                        {n.driver} • {n.scope}
                      </div>
                    </div>
                  </button>
                ))}
              </div>
            </div>
            <div className={`flex-1 p-5 ${detailSurface}`}>
              {selectedNetwork ? (
                <div className={`rounded-xl border p-4 space-y-3 ${cardSurface}`}>
                  <div className="flex items-center justify-between">
                    <h2 className="text-base font-semibold">{selectedNetwork.name}</h2>
                    {!selectedNetwork.isBuiltIn && (
                      <button
                        onClick={() => void window.colimaAPI.removeNetwork(selectedNetwork.id, dockerHost).then(refreshResources)}
                        className="rounded border border-rose-500/35 bg-rose-500/15 px-2.5 py-1 text-xs text-rose-300"
                      >
                        Delete
                      </button>
                    )}
                  </div>
                  <pre className="max-h-[420px] overflow-auto rounded-lg bg-[#0B0E16] p-3 font-mono text-[11px] text-slate-300">
                    {JSON.stringify(networkInspect || selectedNetwork, null, 2)}
                  </pre>
                </div>
              ) : (
                <div className="text-sm text-slate-400">No network selected</div>
              )}
            </div>
          </div>
        )}

        {section === 'machines' && (
          <div className="flex min-w-0 flex-1">
            <div className={`flex w-[320px] shrink-0 flex-col border-r ${listSurface}`}>
              <div className="flex items-center justify-between border-b border-white/10 p-3">
                <span className="text-xs font-semibold">Colima Machines</span>
                {fast?.hasColima && (
                  <button
                    onClick={() =>
                      setMachineModalConfig({
                        name: 'dev',
                        isExisting: false,
                        cpus: 4,
                        memoryGiB: 6,
                        diskGiB: 60,
                        minDiskGiB: 10,
                        arch: fast.arch === 'arm64' ? 'aarch64' : 'x86_64',
                        runtime: 'docker',
                        vmType: 'vz',
                        mountType: 'virtiofs',
                        kubernetes: false,
                        networkAddress: false
                      })
                    }
                    className="inline-flex items-center gap-1 rounded-md bg-emerald-600 px-2.5 py-1 text-xs font-semibold text-white"
                  >
                    <Plus size={12} />
                    New
                  </button>
                )}
              </div>
              <div className="flex-1 space-y-1 overflow-y-auto p-2">
                {(fast?.profiles || []).map((p) => {
                  const running = p.status.toLowerCase() === 'running';
                  return (
                    <button
                      key={p.name}
                      onClick={() => {
                        setSelectedMachineName(p.name);
                        setSelectedProfile(p.name);
                      }}
                      className={`flex w-full items-center gap-2.5 rounded-lg border p-2 text-left transition ${
                        selectedMachine?.name === p.name ? 'border-emerald-500/50 bg-emerald-500/15' : 'border-transparent hover:bg-white/5'
                      }`}
                    >
                      <SquircleIcon
                        gradient={running ? 'from-emerald-400 to-cyan-500' : 'from-slate-600 to-slate-700'}
                        size={28}
                        running={running}
                        showDot
                        customIcon={<Cpu size={14} className="text-white" />}
                      />
                      <div className="min-w-0 flex-1">
                        <div className="truncate text-xs font-semibold">{p.name}</div>
                        <div className="text-[10.5px] text-slate-400">
                          {p.cpus} CPU • {formatGiB(p.memory)}
                        </div>
                      </div>
                      <span className="rounded-full bg-cyan-500/15 px-2 py-0.5 text-[10px] text-cyan-300">{p.runtime}</span>
                    </button>
                  );
                })}
              </div>
            </div>

            <div className={`flex min-w-0 flex-1 flex-col ${detailSurface}`}>
              {selectedMachine ? (
                <>
                  <div className="flex items-center justify-between border-b border-white/10 px-5 py-3.5">
                    <div>
                      <h2 className="text-base font-semibold">{selectedMachine.name}</h2>
                      <div className="text-xs text-slate-400">
                        {selectedMachine.status} • {selectedMachine.cpus} vCPU • {formatGiB(selectedMachine.memory)} RAM • {selectedMachine.arch}
                      </div>
                    </div>
                    {!selectedMachine.isVirtual && (
                      <div className="flex gap-2">
                        <button
                          onClick={() =>
                            runOperation(`Configuring ${selectedMachine.name}`, () =>
                              window.colimaAPI.startMachineStream(
                                'op',
                                selectedMachine.status.toLowerCase() === 'running' ? 'stop' : 'start',
                                { profile: selectedMachine.name }
                              )
                            )
                          }
                          className={`rounded-lg px-3 py-1.5 text-xs font-semibold text-white ${
                            selectedMachine.status.toLowerCase() === 'running' ? 'bg-rose-600' : 'bg-emerald-600'
                          }`}
                        >
                          {selectedMachine.status.toLowerCase() === 'running' ? 'Stop' : 'Start'}
                        </button>
                        <button
                          onClick={() =>
                            setMachineModalConfig({
                              name: selectedMachine.name,
                              isExisting: true,
                              cpus: selectedMachine.cpus,
                              memoryGiB: Math.max(2, Math.round(selectedMachine.memory / 1073741824)),
                              diskGiB: Math.max(20, Math.round(selectedMachine.disk / 1073741824)),
                              minDiskGiB: Math.max(20, Math.round(selectedMachine.disk / 1073741824)),
                              arch: selectedMachine.arch,
                              runtime: selectedMachine.runtime,
                              vmType: 'vz',
                              mountType: fast?.activeStatus?.mount_type || 'virtiofs',
                              kubernetes: Boolean(fast?.activeStatus?.kubernetes),
                              networkAddress: Boolean(selectedMachine.address)
                            })
                          }
                          className="rounded-lg border border-white/15 px-3 py-1.5 text-xs font-semibold hover:bg-white/5"
                        >
                          Configure…
                        </button>
                      </div>
                    )}
                  </div>

                  {!selectedMachine.isVirtual && (
                    <div className={`flex gap-2 border-b px-4 py-2 ${listSurface}`}>
                      {(['overview', 'terminal', 'config'] as MachineTab[]).map((t) => (
                        <button
                          key={t}
                          onClick={() => setMachineTab(t)}
                          className={`rounded-lg px-3 py-1 text-xs font-medium capitalize ${
                            machineTab === t ? 'bg-gradient-to-r from-emerald-500 to-cyan-600 text-white' : 'text-slate-400 hover:bg-white/5'
                          }`}
                        >
                          {t === 'terminal' ? 'SSH Terminal' : t === 'config' ? 'Config YAML' : 'Overview'}
                        </button>
                      ))}
                    </div>
                  )}

                  <div className="min-h-0 flex-1 overflow-hidden">
                    {machineTab === 'overview' && (
                      <div className="space-y-4 overflow-y-auto p-5 text-xs">
                        <div className={`rounded-xl border p-4 ${cardSurface}`}>
                          <div className="mb-2 font-semibold text-emerald-400">Machine Specs</div>
                          <div className="grid grid-cols-2 gap-2 font-mono">
                            <span className="text-slate-400">Driver:</span>
                            <span>{fast?.activeStatus?.driver || (selectedMachine.isVirtual ? 'Native Docker Engine' : 'Lima')}</span>
                            <span className="text-slate-400">Socket:</span>
                            <span className="text-cyan-400">{fast?.activeStatus?.docker_socket || 'default'}</span>
                          </div>
                        </div>
                      </div>
                    )}
                    {machineTab === 'terminal' && selectedMachine.status.toLowerCase() === 'running' && !selectedMachine.isVirtual && (
                      <TerminalPane sessionId={`ssh-${selectedMachine.name}`} mode="colima" target={selectedMachine.name} />
                    )}
                    {machineTab === 'config' && !selectedMachine.isVirtual && (
                      <div className="flex h-full flex-col">
                        <div className="flex items-center justify-between border-b border-white/10 px-4 py-2 text-xs">
                          <span className="text-slate-400">~/.colima/{selectedMachine.name}/colima.yaml</span>
                          <div className="flex items-center gap-2">
                            {yamlNote && <span className="text-emerald-400">{yamlNote}</span>}
                            <button
                              onClick={() =>
                                void window.colimaAPI.writeColimaYAML(selectedMachine.name, yamlText).then(() => setYamlNote('Saved'))
                              }
                              className="rounded bg-emerald-600 px-3 py-1 font-semibold text-white"
                            >
                              Save
                            </button>
                          </div>
                        </div>
                        <textarea
                          value={yamlText}
                          onChange={(e) => setYamlText(e.target.value)}
                          className="flex-1 resize-none bg-[#0B0E16] p-3 font-mono text-xs text-slate-200 outline-none"
                        />
                      </div>
                    )}
                  </div>
                </>
              ) : (
                <div className="flex h-full items-center justify-center text-sm text-slate-400">No machine selected</div>
              )}
            </div>
          </div>
        )}
      </div>

      {/* Streaming Operation Drawer */}
      {opExpanded && (
        <div className="border-t border-white/10 bg-[#0B0E16]">
          <div className="flex items-center justify-between px-4 py-1.5 text-xs">
            <span className="font-semibold text-indigo-300">{opTitle}</span>
            <div className="flex items-center gap-2">
              {opRunning ? (
                <button
                  onClick={() => void window.colimaAPI.stopStream('op')}
                  className="rounded bg-rose-600 px-2 py-0.5 text-[11px] font-semibold text-white"
                >
                  Cancel
                </button>
              ) : (
                <button onClick={() => setOpExpanded(false)} className="text-slate-400 hover:text-white">
                  Hide
                </button>
              )}
            </div>
          </div>
          <div className="h-32 overflow-y-auto px-4 pb-2 font-mono text-[11px] text-slate-300">
            {opLogs.map((l, i) => (
              <div key={i}>{l}</div>
            ))}
          </div>
        </div>
      )}

      {/* Pull Image Modal */}
      {pullModalOpen && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/60">
          <div className={`w-[420px] rounded-2xl border p-5 shadow-2xl ${cardSurface}`}>
            <div className="mb-3 flex items-center justify-between">
              <h3 className="text-sm font-semibold">Pull Docker Image</h3>
              <button onClick={() => setPullModalOpen(false)}>
                <X size={15} />
              </button>
            </div>
            <input
              value={pullRef}
              onChange={(e) => setPullRef(e.target.value)}
              placeholder="e.g. nginx:alpine"
              className="mb-4 w-full rounded-lg border border-white/15 bg-[#0E111A] px-3 py-2 text-xs outline-none"
            />
            <div className="flex justify-end gap-2">
              <button onClick={() => setPullModalOpen(false)} className="rounded-lg px-3 py-1.5 text-xs text-slate-300">
                Cancel
              </button>
              <button
                onClick={() => {
                  setPullModalOpen(false);
                  runOperation(`Pulling ${pullRef}`, () =>
                    window.colimaAPI.startStream('op', 'docker', ['pull', pullRef.trim()], dockerHost)
                  );
                }}
                className="rounded-lg bg-purple-600 px-3 py-1.5 text-xs font-semibold text-white"
              >
                Pull Image
              </button>
            </div>
          </div>
        </div>
      )}

      {/* Run Container Modal */}
      {runModalImage !== null && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/60">
          <div className={`w-[460px] rounded-2xl border p-5 shadow-2xl ${cardSurface}`}>
            <div className="mb-3 flex items-center justify-between">
              <h3 className="text-sm font-semibold">Run Container</h3>
              <button onClick={() => setRunModalImage(null)}>
                <X size={15} />
              </button>
            </div>
            <div className="space-y-2.5 text-xs">
              <input
                value={runModalImage}
                onChange={(e) => setRunModalImage(e.target.value)}
                placeholder="Image (e.g. nginx:alpine)"
                className="w-full rounded-lg border border-white/15 bg-[#0E111A] px-3 py-2 outline-none"
              />
              <input
                value={runName}
                onChange={(e) => setRunName(e.target.value)}
                placeholder="Container name (optional)"
                className="w-full rounded-lg border border-white/15 bg-[#0E111A] px-3 py-2 outline-none"
              />
              <input
                value={runPorts}
                onChange={(e) => setRunPorts(e.target.value)}
                placeholder="Ports comma-separated (e.g. 8080:80)"
                className="w-full rounded-lg border border-white/15 bg-[#0E111A] px-3 py-2 outline-none"
              />
              <input
                value={runEnv}
                onChange={(e) => setRunEnv(e.target.value)}
                placeholder="Env vars comma-separated (e.g. PORT=3000)"
                className="w-full rounded-lg border border-white/15 bg-[#0E111A] px-3 py-2 outline-none"
              />
            </div>
            <div className="mt-4 flex justify-end gap-2">
              <button onClick={() => setRunModalImage(null)} className="rounded-lg px-3 py-1.5 text-xs text-slate-300">
                Cancel
              </button>
              <button
                onClick={() => {
                  const img = runModalImage.trim();
                  if (!img) return;
                  void window.colimaAPI
                    .runContainer(
                      {
                        image: img,
                        name: runName || undefined,
                        ports: runPorts.split(',').map((s) => s.trim()).filter(Boolean),
                        envVars: runEnv.split(',').map((s) => s.trim()).filter(Boolean)
                      },
                      dockerHost
                    )
                    .then(() => {
                      setRunModalImage(null);
                      setSection('containers');
                      void refreshFast();
                    })
                    .catch((err) => setErrorBanner(err instanceof Error ? err.message : String(err)));
                }}
                className="rounded-lg bg-emerald-600 px-3 py-1.5 text-xs font-semibold text-white"
              >
                Run Container
              </button>
            </div>
          </div>
        </div>
      )}

      {/* Machine Config Modal */}
      {machineModalConfig && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/60">
          <div className={`w-[460px] rounded-2xl border p-5 shadow-2xl ${cardSurface}`}>
            <div className="mb-3 flex items-center justify-between">
              <h3 className="text-sm font-semibold">
                {machineModalConfig.isExisting ? `Configure ${machineModalConfig.name}` : 'Create New Colima Machine'}
              </h3>
              <button onClick={() => setMachineModalConfig(null)}>
                <X size={15} />
              </button>
            </div>
            <div className="space-y-3 text-xs">
              {!machineModalConfig.isExisting && (
                <input
                  value={machineModalConfig.name}
                  onChange={(e) => setMachineModalConfig({ ...machineModalConfig, name: e.target.value })}
                  placeholder="Profile name"
                  className="w-full rounded-lg border border-white/15 bg-[#0E111A] px-3 py-2 outline-none"
                />
              )}
              <div className="grid grid-cols-3 gap-2">
                <label className="space-y-1">
                  <span className="text-slate-400">CPUs</span>
                  <input
                    type="number"
                    min={1}
                    max={32}
                    value={machineModalConfig.cpus}
                    onChange={(e) => setMachineModalConfig({ ...machineModalConfig, cpus: Number(e.target.value) || 2 })}
                    className="w-full rounded-lg border border-white/15 bg-[#0E111A] px-2.5 py-1.5"
                  />
                </label>
                <label className="space-y-1">
                  <span className="text-slate-400">RAM (GiB)</span>
                  <input
                    type="number"
                    min={1}
                    max={64}
                    value={machineModalConfig.memoryGiB}
                    onChange={(e) => setMachineModalConfig({ ...machineModalConfig, memoryGiB: Number(e.target.value) || 4 })}
                    className="w-full rounded-lg border border-white/15 bg-[#0E111A] px-2.5 py-1.5"
                  />
                </label>
                <label className="space-y-1">
                  <span className="text-slate-400">Disk (GiB)</span>
                  <input
                    type="number"
                    min={machineModalConfig.minDiskGiB}
                    max={512}
                    value={machineModalConfig.diskGiB}
                    onChange={(e) => setMachineModalConfig({ ...machineModalConfig, diskGiB: Number(e.target.value) || 60 })}
                    className="w-full rounded-lg border border-white/15 bg-[#0E111A] px-2.5 py-1.5"
                  />
                </label>
              </div>
              <label className="flex items-center gap-2">
                <input
                  type="checkbox"
                  checked={machineModalConfig.kubernetes}
                  onChange={(e) => setMachineModalConfig({ ...machineModalConfig, kubernetes: e.target.checked })}
                />
                Enable Kubernetes (k3s)
              </label>
            </div>
            <div className="mt-4 flex justify-end gap-2">
              <button onClick={() => setMachineModalConfig(null)} className="rounded-lg px-3 py-1.5 text-xs text-slate-300">
                Cancel
              </button>
              <button
                onClick={() => {
                  const cfg = machineModalConfig;
                  setMachineModalConfig(null);
                  runOperation(`Applying ${cfg.name}`, () =>
                    window.colimaAPI.startMachineStream('op', 'apply', { profile: cfg.name, config: cfg })
                  );
                }}
                className="rounded-lg bg-emerald-600 px-3 py-1.5 text-xs font-semibold text-white"
              >
                Apply & Start
              </button>
            </div>
          </div>
        </div>
      )}

      {/* Connect AI Agent (MCP) Modal */}
      {showMCPModal && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/60 p-4">
          <div className={`w-[580px] rounded-2xl border p-5 shadow-2xl ${cardSurface}`}>
            <div className="mb-3 flex items-center justify-between">
              <div className="flex items-center gap-2.5">
                <SquircleIcon gradient="from-indigo-500 to-purple-600" size={30} running customIcon={<Sparkles size={14} className="text-white" />} />
                <div>
                  <h3 className="text-sm font-semibold">Connect AI Agent (MCP)</h3>
                  <p className="text-[11px] text-slate-400">Zero-config Model Context Protocol server over stdio + Agent CLI</p>
                </div>
              </div>
              <button onClick={() => setShowMCPModal(false)} className="rounded p-1 hover:bg-white/10">
                <X size={15} />
              </button>
            </div>

            <div className="space-y-3 text-xs">
              {[
                {
                  key: 'claude',
                  label: 'Claude Code CLI',
                  value: 'claude mcp add colima-desktop -- npx -y github:Codek365/colima-desktop'
                },
                {
                  key: 'json',
                  label: 'Cursor / Claude Desktop / Windsurf (mcpServers JSON)',
                  value: JSON.stringify(
                    {
                      mcpServers: {
                        'colima-desktop': {
                          command: 'npx',
                          args: ['-y', 'github:Codek365/colima-desktop']
                        }
                      }
                    },
                    null,
                    2
                  )
                },
                {
                  key: 'cli',
                  label: 'Agent CLI Diagnostics',
                  value: 'npx -y github:Codek365/colima-desktop diagnose --json'
                }
              ].map((entry) => (
                <div key={entry.key} className="space-y-1">
                  <div className="flex items-center justify-between">
                    <span className="font-semibold text-slate-400">{entry.label}</span>
                    <button
                      onClick={() => {
                        void window.colimaAPI.copyText(entry.value);
                        setMcpCopiedKey(entry.key);
                        setTimeout(() => setMcpCopiedKey((curr) => (curr === entry.key ? null : curr)), 1500);
                      }}
                      className="rounded border border-white/15 bg-white/5 px-2 py-0.5 text-[11px] font-medium hover:bg-white/10"
                    >
                      {mcpCopiedKey === entry.key ? 'Copied' : 'Copy'}
                    </button>
                  </div>
                  <pre className="overflow-x-auto rounded-lg border border-white/10 bg-[#0A0D15] p-2.5 font-mono text-[11px] text-indigo-200">
                    {entry.value}
                  </pre>
                </div>
              ))}

              <div className="rounded-lg border border-white/10 bg-[#0A0D15]/70 p-2.5 text-[11px] text-slate-300">
                <div className="mb-1 font-semibold text-slate-200">6 Guarded Tools</div>
                <div>
                  <code>colima_diagnose_runtime</code>, <code>colima_list_stacks_and_ports</code>,{' '}
                  <code>colima_diagnose_container</code>, <code>colima_tail_logs</code>,{' '}
                  <code>colima_manage_lifecycle</code>, and confirmation-gated <code>colima_prune_unused</code>. Env secrets are automatically redacted.
                </div>
              </div>
            </div>

            <div className="mt-4 flex justify-end">
              <button
                onClick={() => setShowMCPModal(false)}
                className="rounded-lg bg-indigo-600 px-3.5 py-1.5 text-xs font-semibold text-white hover:bg-indigo-500"
              >
                Done
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
}

const ContainerRow: React.FC<{
  container: ContainerSummary;
  selected: boolean;
  stats?: ContainerStatsSample;
  onSelect: () => void;
  onToggle: () => void;
  onTerminal: () => void;
}> = ({ container, selected, stats, onSelect, onToggle, onTerminal }) => {
  const running = container.state === 'running';
  const style = resolveWorkloadStyle(container.image, container.name);

  return (
    <div
      onClick={onSelect}
      className={`group cursor-pointer rounded-xl border p-2 transition ${
        selected
          ? 'border-indigo-500/55 bg-gradient-to-r from-indigo-500/20 to-blue-500/10'
          : 'border-transparent hover:border-white/10 hover:bg-white/5'
      }`}
    >
      <div className="flex items-center gap-2.5">
        <SquircleIcon kind={style.kind} gradient={style.gradient} size={28} running={running} showDot />
        <div className="min-w-0 flex-1">
          <div className="truncate text-xs font-semibold">{container.composeService || container.name}</div>
          <div className="truncate text-[10.5px] text-slate-400">{container.image}</div>
        </div>
        <div className="flex items-center gap-1 opacity-0 transition group-hover:opacity-100">
          <button
            onClick={(e) => {
              e.stopPropagation();
              onToggle();
            }}
            className={`rounded p-1 ${running ? 'bg-rose-500/15 text-rose-400' : 'bg-emerald-500/15 text-emerald-400'}`}
          >
            {running ? <Square size={11} /> : <Play size={11} />}
          </button>
          {running && (
            <button
              onClick={(e) => {
                e.stopPropagation();
                onTerminal();
              }}
              className="rounded bg-cyan-500/15 p-1 text-cyan-400"
            >
              <TerminalIcon size={11} />
            </button>
          )}
        </div>
        {running && stats && (
          <div className="text-right font-mono text-[10px] group-hover:hidden">
            <div className="font-semibold text-emerald-400">{stats.cpuPercent.toFixed(1)}%</div>
            <div className="text-indigo-300">{stats.memUsageText.split(' / ')[0]}</div>
          </div>
        )}
      </div>

      {container.ports.some((p) => p.isPublished) && (
        <div className="mt-1.5 flex flex-wrap gap-1 pl-9">
          {container.ports
            .filter((p) => p.isPublished)
            .slice(0, 3)
            .map((p) => (
              <button
                key={p.id}
                onClick={(e) => {
                  e.stopPropagation();
                  if (p.isLikelyHTTP && p.localhostURL) void window.colimaAPI.openExternalURL(p.localhostURL);
                  else if (p.hostPort) void window.colimaAPI.copyText(`localhost:${p.hostPort}`);
                }}
                className={`inline-flex items-center gap-0.5 rounded px-1.5 py-0.5 font-mono text-[10px] font-semibold ${
                  p.isLikelyHTTP ? 'bg-cyan-500/15 text-cyan-300' : 'bg-indigo-500/15 text-indigo-300'
                }`}
              >
                {p.isLikelyHTTP && <ArrowUpRight size={9} />}
                {p.displayBadge}
              </button>
            ))}
        </div>
      )}
    </div>
  );
};
