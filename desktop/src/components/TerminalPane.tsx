import React, { useEffect, useRef, useState } from 'react';
import { Terminal as XTerm } from '@xterm/xterm';
import { FitAddon } from '@xterm/addon-fit';
import '@xterm/xterm/css/xterm.css';
import { RotateCw } from 'lucide-react';

interface TerminalPaneProps {
  sessionId: string;
  mode: 'container' | 'colima';
  target: string;
  dockerHost?: string | null;
}

export const TerminalPane: React.FC<TerminalPaneProps> = ({ sessionId, mode, target, dockerHost }) => {
  const containerRef = useRef<HTMLDivElement>(null);
  const [status, setStatus] = useState<string>('Connected');
  const [nonce, setNonce] = useState(0);

  useEffect(() => {
    const el = containerRef.current;
    if (!el) return;

    const term = new XTerm({
      cursorBlink: true,
      fontSize: 12.5,
      fontFamily: 'ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, monospace',
      theme: {
        background: '#0E111A',
        foreground: '#E2E8F0',
        cursor: '#818CF8',
        selectionBackground: 'rgba(99, 102, 241, 0.35)'
      }
    });
    const fitAddon = new FitAddon();
    term.loadAddon(fitAddon);
    term.open(el);
    fitAddon.fit();

    setStatus('Connected (Interactive)');

    const offData = window.colimaAPI.onShellData(({ sessionId: sid, data }) => {
      if (sid === sessionId) term.write(data);
    });
    const offExit = window.colimaAPI.onShellExit(({ sessionId: sid, code }) => {
      if (sid === sessionId) {
        setStatus(`Exited (${code})`);
        term.writeln(`\r\n[Session exited with status ${code}]`);
      }
    });

    const disposable = term.onData((data) => {
      void window.colimaAPI.writeShell(sessionId, data);
    });

    const observer = new ResizeObserver(() => {
      try {
        fitAddon.fit();
      } catch {
        // ignore resize race
      }
    });
    observer.observe(el);

    void window.colimaAPI.startShell(sessionId, mode, target, dockerHost);

    return () => {
      observer.disconnect();
      disposable.dispose();
      offData();
      offExit();
      void window.colimaAPI.killShell(sessionId);
      term.dispose();
    };
  }, [sessionId, mode, target, dockerHost, nonce]);

  return (
    <div className="flex h-full flex-col bg-[#0E111A]">
      <div className="flex items-center justify-between border-b border-white/10 bg-[#121622] px-3 py-1.5 text-xs">
        <div className="flex items-center gap-2">
          <span
            className={`h-2 w-2 rounded-full ${
              status.startsWith('Connected') ? 'bg-emerald-400 shadow-[0_0_6px_rgba(16,185,129,0.75)]' : 'bg-slate-500'
            }`}
          />
          <span className="text-slate-300">{status}</span>
        </div>
        <button
          onClick={() => setNonce((n) => n + 1)}
          className="inline-flex items-center gap-1 rounded-md border border-cyan-500/30 bg-cyan-500/15 px-2.5 py-1 text-[11px] font-medium text-cyan-300 hover:bg-cyan-500/25"
        >
          <RotateCw size={11} />
          Reconnect
        </button>
      </div>
      <div ref={containerRef} className="min-h-0 flex-1 p-2" />
    </div>
  );
};
