import React from 'react';
import {
  Box,
  Cloud,
  Database,
  GitBranch,
  Globe,
  Leaf,
  Terminal,
  Zap
} from 'lucide-react';
import { WorkloadKind } from '../theme';

interface SquircleIconProps {
  kind?: WorkloadKind;
  gradient: string;
  size?: number;
  running?: boolean;
  showDot?: boolean;
  customIcon?: React.ReactNode;
}

export const SquircleIcon: React.FC<SquircleIconProps> = ({
  kind = 'generic',
  gradient,
  size = 28,
  running = true,
  showDot = false,
  customIcon
}) => {
  const iconSize = Math.round(size * 0.5);
  const renderSymbol = () => {
    if (customIcon) return customIcon;
    switch (kind) {
      case 'postgres':
      case 'mysql':
        return <Database size={iconSize} className="text-white" />;
      case 'redis':
        return <Zap size={iconSize} className="text-white" />;
      case 'proxy':
        return <GitBranch size={iconSize} className="text-white" />;
      case 'cloudflared':
        return <Cloud size={iconSize} className="text-white" />;
      case 'python':
      case 'linux':
        return <Terminal size={iconSize} className="text-white" />;
      case 'web':
        return <Globe size={iconSize} className="text-white" />;
      case 'mongo':
        return <Leaf size={iconSize} className="text-white" />;
      default:
        return <Box size={iconSize} className="text-white" />;
    }
  };

  return (
    <div className="relative shrink-0" style={{ width: size, height: size }}>
      <div
        className={`flex h-full w-full items-center justify-center rounded-[28%] bg-gradient-to-br ${gradient} border border-white/20 shadow-md ${
          running ? 'opacity-100' : 'opacity-55'
        }`}
      >
        {renderSymbol()}
      </div>
      {showDot && (
        <span
          className={`absolute -bottom-0.5 -right-0.5 h-2.5 w-2.5 rounded-full border-2 border-[#121622] ${
            running ? 'bg-emerald-400 shadow-[0_0_6px_rgba(16,185,129,0.75)]' : 'bg-slate-500'
          }`}
        />
      )}
    </div>
  );
};
