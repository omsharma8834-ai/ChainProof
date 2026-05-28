# ChainProof

A Solidity smart contract implementing an on-chain credential system for community contribution tracking. Built for the FEC Money Matrix — Freshers Recruitment 2026-27 (Developer Track).

## Problem Statement

Informal contributors like Elara spend years fixing bugs, writing docs, and onboarding members — with nothing verifiable to show for it. This contract creates tamper-proof, non-transferable on-chain credentials linked to wallet addresses, making real contribution visible and unfakeable.

## Features

- **Admin-only issuance** — only the deployer can issue credentials
- **Non-transferable credentials** — bound permanently to the recipient's wallet
- **Duplicate rejection** — same title cannot be issued twice to the same address
- **Non-linear trust score** — formula: `Σ(level²) × √(count)`
- **Dynamic access gate** — requires score ≥ 30 AND at least one Level-3 credential

## Trust Score Formula

```
score = Σ(level²) × √(count)
```

| Level | Points per credential |
|-------|-----------------------|
| Basic (1) | 1 |
| Intermediate (2) | 4 |
| Advanced (3) | 9 |

Squaring levels makes advanced work disproportionately valuable. The square root of count rewards breadth but with strong diminishing returns — making spam inefficient.

## How to Run

1. Open [Remix IDE](https://remix.ethereum.org)
2. Paste `ChainProof.sol` into a new file
3. Compile with Solidity `^0.8.20`
4. Deploy on Remix VM (Cancun)
5. Use the admin account to issue credentials via `issueCredential()`
6. Call `accessGranted()` to test the gate

## Design Decisions

- **Duplicate handling**: Rejected via revert — issuing the same title twice inflates scores unfairly and breaks ledger integrity
- **Non-transferability**: Enforced by storing credentials directly in a mapping against the recipient address with no transfer function
- **Access gate**: Dynamic — pure score threshold can be gamed; requiring a Level-3 credential ensures genuine advanced contribution

## Screenshots

| Success | Failure |
|---------|---------|
| `accessGranted()` returns `true` for credentialed wallet | Reverts with "trust score too low" for empty wallet |
