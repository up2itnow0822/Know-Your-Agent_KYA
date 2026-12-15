#!/usr/bin/env node
import { doctor } from './gate.js';
import { demo } from './demo.js';

async function main() {
  const [command] = process.argv.slice(2);
  if (command === 'doctor') return { ...doctor(), node: process.versions.node };
  if (command === 'demo') return demo();
  throw new Error('Usage: webmcp-id doctor | demo');
}

main().then(result => console.log(JSON.stringify(result))).catch(() => {
  console.error('webmcp-id doctor | demo requires a working native gate. Set WEBMCP_AGENT_ID to its absolute path.');
  process.exitCode = 2;
});
