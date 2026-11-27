import assert from 'node:assert/strict';
import test from 'node:test';
import {
  buildColimaStartArgs,
  decodeNDJSON,
  groupContainersByStack,
  normalizeContainerRow,
  parseContainerLs,
  parseDockerLabels,
  parsePortMappings,
  parseVMStats,
  stripANSI
} from '../dist-electron/parsers.js';

test('decodeNDJSON handles empty, NDJSON, and JSON array', () => {
  assert.deepEqual(decodeNDJSON('  \n '), []);
  assert.deepEqual(decodeNDJSON('{"a":1}\n{"a":2}\n'), [{ a: 1 }, { a: 2 }]);
  assert.deepEqual(decodeNDJSON('[{"a":3}]'), [{ a: 3 }]);
});

test('parseDockerLabels preserves internal commas in depends_on', () => {
  const raw =
    'com.docker.compose.depends_on=relay:service_started:false,core:service_started:false,com.docker.compose.project=fim4free-local,com.docker.compose.service=gateway';
  const labels = parseDockerLabels(raw);
  assert.equal(labels['com.docker.compose.project'], 'fim4free-local');
  assert.equal(labels['com.docker.compose.service'], 'gateway');
  assert.equal(labels['com.docker.compose.depends_on'], 'relay:service_started:false,core:service_started:false');
});

test('parsePortMappings deduplicates dual-stack ports and classifies HTTP', () => {
  const ports = parsePortMappings('0.0.0.0:5433->5432/tcp, [::]:5433->5432/tcp, 127.0.0.1:3100->3000/tcp, 33060/tcp');
  assert.equal(ports.length, 3);
  assert.equal(ports[0].hostPort, 3100);
  assert.equal(ports[0].isLikelyHTTP, true);
  assert.equal(ports[1].hostPort, 5433);
  assert.equal(ports[1].isLikelyHTTP, false);
});

test('groupContainersByStack groups compose projects and standalone', () => {
  const c1 = normalizeContainerRow({
    ID: '1',
    Names: 'core-db-1',
    Image: 'postgres:18',
    State: 'running',
    Labels: 'com.docker.compose.project=core,com.docker.compose.service=db'
  });
  const c2 = normalizeContainerRow({
    ID: '2',
    Names: 'maxai-pg',
    Image: 'postgres:17',
    State: 'exited',
    Labels: ''
  });
  const grouped = groupContainersByStack([c1, c2]);
  assert.equal(grouped.stacks.length, 1);
  assert.equal(grouped.stacks[0].runningCount, 1);
  assert.equal(grouped.standalone.length, 1);
});

test('parseContainerLs handles dirs, symlinks, and spaces', () => {
  const sample = `total 12
drwxr-xr-x 1 root root 4096 Nov 25 11:04 ./
drwxr-xr-x 1 root root 4096 Nov 25 11:04 ../
lrwxrwxrwx 1 root root 7 Nov 20 00:00 bin -> usr/bin
drwxr-xr-x 1 root root 4096 Nov 25 11:04 etc/
-rw-r--r-- 1 root root 512 Nov 25 11:04 app config.yaml`;
  const entries = parseContainerLs(sample, '/');
  assert.equal(entries.length, 3);
  assert.equal(entries[0].name, 'etc');
  assert.equal(entries[0].isDirectory, true);
  assert.equal(entries[1].name, 'app config.yaml');
});

test('parseVMStats, buildColimaStartArgs, and stripANSI', () => {
  const vm = parseVMStats(`0.25 0.14 0.10 1/200 1234
MemTotal: 4000000 kB
MemAvailable: 2500000 kB
/dev/root 20000000000 2000000000 18000000000 10% /
4`);
  assert.ok(vm);
  assert.equal(vm?.cpuCores, 4);

  const existingArgs = buildColimaStartArgs({
    name: 'default',
    isExisting: true,
    cpus: 4,
    memoryGiB: 6,
    diskGiB: 10,
    minDiskGiB: 20,
    arch: 'x86_64',
    runtime: 'docker',
    vmType: 'vz',
    mountType: 'virtiofs',
    kubernetes: false,
    networkAddress: false
  });
  assert.equal(existingArgs.includes('--runtime'), false);
  assert.equal(existingArgs.includes('20'), true);

  assert.equal(stripANSI('\u001b]0;title\u0007\u001b[32mok\u001b[0m'), 'ok');
});
