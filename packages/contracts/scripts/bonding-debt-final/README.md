# Final pre-seed / seed investor UBQ debt

`BondingDebtFinal` pays the **remaining** UBQ debt, not the cumulative debt from
`simulateBondingDebt`. There is no hard-coded payout schedule and no deployment
is triggered by the normal migrations. Deployment and funding require review.

## 1. Obtain the final simulation snapshot

After **every original affected bond has expired**, rerun the original
`simulateBondingDebt` task on a mainnet fork pinned to a specific post-expiry
block. In the legacy task's checkout (not this Foundry workspace), update its
fork block before running `npx hardhat simulateBondingDebt`.
Use the original affected bond set and the inflation/reward state at that block.
Do not use an estimated future inflation rate or change the affected bond set.

That legacy Hardhat task and the first `BondingDebt` deployment are not present
in this Foundry checkout. The preparation tool below consumes their reviewed
results; it does **not** recompute inflation, fork mainnet, or attest that the
supplied results match on-chain state. Do not deploy until those results and
all earlier payouts have been independently verified.

Create a JSON input with:

- `chainId`, `blockNumber`, `token`: the simulation chain, exact fork block and
  UBQ address. Block numbers and chain IDs are positive safe JSON integers.
- `bonds`: the preserved original bond manifest, with each bond's `id`, original
  payout `recipient`, and actual `endBlock`. IDs are decimal strings. The fork
  block must be strictly greater than every expiry block.
- `simulatedDebt`: one cumulative missing-UBQ `amount` per original bond `id`.
  These amounts must **not** already have the first round subtracted.
- `previousPayouts`: exactly one aggregate prior-round `amount` per original
  recipient, including an explicit `"0"` when appropriate. Include earlier
  allocations still claimable from the first debt contract, as well as direct
  disbursements. Do not count the same allocation again when it is claimed.
  Resolve any ownership transfers against the original payout records rather
  than substituting the current NFT owner.

All token amounts are **uint256 decimal strings in UBQ base units (18 decimals)**,
never floating-point token values. The following is illustrative data only,
**not** a production snapshot or investor schedule:

```json
{
  "chainId": 1,
  "blockNumber": 20000000,
  "token": "0x1111111111111111111111111111111111111111",
  "bonds": [
    {
      "id": "1",
      "recipient": "0x2222222222222222222222222222222222222222",
      "endBlock": 19999999
    }
  ],
  "simulatedDebt": [{ "id": "1", "amount": "3000000000000000000" }],
  "previousPayouts": [
    {
      "recipient": "0x2222222222222222222222222222222222222222",
      "amount": "1000000000000000000"
    }
  ]
}
```

## 2. Reconcile once per recipient

From `packages/contracts`:

```sh
node scripts/bonding-debt-final/prepare.mjs snapshot.json > final-debt.json
```

The dependency-free tool sums the simulated debt across each recipient's bonds,
subtracts that recipient's earlier payouts **once**, and emits constructor-ready
`recipients` and `amounts`, plus `totalDebt` and a per-recipient audit breakdown.
It rejects missing/extra/duplicate bonds, missing/extra/duplicate prior payout
records, unexpired bonds, negative remainders, invalid amounts and overflows.
Fully compensated recipients remain in the audit breakdown but are excluded
from the deployment arrays. If `totalDebt` is `"0"`, **do not deploy**.

Review and preserve both input and output alongside the original manifest,
fork block/hash, simulation output and prior distribution transaction records.
Only use the output after the command exits successfully; never deploy from a
partial or failed output file. Reruns do not mutate or subtract from the input.

## 3. Deploy, fund and claim

Use the existing Foundry deployment tooling. First simulate **without**
`--broadcast`, passing the reviewed output unchanged (requires `jq`):

```sh
forge script migrations/mainnet/Deploy003_BondingDebtFinal.s.sol:Deploy003_BondingDebtFinal \
  --rpc-url "$RPC_URL" \
  --sig 'run(uint256,uint256,address,address[],uint256[])' \
  "$(jq -r '.chainId' final-debt.json)" \
  "$(jq -r '.blockNumber' final-debt.json)" \
  "$(jq -r '.token' final-debt.json)" \
  "$(jq -r '"[" + (.recipients | join(",")) + "]"' final-debt.json)" \
  "$(jq -r '"[" + (.amounts | join(",")) + "]"' final-debt.json)"
```

**Do not convert amounts to JSON numbers.** String joining preserves all
uint256 digits in the deployment arguments.

After reviewing the dry run, repeat with your configured Foundry signer and
`--broadcast`. The deployment script checks the chain ID and rejects a future
snapshot block. It does not verify the supplied simulation or move treasury
funds. Transfer exactly `totalDebt` UBQ to the deployed contract and verify its
UBQ balance covers `totalOutstanding` **before inviting claims**.

Recipients call `claim()` from their original payout address. Each can receive
only its fixed remainder, once. Failed token transfers preserve the claim for
retrying after funding. There is no admin setter, minting, or withdrawal path;
verify the UBQ token address and every recipient before deployment. Do not
redeploy/fund the same final schedule twice. Any later correction must account
for this final round as well as the first round to avoid double compensation.

## Checks

```sh
yarn test:bonding-debt-final
forge test --match-contract BondingDebtFinalTest
```

The JavaScript tests also run as part of `yarn test:unit` / CI's `yarn test:all`.
