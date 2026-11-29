# Ubiquity Dollar Smart Contracts

`@ubiquity/contracts` contains the various Solidity smart contracts used within the Ubiquity Algorithmic Dollar Protocol.

## Install

You need to have [Foundry](https://github.com/foundry-rs/foundry) installed locally first. Check [Foundry Book](https://book.getfoundry.sh/getting-started/installation)

Then you'll be able to:

```bash
yarn workspace @ubiquity/contracts run forge:install
```

## Build

```bash
yarn workspace @ubiquity/contracts run build
```

## Test

```bash
yarn workspace @ubiquity/contracts run test:unit
```

## Additional staking emissions

An admin can call `StakingFacet.setGovernanceEmissionDestinations` with a list of
`(recipient, emissionBps)` tuples. Rates use basis points of the rewards minted
for stakers: `5_000` mints an additional `0.5` Governance tokens per staker token.
For example, configure the resolved address of `ubq.eth` with `5_000`, or configure
repository maintenance and UbiquiBot addresses with `500` (5%) and `1_000` (10%).
ENS names must be resolved to addresses before submitting the transaction.

Destinations receive newly minted tokens; staker rewards and the existing
`governanceTreasuryDivider` emissions remain unchanged. Recipients and rates must
be nonzero, and the sum of the configured rates cannot exceed `10_000` (100%).
The setter replaces the entire list, settling accrued rewards under the previous
configuration first. Pass an empty list to disable these additional emissions.
Use `getGovernanceEmissionDestinations` to inspect the current configuration.

## Deploy

Deploy script has been built on top of `forge create` and typescript to manage deployments locally.

```sh
# Deploy Local Development

yarn start:anvil

yarn deploy:development

```
