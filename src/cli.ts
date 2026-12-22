#!/usr/bin/env node

const version = '2.1.0';
const help = `Usage: webmcp-id doctor | demo

  doctor   Check the native gate and report its profile.
  demo     Run a disposable HTTP tool example.

Run webmcp-id COMMAND --help for details.
Flags: --help, --version`;
const commandHelp = {
  doctor: `Usage: webmcp-id doctor
Check the native gate with disposable state and print readiness, versions and profile as JSON.
Set WEBMCP_AGENT_ID to the absolute path to agent-id for an installed client.
Standard input: None`,
  demo: `Usage: webmcp-id demo
Run a loopback HTTP example with disposable keys and ledger. Returns HTTP decisions and audit status as JSON.
Set WEBMCP_AGENT_ID to the absolute path to agent-id for an installed client.
Standard input: None`,
};

function usageError(message: string) {
  console.error(message);
  process.exitCode = 2;
}

async function main(args: string[]) {
  const [command, ...operands] = args;
  if (command === '--help' && operands.length === 0) return console.log(help);
  if (command === '--version' && operands.length === 0) return console.log(version);
  if (command === undefined) return usageError(help);
  if (command !== 'doctor' && command !== 'demo') {
    return usageError('webmcp-id: unknown command. Run webmcp-id --help.');
  }
  if (operands.length === 1 && operands[0] === '--help') return console.log(commandHelp[command]);
  if (operands.length !== 0) return usageError(commandHelp[command]);
  await run(command);
}

async function run(command: keyof typeof commandHelp) {
  const { doctor, gateDiagnostic } = await import('./gate.js');
  try {
    const result = command === 'doctor'
      ? { ...doctor(), node: process.versions.node }
      : await (await import('./demo.js')).demo();
    console.log(JSON.stringify(result));
  } catch (error) {
    usageError('webmcp-id: ' + (gateDiagnostic(error) ?? 'Command failed. Run webmcp-id doctor to check the native gate.'));
  }
}

main(process.argv.slice(2)).catch(() => usageError('webmcp-id: Cannot load the client. Check the Node.js installation and dependencies.'));
