# ZeroTier flow rules

The network controller (ZeroTier Central) holds the live rules. `flow-rules.txt` here is the copy kept for review and recovery. Editing it does not change the network.

## Apply a change

1. Open ZeroTier Central, Networks, pick the network, Flow Rules.
2. Paste the contents of `flow-rules.txt`, then Save.

## Rules for this folder

- The network ID may live in this repo. ZeroTier API credentials never do.
- `flow-rules.txt` currently holds a placeholder (`accept;`). Replace it with the rules from Central before relying on it.
- ZeroTier IPs for each machine live in `../hosts.nix`.

The reasoning is in the vault note `projects/nix-config/index`.
