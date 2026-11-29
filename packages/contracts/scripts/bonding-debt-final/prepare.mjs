import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { pathToFileURL } from "node:url";

const MAX_UINT256 = (1n << 256n) - 1n;

function uint256(value, label) {
  if (typeof value !== "string" || !/^(0|[1-9][0-9]*)$/.test(value) || BigInt(value) > MAX_UINT256) {
    throw new Error(`${label} must be a uint256 decimal string (token amounts are in base units)`);
  }
  return BigInt(value);
}

function address(value, label) {
  if (typeof value !== "string" || !/^0x[0-9a-fA-F]{40}$/.test(value) || /^0x0{40}$/.test(value)) {
    throw new Error(`${label} must be a nonzero Ethereum address`);
  }
  return value.toLowerCase();
}

function positiveInteger(value, label) {
  if (!Number.isSafeInteger(value) || value <= 0) throw new Error(`${label} must be a positive safe integer`);
}

function nonemptyArray(value, label) {
  if (!Array.isArray(value) || value.length === 0) throw new Error(`${label} must be a nonempty array`);
}

// The bond manifest and prior payouts must be preserved from the first round.
// Simulation amounts are cumulative missing UBQ, NOT already-netted amounts.
export function reconcileFinalDebt(input) {
  if (!input || typeof input !== "object" || Array.isArray(input)) throw new Error("Expected a debt snapshot object");
  const { chainId, blockNumber, bonds, simulatedDebt, previousPayouts } = input;
  positiveInteger(chainId, "chainId");
  positiveInteger(blockNumber, "blockNumber");
  const token = address(input.token, "token");
  nonemptyArray(bonds, "bonds");
  nonemptyArray(simulatedDebt, "simulatedDebt");
  nonemptyArray(previousPayouts, "previousPayouts");

  const manifest = new Map();
  const totals = new Map();
  for (const bond of bonds) {
    uint256(bond.id, "bond id");
    if (manifest.has(bond.id)) throw new Error(`Duplicate bond ${bond.id}`);
    const recipient = address(bond.recipient, `Recipient for bond ${bond.id}`);
    positiveInteger(bond.endBlock, `Expiry for bond ${bond.id}`);
    if (blockNumber <= bond.endBlock) throw new Error(`Bond ${bond.id} has not expired at snapshot block ${blockNumber}`);
    manifest.set(bond.id, recipient);
    totals.set(recipient, 0n);
  }

  const seen = new Set();
  for (const bond of simulatedDebt) {
    uint256(bond.id, "Simulated bond id");
    if (!manifest.has(bond.id)) throw new Error(`Unexpected simulated bond ${bond.id}`);
    if (seen.has(bond.id)) throw new Error(`Duplicate simulated bond ${bond.id}`);
    seen.add(bond.id);
    const recipient = manifest.get(bond.id);
    const total = totals.get(recipient) + uint256(bond.amount, `Debt for bond ${bond.id}`);
    if (total > MAX_UINT256) throw new Error(`Debt overflow for ${recipient}`);
    totals.set(recipient, total);
  }
  for (const id of manifest.keys()) {
    if (!seen.has(id)) throw new Error(`Missing simulated bond ${id}`);
  }

  const paid = new Map();
  for (const payout of previousPayouts) {
    const recipient = address(payout.recipient, "Prior payout recipient");
    if (!totals.has(recipient)) throw new Error(`Unexpected prior payout recipient ${recipient}`);
    if (paid.has(recipient)) throw new Error(`Duplicate prior payout recipient ${recipient}`);
    paid.set(recipient, uint256(payout.amount, `Prior payout for ${recipient}`));
  }

  const recipients = [];
  const amounts = [];
  const reconciliation = [];
  let totalDebt = 0n;
  for (const recipient of [...totals.keys()].sort()) {
    if (!paid.has(recipient)) throw new Error(`Missing prior payout for ${recipient}; use an explicit zero if none was disbursed`);
    const cumulativeDebt = totals.get(recipient);
    const previouslyPaid = paid.get(recipient);
    if (previouslyPaid > cumulativeDebt) throw new Error(`Prior payout exceeds simulated debt for ${recipient}`);
    const remaining = cumulativeDebt - previouslyPaid;
    reconciliation.push({ recipient, cumulativeDebt: cumulativeDebt.toString(), previouslyPaid: previouslyPaid.toString(), remaining: remaining.toString() });
    if (remaining > 0n) {
      recipients.push(recipient);
      amounts.push(remaining.toString());
      totalDebt += remaining;
      if (totalDebt > MAX_UINT256) throw new Error("Total debt exceeds uint256");
    }
  }

  return { chainId, blockNumber, token, recipients, amounts, totalDebt: totalDebt.toString(), reconciliation };
}

if (process.argv[1] && import.meta.url === pathToFileURL(resolve(process.argv[1])).href) {
  try {
    if (process.argv.length !== 3) throw new Error("Usage: node prepare.mjs <snapshot.json | ->");
    const input = JSON.parse(readFileSync(process.argv[2] === "-" ? 0 : process.argv[2], "utf8"));
    console.log(JSON.stringify(reconcileFinalDebt(input), null, 2));
  } catch (error) {
    console.error(error.message);
    process.exitCode = 1;
  }
}
