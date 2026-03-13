Key properties:
- One contract, no cross‑contract calls or traits
- Deterministic, on‑chain tallies
- Time‑boxed elections using block heights
- Admin-managed member allowlist

## Features
- Admin functions:
  - Add/remove members
  - Create elections (title, description, start, end)
  - Register candidates for an election
  - Optionally pause/unpause the system
- Member functions:
  - Cast a vote for a candidate in an active election
  - Check personal voting status per election
- Read-only queries:
  - Fetch election metadata
  - Fetch candidate info and tally
  - Check membership and whether a voter has voted

## Data Model
- Global
  - `contract-owner` (admin principal)
  - `paused` (bool)
  - `next-election-id` (uint monotonic counter)
- Maps
  - `members: principal => bool`
  - `elections: uint => { title, description, start-height, end-height, is-open, candidate-count }`
  - `candidates: { election-id, candidate-id } => { name, vote-count }`
  - `has-voted: { election-id, voter } => bool`

## Voting Flow
1. Admin adds members.
2. Admin creates a new election with metadata.
3. Admin registers candidates for the election.
4. During the election window (start ≤ block-height ≤ end), members cast votes.
5. Tally remains visible at all times; double voting is prevented by `has-voted`.

## Development
Prerequisites: Clarinet

Initialize and check:
- Project is already scaffolded via `clarinet new votenet`.
- Contract is implemented at `contracts/votenet.clar`.
- Run `clarinet check` to verify syntax/type correctness.

## Testing (manual)
- Use a local Devnet or Clarinet console to simulate contract calls.
- Add tests later in `tests/` as needed.

## Security Notes
- Only admin can manage membership and create elections.
- Election windows are enforced by on-chain `block-height`.
- No cross‑contract calls; minimal surface area.

## License
MIT
