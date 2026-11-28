import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import test from "node:test";
import { createRequire } from "node:module";
import { fileURLToPath } from "node:url";
import { Client } from "@modelcontextprotocol/client";
import { StdioClientTransport } from "@modelcontextprotocol/client/stdio";

const require = createRequire(import.meta.url);
const __dirname = path.dirname(fileURLToPath(import.meta.url));
const BIN_PATH = path.resolve(__dirname, "..", "bin", "colima-desktop-mcp.cjs");
const REDACT_PATH = path.resolve(__dirname, "..", "dist", "redact.cjs");
const ENGINE_PATH = path.resolve(__dirname, "..", "dist", "engine.cjs");

test("redaction helper strips sensitive env vars, URLs, tokens, and inline secrets", () => {
  const { isSensitiveEnvKey, redactInlineSecrets, redactEnvList } = require(REDACT_PATH);

  assert.equal(isSensitiveEnvKey("DATABASE_PASSWORD"), true);
  assert.equal(isSensitiveEnvKey("OPENAI_API_KEY"), true);
  assert.equal(isSensitiveEnvKey("NODE_ENV"), false);

  const redactedEnv = redactEnvList([
    "NODE_ENV=production",
    "PORT=5432",
    "POSTGRES_PASSWORD=supersecret",
    "REDIS_URL=redis://default:mypass@redis.internal:6379/0",
    "GITHUB_TOKEN=ghp_1234567890abcdefghij1234567890"
  ]);

  assert.equal(redactedEnv.NODE_ENV, "production");
  assert.equal(redactedEnv.PORT, "5432");
  assert.equal(redactedEnv.POSTGRES_PASSWORD, "[REDACTED]");
  assert.equal(redactedEnv.REDIS_URL, "redis://default:[REDACTED]@redis.internal:6379/0");
  assert.equal(redactedEnv.GITHUB_TOKEN, "[REDACTED]");

  const logSample = "Authorization: Bearer abc.def.ghi token=mysecret123 key=sk-1234567890abcdef";
  const cleanedLog = redactInlineSecrets(logSample);
  assert.doesNotMatch(cleanedLog, /abc\.def\.ghi/);
  assert.doesNotMatch(cleanedLog, /mysecret123/);
  assert.doesNotMatch(cleanedLog, /sk-1234567890abcdef/);
});

test("engine helpers parse docker compose labels and deduplicate IPv4/IPv6 port bindings", () => {
  const { parseDockerLabels, parseDockerPorts } = require(ENGINE_PATH);

  const labels = parseDockerLabels("com.docker.compose.project=myapp,com.docker.compose.service=web");
  assert.equal(labels["com.docker.compose.project"], "myapp");
  assert.equal(labels["com.docker.compose.service"], "web");

  const ports = parseDockerPorts("0.0.0.0:8080->80/tcp, :::8080->80/tcp, 127.0.0.1:5432->5432/tcp");
  assert.equal(ports.length, 2);
  assert.equal(ports[0].hostPort, 8080);
  assert.equal(ports[0].url, "http://localhost:8080");
  assert.equal(ports[1].url, "http://127.0.0.1:5432");
});

test("bundled MCP executable exists and prints clean CLI help", () => {
  assert.equal(fs.existsSync(BIN_PATH), true, `Missing bundle at ${BIN_PATH}`);
  const res = spawnSync(process.execPath, [BIN_PATH, "--help"], { encoding: "utf8" });
  assert.equal(res.status, 0);
  assert.match(res.stdout, /colima-desktop-mcp/i);
  assert.match(res.stdout, /diagnose/i);
  assert.match(res.stdout, /--stdio/i);
});

test("CLI diagnose --json outputs valid structured diagnostics", () => {
  const res = spawnSync(process.execPath, [BIN_PATH, "diagnose", "--json"], {
    encoding: "utf8",
    timeout: 35_000
  });
  assert.equal(res.status, 0, `stderr was: ${res.stderr}`);
  const parsed = JSON.parse(res.stdout);
  assert.equal(typeof parsed.host?.platform, "string");
  assert.equal(typeof parsed.tools?.dockerInstalled, "boolean");
  assert.equal(Array.isArray(parsed.recommendations), true);
  assert.equal(parsed.recommendations.length > 0, true);
});

test("MCP stdio server negotiates protocol, lists all 6 tools, diagnoses runtime, and gates prune", async () => {
  const transport = new StdioClientTransport({
    command: process.execPath,
    args: [BIN_PATH, "--stdio"],
    stderr: "pipe"
  });

  let stderrBuffer = "";
  transport.stderr?.on("data", (chunk) => {
    stderrBuffer += chunk.toString("utf8");
  });

  const client = new Client({
    name: "colima-desktop-test-client",
    version: "1.1.0"
  });

  await client.connect(transport);
  try {
    const toolsResult = await client.listTools();
    const names = toolsResult.tools.map((t) => t.name).sort();
    assert.deepEqual(names, [
      "colima_diagnose_container",
      "colima_diagnose_runtime",
      "colima_list_stacks_and_ports",
      "colima_manage_lifecycle",
      "colima_prune_unused",
      "colima_tail_logs"
    ]);

    for (const tool of toolsResult.tools) {
      assert.ok(tool.annotations, `Missing annotations on ${tool.name}`);
      assert.equal(typeof tool.description, "string");
      assert.ok(tool.description.length > 20);
    }

    const diagResult = await client.callTool({
      name: "colima_diagnose_runtime",
      arguments: {}
    });
    assert.notEqual(diagResult.isError, true, `Unexpected error: ${JSON.stringify(diagResult)}`);
    assert.ok(diagResult.structuredContent, "Expected structuredContent on colima_diagnose_runtime");
    assert.equal(typeof diagResult.structuredContent.host?.platform, "string");

    const stacksResult = await client.callTool({
      name: "colima_list_stacks_and_ports",
      arguments: { includeStopped: true, limit: 10, offset: 0 }
    });
    assert.ok(Array.isArray(stacksResult.content));

    // Reject unknown strict schema property
    const strictReject = await client.callTool({
      name: "colima_diagnose_runtime",
      arguments: { unexpectedFlag: true }
    });
    assert.equal(strictReject.isError, true);

    // Safety gate: prune without confirm must refuse without mutating
    const pruneRefused = await client.callTool({
      name: "colima_prune_unused",
      arguments: { scope: "containers" }
    });
    assert.ok(pruneRefused.structuredContent || pruneRefused.content);
    const textPayload = pruneRefused.content
      .filter((c) => c.type === "text")
      .map((c) => c.text)
      .join("\n");
    assert.match(textPayload, /confirm/i);
  } finally {
    await transport.close();
  }

  assert.equal(typeof stderrBuffer, "string");
});
