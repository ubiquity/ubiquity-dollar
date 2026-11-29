import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { closeSync, mkdtempSync, openSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import test from "node:test";
import { reconcileFinalDebt } from "./prepare.mjs";

const alice = `0x${"a".repeat(40)}`;
const bob = `0x${"b".repeat(40)}`;
const token = `0x${"c".repeat(40)}`;
const max = (1n << 256n) - 1n;

function snapshot() {
  return {
    chainId: 1,
    blockNumber: 101,
    token,
    bonds: [
      { id: "1", recipient: alice, endBlock: 100 },
      { id: "2", recipient: bob, endBlock: 99 },
      { id: "3", recipient: alice, endBlock: 98 },
    ],
    simulatedDebt: [
      { id: "1", amount: "900719925474099300000" },
      { id: "2", amount: "200" },
      { id: "3", amount: "100" },
    ],
    previousPayouts: [
      { recipient: alice, amount: "900719925474099300001" },
      { recipient: bob, amount: "200" },
    ],
  };
}

test("aggregates bonds before subtracting prior payouts once, without floating-point rounding", () => {
  const input = snapshot();
  const original = structuredClone(input);
  const result = reconcileFinalDebt(input);
  assert.deepEqual(result.recipients, [alice]);
  assert.deepEqual(result.amounts, ["99"]);
  assert.equal(result.totalDebt, "99");
  assert.equal(result.chainId, 1);
  assert.equal(result.blockNumber, 101);
  assert.equal(result.token, token);
  assert.deepEqual(result.reconciliation, [
    { recipient: alice, cumulativeDebt: "900719925474099300100", previouslyPaid: "900719925474099300001", remaining: "99" },
    { recipient: bob, cumulativeDebt: "200", previouslyPaid: "200", remaining: "0" },
  ]);
  assert.deepEqual(input, original);
});

test("matches address casing and sorts recipients deterministically", () => {
  const input = snapshot();
  input.bonds.reverse();
  input.bonds[0].recipient = `0x${"A".repeat(40)}`;
  input.previousPayouts[0].recipient = `0x${"A".repeat(40)}`;
  input.previousPayouts[1].amount = "0";
  const result = reconcileFinalDebt(input);
  assert.deepEqual(result.recipients, [alice, bob]);
  assert.deepEqual(result.amounts, ["99", "200"]);
  assert.equal(result.totalDebt, "299");
});

test("returns an empty schedule when all debt was already paid", () => {
  const input = snapshot();
  input.previousPayouts[0].amount = "900719925474099300100";
  const result = reconcileFinalDebt(input);
  assert.deepEqual(result.recipients, []);
  assert.deepEqual(result.amounts, []);
  assert.equal(result.totalDebt, "0");
});

test("accepts a full uint256 amount", () => {
  const input = snapshot();
  input.simulatedDebt[0].amount = (max - 100n).toString();
  input.simulatedDebt[1].amount = "0";
  input.previousPayouts.forEach((payout) => (payout.amount = "0"));
  const result = reconcileFinalDebt(input);
  assert.equal(result.totalDebt, max.toString());
});

const invalidSnapshots = [
  ["unexpired bond", (s) => (s.bonds[0].endBlock = 102), /has not expired/],
  ["expiry block itself", (s) => (s.bonds[0].endBlock = 101), /has not expired/],
  ["duplicate manifest bond", (s) => s.bonds.push(s.bonds[0]), /Duplicate bond/],
  ["missing simulated bond", (s) => s.simulatedDebt.pop(), /Missing simulated bond/],
  ["unknown simulated bond", (s) => (s.simulatedDebt[0].id = "4"), /Unexpected simulated bond/],
  ["duplicate simulated bond", (s) => s.simulatedDebt.push(s.simulatedDebt[0]), /Duplicate simulated bond/],
  ["missing previous payout", (s) => s.previousPayouts.pop(), /Missing prior payout/],
  ["duplicate previous payout", (s) => s.previousPayouts.push(s.previousPayouts[0]), /Duplicate prior payout/],
  ["unknown previous recipient", (s) => (s.previousPayouts[0].recipient = token), /Unexpected prior payout/],
  ["overpayment", (s) => (s.previousPayouts[1].amount = "201"), /exceeds simulated debt/],
  ["numeric amount", (s) => (s.simulatedDebt[0].amount = 10), /decimal string/],
  ["negative amount", (s) => (s.previousPayouts[0].amount = "-1"), /decimal string/],
  ["fractional amount", (s) => (s.simulatedDebt[0].amount = "1.5"), /decimal string/],
  ["scientific notation", (s) => (s.simulatedDebt[0].amount = "1e18"), /decimal string/],
  ["leading zeros", (s) => (s.simulatedDebt[0].amount = "01"), /decimal string/],
  ["amount overflow", (s) => (s.simulatedDebt[0].amount = (max + 1n).toString()), /decimal string/],
  ["recipient aggregate overflow", (s) => (s.simulatedDebt[0].amount = max.toString()), /Debt overflow/],
  ["total overflow", (s) => {
    s.simulatedDebt[0].amount = (max - 100n).toString();
    s.previousPayouts.forEach((payout) => (payout.amount = "0"));
  }, /Total debt exceeds/],
  ["zero recipient", (s) => (s.bonds[0].recipient = `0x${"0".repeat(40)}`), /nonzero Ethereum address/],
  ["invalid token", (s) => (s.token = "not-an-address"), /nonzero Ethereum address/],
  ["numeric bond id", (s) => (s.bonds[0].id = 1), /decimal string/],
  ["fractional snapshot block", (s) => (s.blockNumber = 101.5), /positive safe integer/],
  ["unsafe snapshot block", (s) => (s.blockNumber = Number.MAX_SAFE_INTEGER + 1), /positive safe integer/],
  ["missing expiry", (s) => delete s.bonds[0].endBlock, /positive safe integer/],
  ["invalid chain", (s) => (s.chainId = 0), /positive safe integer/],
  ["empty manifest", (s) => (s.bonds = []), /nonempty array/],
  ["empty simulation", (s) => (s.simulatedDebt = []), /nonempty array/],
  ["empty prior payouts", (s) => (s.previousPayouts = []), /nonempty array/],
];
for (const [name, mutate, error] of invalidSnapshots) {
  test(`rejects ${name}`, () => {
    const input = snapshot();
    mutate(input);
    assert.throws(() => reconcileFinalDebt(input), error);
  });
}

test("rejects invalid snapshot roots", () => {
  for (const input of [null, [], "snapshot", 1]) {
    assert.throws(() => reconcileFinalDebt(input), /snapshot object/);
  }
});

const script = fileURLToPath(new URL("./prepare.mjs", import.meta.url));
function cli(args, input) {
  // File-backed stdio also works in sandboxes that restrict child-process pipes.
  const dir = mkdtempSync(fileURLToPath(new URL("./cli-", import.meta.url)));
  writeFileSync(`${dir}/input.json`, input);
  const streams = [openSync(`${dir}/input.json`, "r"), openSync(`${dir}/stdout`, "w"), openSync(`${dir}/stderr`, "w")];
  try {
    const result = spawnSync(process.execPath, [script, ...args], { cwd: dir, stdio: streams, timeout: 5000 });
    if (result.error) throw result.error;
    return { status: result.status, stdout: readFileSync(`${dir}/stdout`, "utf8"), stderr: readFileSync(`${dir}/stderr`, "utf8") };
  } finally {
    streams.forEach((fd) => closeSync(fd));
    rmSync(dir, { recursive: true, force: true });
  }
}

test("CLI emits only deployment JSON on stdout", () => {
  for (const args of [["-"], ["input.json"]]) {
    const result = cli(args, JSON.stringify(snapshot()));
    assert.equal(result.status, 0, result.stderr);
    assert.equal(result.stderr, "");
    assert.deepEqual(JSON.parse(result.stdout), reconcileFinalDebt(snapshot()));
  }
});

test("CLI fails closed without producing a partial payout schedule", () => {
  const input = snapshot();
  input.simulatedDebt.pop();
  const result = cli(["-"], JSON.stringify(input));
  assert.equal(result.status, 1);
  assert.equal(result.stdout, "");
  assert.match(result.stderr, /Missing simulated bond/);
});

test("CLI rejects missing arguments and malformed JSON", () => {
  for (const [args, input] of [[[], ""], [["-", "extra"], ""], [["-"], "{"], [["missing.json"], ""]]) {
    const result = cli(args, input);
    assert.equal(result.status, 1);
    assert.equal(result.stdout, "");
    assert.notEqual(result.stderr, "");
  }
});
