import { strict as assert } from 'node:assert';
import { execFileSync } from 'node:child_process';
import { constants, copyFileSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';

const cwd = mkdtempSync(join(tmpdir(), 'webmcp-consumer-'));
const env = { ...process.env, WEBMCP_AGENT_ID: process.env.WEBMCP_AGENT_ID ?? resolve('.lake/build/bin/agent-id') };
function run(command, ...args) {
  return execFileSync(command, args, {
    env, cwd, encoding: 'utf8', timeout: 60000, stdio: ['ignore', 'pipe', 'inherit'],
  });
}
try {
  const packed = execFileSync('npm', ['pack', '--silent', '--pack-destination', cwd], { encoding: 'utf8' });
  const archive = packed.trim().split('\n').at(-1);
  assert.match(archive, /^webmcp-id-[0-9.]+\.tgz$/);
  assert.doesNotMatch(run('tar', '-tzf', archive), /\/AGENTS\.md$/m);
  const { version, devDependencies } = JSON.parse(readFileSync('package.json', 'utf8'));
  assert.equal(archive, `webmcp-id-${version}.tgz`);
  writeFileSync(join(cwd, 'package.json'), JSON.stringify({
    private: true, type: 'module',
    devDependencies: { typescript: devDependencies.typescript, '@types/node': devDependencies['@types/node'] },
  }));
  run('npm', 'install', '--prefer-offline', '--no-audit', '--no-fund', '--ignore-scripts', './' + archive);
  for (const notice of ['LICENSE', 'LICENSE-MIT']) {
    assert.deepEqual(readFileSync(join(cwd, 'node_modules/webmcp-id', notice)), readFileSync(notice));
  }
  run(process.execPath, '-e', 'require("node:assert").equal(typeof require("webmcp-id").AgentGate, "function")');
  const consumer = `
    import { AgentKey, didDocument, type Identity } from 'webmcp-id';
    import { WebMCPIdentity } from 'webmcp-id/legacy';
    import { strict as assert } from 'node:assert';
    const identity: Identity = AgentKey.generate('did:web:agent.example').identity;
    assert.equal(didDocument(identity).id, identity.did);
    const v1 = new WebMCPIdentity({ domain: "agent.example", name: "Migration" });
    assert.equal(v1.getDID(), identity.did);
  `;
  writeFileSync(join(cwd, 'consumer.mts'), consumer);
  run(process.execPath, 'node_modules/typescript/bin/tsc', '--strict', '--module', 'nodenext',
    '--types', 'node', '--target', 'es2022', 'consumer.mts');
  run(process.execPath, 'consumer.mjs');
  const guide = readFileSync(join(cwd, 'node_modules/webmcp-id/docs/node.md'), 'utf8');
  const snippets = [...guide.matchAll(/```js\n([\s\S]+?)\n```/g)];
  assert.equal(snippets.length, 1);
  writeFileSync(join(cwd, 'walkthrough.mjs'), snippets[0][1]);
  assert.match(run(process.execPath, 'walkthrough.mjs'), /^did:web:/);
  const cli = join(cwd, 'node_modules/.bin/webmcp-id');
  assert.equal(run(cli, '--version').trim(), version);
  assert.equal(run(env.WEBMCP_AGENT_ID, '--version').trim(), version);
  const checks = run('bash', resolve('scripts/check-cli.sh'), env.WEBMCP_AGENT_ID, cli);
  process.stdout.write(checks);
  const doctor = JSON.parse(run(cli, 'doctor'));
  const demo = JSON.parse(run(cli, 'demo'));
  assert.equal(doctor.status, 'ready');
  assert.deepEqual(demo.http, [200, 403, 403]);
  if (process.argv.includes('--retain')) {
    copyFileSync(join(cwd, archive), resolve('.lake/release', archive), constants.COPYFILE_EXCL);
  }
  console.log(JSON.stringify({ archive, guide: 'node', imports: ['require', 'esm', 'typescript', 'legacy'], doctor, demo }));
} finally {
  rmSync(cwd, { recursive: true, force: true });
}
