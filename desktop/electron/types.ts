export interface ColimaProfile {
  name: string;
  status: string;
  arch: string;
  cpus: number;
  memory: number;
  disk: number;
  runtime: string;
  address?: string;
  isVirtual?: boolean;
}

export interface ColimaStatusDetail {
  display_name?: string;
  driver?: string;
  arch?: string;
  runtime?: string;
  mount_type?: string;
  docker_socket?: string;
  containerd_socket?: string;
  kubernetes?: boolean;
  cpu?: number;
  memory?: number;
  disk?: number;
}

export interface ColimaVMStats {
  load1: number;
  load5: number;
  load15: number;
  cpuCores: number;
  memTotalBytes: number;
  memUsedBytes: number;
  diskTotalBytes: number;
  diskUsedBytes: number;
}

export interface ColimaMachineConfig {
  name: string;
  isExisting: boolean;
  cpus: number;
  memoryGiB: number;
  diskGiB: number;
  minDiskGiB: number;
  arch: string;
  runtime: string;
  vmType: string;
  mountType: string;
  kubernetes: boolean;
  networkAddress: boolean;
}

export interface PortMapping {
  id: string;
  hostIP?: string;
  hostPort?: number;
  containerPort: number;
  proto: string;
  isPublished: boolean;
  displayBadge: string;
  isLikelyHTTP: boolean;
  localhostURL?: string;
}

export interface ContainerSummary {
  id: string;
  name: string;
  image: string;
  command: string;
  createdAt: string;
  state: string;
  status: string;
  healthStatus: string;
  ports: PortMapping[];
  labels: Record<string, string>;
  runningFor: string;
  mountsSummary: string;
  networksSummary: string;
  composeProject?: string;
  composeService?: string;
  composeWorkingDir?: string;
}

export interface ComposeStackGroup {
  name: string;
  workingDir?: string;
  containers: ContainerSummary[];
  runningCount: number;
}

export interface ContainerStatsSample {
  id: string;
  name: string;
  cpuPercent: number;
  memUsageText: string;
  memPercent: number;
  netIO: string;
  blockIO: string;
  pids: number;
}

export interface ImageSummary {
  id: string;
  imageID: string;
  repository: string;
  tag: string;
  displayReference: string;
  size: string;
  createdSince: string;
  createdAt: string;
  containersCount: number;
  isInUse: boolean;
}

export interface ImageHistoryLayer {
  layerID: string;
  createdBy: string;
  createdSince: string;
  size: string;
  comment: string;
}

export interface VolumeSummary {
  name: string;
  driver: string;
  scope: string;
  mountpoint: string;
  labels: Record<string, string>;
  composeProject?: string;
  isAnonymous: boolean;
}

export interface NetworkSummary {
  id: string;
  name: string;
  driver: string;
  scope: string;
  ipv4: boolean;
  ipv6: boolean;
  isInternal: boolean;
  createdAt: string;
  labels: Record<string, string>;
  isBuiltIn: boolean;
  composeProject?: string;
}

export interface ContainerFileEntry {
  name: string;
  path: string;
  isDirectory: boolean;
  isSymlink: boolean;
  linkTarget?: string;
  permissions: string;
  sizeBytes: number;
  modifiedText: string;
}

export interface SystemDiskUsageItem {
  Type: string;
  TotalCount: string;
  Active: string;
  Size: string;
  Reclaimable: string;
}

export interface FastStateSnapshot {
  platform: string;
  arch: string;
  hasColima: boolean;
  hasDocker: boolean;
  hasWSL: boolean;
  profiles: ColimaProfile[];
  activeProfileName: string;
  activeStatus: ColimaStatusDetail | null;
  containers: ContainerSummary[];
  stacks: ComposeStackGroup[];
  standaloneContainers: ContainerSummary[];
  error?: string;
}

export interface ResourcesSnapshot {
  images: ImageSummary[];
  volumes: VolumeSummary[];
  networks: NetworkSummary[];
  diskUsage: SystemDiskUsageItem[];
  reclaimableSummary: string;
}
