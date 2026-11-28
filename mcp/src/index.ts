#!/usr/bin/env node
import {
  acceptedContent,
  CLIENT_CAPABILITIES_META_KEY,
  inputRequired,
  inputResponse,
  McpServer,
  type CallToolResult,
  type ClientCapabilities,
  type InputRequiredResult
} from "@modelcontextprotocol/server";
import { serveStdio } from "@modelcontextprotocol/server/stdio";
import * as z from "zod/v4";
import {
  diagnoseContainer,
  diagnoseRuntime,
  getPrunePreview,
  listStacksAndPorts,
  manageLifecycle,
  pruneUnused,
  tailLogs
} from "./engine.js";
import { redactInlineSecrets } from "./redact.js";

const VERSION = "1.1.0";
const CHARACTER_LIMIT = 25_000;

function truncateText(text: string): string {
  if (text.length <= CHARACTER_LIMIT) return text;
  const notice = "\n...[TRUNCATED: response exceeded 25,000 characters. Use smaller limit, pagination offset, or fewer log lines.]";
  return `${text.slice(0, CHARACTER_LIMIT - notice.length)}${notice}`;
}

function okResult<T extends Record<string, unknown>>(payload: T): CallToolResult {
  const serialized = truncateText(JSON.stringify(payload, null, 2));
  return {
    content: [{ type: "text", text: serialized }],
    structuredContent: payload
  };
}

function errorResult(message: string): CallToolResult {
  const safeMsg = truncateText(redactInlineSecrets(message));
  return {
    isError: true,
    content: [{ type: "text", text: safeMsg }]
  };
}

function buildServer(): McpServer {
  const server = new McpServer(
    {
      name: "colima-desktop-mcp",
      version: VERSION
    },
    {
      capabilities: {
        tools: {}
      }
    }
  );

  // 1. colima_diagnose_runtime
  server.registerTool(
    "colima_diagnose_runtime",
    {
      title: "Diagnose Colima & Docker Runtime",
      description:
        "Inspect host OS/architecture, Colima VM profiles, Docker CLI/daemon reachability, active context, socket path, and actionable remediation steps.",
      inputSchema: z
        .object({
          profile: z
            .string()
            .min(1)
            .max(64)
            .optional()
            .describe("Colima profile name to inspect (defaults to 'default').")
        })
        .strict(),
      annotations: {
        readOnlyHint: true,
        destructiveHint: false,
        idempotentHint: true,
        openWorldHint: false
      }
    },
    async ({ profile }) => {
      try {
        const result = await diagnoseRuntime(profile);
        return okResult(result as unknown as Record<string, unknown>);
      } catch (err) {
        return errorResult(err instanceof Error ? err.message : String(err));
      }
    }
  );

  // 2. colima_list_stacks_and_ports
  server.registerTool(
    "colima_list_stacks_and_ports",
    {
      title: "List Compose Stacks, Containers, and Published Ports",
      description:
        "List containers grouped by Docker Compose stack with state, image, and published localhost URLs/port bindings.",
      inputSchema: z
        .object({
          includeStopped: z
            .boolean()
            .optional()
            .describe("Include stopped/exited containers (default: true)."),
          limit: z
            .number()
            .int()
            .min(1)
            .max(200)
            .optional()
            .describe("Maximum number of containers to return (default: 50, max: 200)."),
          offset: z
            .number()
            .int()
            .min(0)
            .optional()
            .describe("Pagination offset into container list (default: 0).")
        })
        .strict(),
      annotations: {
        readOnlyHint: true,
        destructiveHint: false,
        idempotentHint: true,
        openWorldHint: false
      }
    },
    async ({ includeStopped, limit, offset }) => {
      try {
        const result = await listStacksAndPorts({ includeStopped, limit, offset });
        return okResult(result as unknown as Record<string, unknown>);
      } catch (err) {
        return errorResult(err instanceof Error ? err.message : String(err));
      }
    }
  );

  // 3. colima_diagnose_container
  server.registerTool(
    "colima_diagnose_container",
    {
      title: "Diagnose a Container",
      description:
        "Inspect a single container's runtime state, exit code, OOM status, health, mounts, ports, redacted environment variables, recent logs, and diagnostic hints.",
      inputSchema: z
        .object({
          container: z
            .string()
            .min(1)
            .max(128)
            .describe("Container name or ID to inspect."),
          logLines: z
            .number()
            .int()
            .min(1)
            .max(300)
            .optional()
            .describe("Number of trailing log lines to include (default: 60, max: 300).")
        })
        .strict(),
      annotations: {
        readOnlyHint: true,
        destructiveHint: false,
        idempotentHint: true,
        openWorldHint: false
      }
    },
    async ({ container, logLines }) => {
      try {
        const result = await diagnoseContainer(container, logLines);
        return okResult(result as unknown as Record<string, unknown>);
      } catch (err) {
        return errorResult(err instanceof Error ? err.message : String(err));
      }
    }
  );

  // 4. colima_tail_logs
  server.registerTool(
    "colima_tail_logs",
    {
      title: "Tail Redacted Container, Colima VM, or Docker Event Logs",
      description:
        "Fetch recent redacted log lines for a container, a Colima VM profile, or bounded Docker daemon events.",
      inputSchema: z
        .object({
          target: z
            .enum(["container", "colima", "docker-events"])
            .describe("Log source to inspect."),
          name: z
            .string()
            .min(1)
            .max(128)
            .optional()
            .describe("Container name or ID (required when target='container')."),
          profile: z
            .string()
            .min(1)
            .max(64)
            .optional()
            .describe("Colima profile name when target='colima' (default: 'default')."),
          lines: z
            .number()
            .int()
            .min(1)
            .max(500)
            .optional()
            .describe("Maximum number of lines to return (default: 100, max: 500)."),
          since: z
            .string()
            .min(1)
            .max(64)
            .optional()
            .describe("Optional duration or RFC3339 timestamp filter, e.g. '15m' or '1h'.")
        })
        .strict(),
      annotations: {
        readOnlyHint: true,
        destructiveHint: false,
        idempotentHint: true,
        openWorldHint: false
      }
    },
    async ({ target, name, profile, lines, since }) => {
      try {
        const result = await tailLogs({ target, name, profile, lines, since });
        return okResult(result as unknown as Record<string, unknown>);
      } catch (err) {
        return errorResult(err instanceof Error ? err.message : String(err));
      }
    }
  );

  // 5. colima_manage_lifecycle
  server.registerTool(
    "colima_manage_lifecycle",
    {
      title: "Start, Stop, or Restart Colima VM or Container",
      description:
        "Safely start, stop, or restart a Colima VM profile or an individual Docker container. Does not delete volumes or prune data.",
      inputSchema: z
        .object({
          target: z
            .enum(["colima", "container"])
            .describe("Whether to control a Colima VM profile or a Docker container."),
          action: z
            .enum(["start", "stop", "restart"])
            .describe("Lifecycle action to execute."),
          name: z
            .string()
            .min(1)
            .max(128)
            .optional()
            .describe("Container name or ID (required when target='container')."),
          profile: z
            .string()
            .min(1)
            .max(64)
            .optional()
            .describe("Colima profile name when target='colima' (default: 'default')."),
          cpu: z
            .number()
            .int()
            .min(1)
            .max(64)
            .optional()
            .describe("Optional CPU count when starting Colima."),
          memoryGb: z
            .number()
            .int()
            .min(1)
            .max(256)
            .optional()
            .describe("Optional memory allocation in GiB when starting Colima."),
          diskGb: z
            .number()
            .int()
            .min(8)
            .max(2048)
            .optional()
            .describe("Optional disk size in GiB when starting Colima."),
          runtime: z
            .enum(["docker", "containerd"])
            .optional()
            .describe("Optional container runtime when starting Colima.")
        })
        .strict(),
      annotations: {
        readOnlyHint: false,
        destructiveHint: false,
        idempotentHint: false,
        openWorldHint: false
      }
    },
    async ({ target, action, name, profile, cpu, memoryGb, diskGb, runtime }) => {
      try {
        const result = await manageLifecycle({
          target,
          action,
          name,
          profile,
          cpu,
          memoryGb,
          diskGb,
          runtime
        });
        return okResult(result as unknown as Record<string, unknown>);
      } catch (err) {
        return errorResult(err instanceof Error ? err.message : String(err));
      }
    }
  );

  // 6. colima_prune_unused (Destructive -> MRTR Elicitation + confirm fallback)
  server.registerTool(
    "colima_prune_unused",
    {
      title: "Prune Unused Containers, Images, Volumes, or Build Cache",
      description:
        "Remove unused Docker artifacts after explicit user confirmation. Uses MCP elicitation when supported, or requires confirm=true after user approval.",
      inputSchema: z
        .object({
          scope: z
            .enum(["containers", "images", "volumes", "build-cache", "system"])
            .describe("Resource category of unused artifacts to prune."),
          confirm: z
            .boolean()
            .optional()
            .describe("Explicit confirmation flag for clients without MCP elicitation support.")
        })
        .strict(),
      annotations: {
        readOnlyHint: false,
        destructiveHint: true,
        idempotentHint: false,
        openWorldHint: false
      }
    },
    async ({ scope, confirm }, ctx): Promise<CallToolResult | InputRequiredResult> => {
      try {
        const confirmationSchema = z.object({ confirm: z.boolean() });
        const elicited = acceptedContent(ctx.mcpReq.inputResponses, "confirm", confirmationSchema);

        if (elicited?.confirm === true) {
          const result = await pruneUnused(scope);
          return okResult(result as unknown as Record<string, unknown>);
        }

        const responseView = inputResponse(ctx.mcpReq.inputResponses, "confirm");
        if (responseView.kind === "elicit" && responseView.action !== "accept") {
          return okResult({
            cancelled: true,
            scope,
            message: `Prune for '${scope}' was cancelled (${responseView.action}). No resources were deleted.`
          });
        }

        if (confirm === true) {
          const result = await pruneUnused(scope);
          return okResult(result as unknown as Record<string, unknown>);
        }

        const clientCaps =
          ((ctx.mcpReq._meta as Record<string, ClientCapabilities | undefined> | undefined)?.[
            CLIENT_CAPABILITIES_META_KEY
          ] ?? server.server.getClientCapabilities()) as ClientCapabilities | undefined;
        const canElicit = Boolean(clientCaps?.elicitation);
        const preview = await getPrunePreview();

        if (canElicit) {
          const previewSummary = preview.summary
            .map((s) => `${s.type}: ${s.reclaimable} reclaimable`)
            .join("; ");
          return inputRequired({
            inputRequests: {
              confirm: inputRequired.elicit({
                message: `Confirm permanent pruning of unused '${scope}'. Current disk summary: ${previewSummary || "unavailable"}.`,
                requestedSchema: confirmationSchema
              })
            }
          });
        }

        return okResult({
          confirmRequired: true,
          scope,
          preview: preview.summary,
          message:
            `Refusing to prune '${scope}' without confirmation. Ask the user to approve this permanent deletion, then call colima_prune_unused with { scope: "${scope}", confirm: true }.`
        });
      } catch (err) {
        return errorResult(err instanceof Error ? err.message : String(err));
      }
    }
  );

  return server;
}

function printCliHelp(): void {
  process.stdout.write(`colima-desktop-mcp v${VERSION}
Zero-config MCP server and CLI diagnostics bridge for Colima Desktop.

Usage:
  colima-desktop-mcp [--stdio]                  Start MCP stdio server (default)
  colima-desktop-mcp diagnose [--profile NAME] [--json]
  colima-desktop-mcp stacks [--running-only] [--limit N] [--offset N] [--json]
  colima-desktop-mcp inspect <container> [--lines N] [--json]
  colima-desktop-mcp logs <container> [--lines N] [--since DURATION] [--json]
  colima-desktop-mcp ensure-running [--profile NAME] [--cpu N] [--memory N] [--disk N] [--json]
  colima-desktop-mcp --version | --help

Examples:
  npx -y github:Codek365/colima-desktop
  npx -y github:Codek365/colima-desktop diagnose --json
  claude mcp add colima-desktop -- npx -y github:Codek365/colima-desktop
`);
}

function readFlagValue(args: string[], flag: string): string | undefined {
  const idx = args.indexOf(flag);
  if (idx === -1 || idx + 1 >= args.length) return undefined;
  return args[idx + 1];
}

async function runCliMode(argv: string[]): Promise<void> {
  const [command, ...rest] = argv;
  const asJson = rest.includes("--json");

  if (command === "--help" || command === "-h" || command === "help") {
    printCliHelp();
    return;
  }

  if (command === "--version" || command === "-v") {
    process.stdout.write(`${VERSION}\n`);
    return;
  }

  if (command === "diagnose") {
    const profile = readFlagValue(rest, "--profile");
    const result = await diagnoseRuntime(profile);
    process.stdout.write(`${JSON.stringify(result, null, asJson ? 0 : 2)}\n`);
    return;
  }

  if (command === "stacks") {
    const includeStopped = !rest.includes("--running-only");
    const limitRaw = readFlagValue(rest, "--limit");
    const offsetRaw = readFlagValue(rest, "--offset");
    const result = await listStacksAndPorts({
      includeStopped,
      limit: limitRaw ? Number.parseInt(limitRaw, 10) : undefined,
      offset: offsetRaw ? Number.parseInt(offsetRaw, 10) : undefined
    });
    process.stdout.write(`${JSON.stringify(result, null, asJson ? 0 : 2)}\n`);
    return;
  }

  if (command === "inspect") {
    const target = rest.find((a) => !a.startsWith("-"));
    if (!target) {
      throw new Error("Missing <container> argument for 'inspect'.");
    }
    const linesRaw = readFlagValue(rest, "--lines");
    const result = await diagnoseContainer(target, linesRaw ? Number.parseInt(linesRaw, 10) : 60);
    process.stdout.write(`${JSON.stringify(result, null, asJson ? 0 : 2)}\n`);
    return;
  }

  if (command === "logs") {
    const target = rest.find((a) => !a.startsWith("-"));
    if (!target) {
      throw new Error("Missing <container> argument for 'logs'.");
    }
    const linesRaw = readFlagValue(rest, "--lines");
    const since = readFlagValue(rest, "--since");
    const result = await tailLogs({
      target: "container",
      name: target,
      lines: linesRaw ? Number.parseInt(linesRaw, 10) : 100,
      since
    });
    if (asJson) {
      process.stdout.write(`${JSON.stringify(result)}\n`);
    } else {
      process.stdout.write(`${result.lines.join("\n")}\n`);
    }
    return;
  }

  if (command === "ensure-running") {
    const profile = readFlagValue(rest, "--profile") || "default";
    const diag = await diagnoseRuntime(profile);
    const active = diag.profiles.find((p) => p.name === profile);
    if (active && active.status.toLowerCase() === "running" && diag.dockerDaemonReachable) {
      const payload = { alreadyRunning: true, profile, status: "Running" };
      process.stdout.write(`${JSON.stringify(payload, null, asJson ? 0 : 2)}\n`);
      return;
    }
    const cpuRaw = readFlagValue(rest, "--cpu");
    const memRaw = readFlagValue(rest, "--memory");
    const diskRaw = readFlagValue(rest, "--disk");
    const started = await manageLifecycle({
      target: "colima",
      action: "start",
      profile,
      cpu: cpuRaw ? Number.parseInt(cpuRaw, 10) : undefined,
      memoryGb: memRaw ? Number.parseInt(memRaw, 10) : undefined,
      diskGb: diskRaw ? Number.parseInt(diskRaw, 10) : undefined
    });
    process.stdout.write(`${JSON.stringify(started, null, asJson ? 0 : 2)}\n`);
    return;
  }

  throw new Error(`Unknown command '${command}'. Run 'colima-desktop-mcp --help' for usage.`);
}

async function main(): Promise<void> {
  const argv = process.argv.slice(2);
  const isStdio = argv.length === 0 || (argv.length === 1 && argv[0] === "--stdio");

  if (!isStdio) {
    await runCliMode(argv);
    return;
  }

  const handle = await serveStdio(buildServer, {
    legacy: "serve",
    onerror(err) {
      process.stderr.write(`[colima-desktop-mcp] ${err instanceof Error ? err.message : String(err)}\n`);
    }
  });

  const shutdown = async () => {
    await handle.close();
    process.exit(0);
  };

  process.on("SIGINT", () => void shutdown());
  process.on("SIGTERM", () => void shutdown());
}

main().catch((err) => {
  process.stderr.write(`[colima-desktop-mcp] Fatal: ${err instanceof Error ? err.message : String(err)}\n`);
  process.exit(1);
});
