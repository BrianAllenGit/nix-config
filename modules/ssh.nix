{ pkgs, lib, host, hosts, hostName, ... }:
let
  sshBlocks = import ../lib/sshBlocks.nix { inherit lib; };

  # Public keys only. A missing or empty pubkeys/ directory is fine.
  pubkeyDir = ../pubkeys;
  pubkeyFiles =
    if builtins.pathExists pubkeyDir
    then lib.filter (n: lib.hasSuffix ".pub" n) (builtins.attrNames (builtins.readDir pubkeyDir))
    else [ ];
  allKeys = pkgs.writeText "authorized-keys-from-repo"
    (lib.concatMapStrings (n: builtins.readFile (pubkeyDir + "/${n}") + "\n") pubkeyFiles);
in
{
  programs.ssh = {
    enable = true;
    # The old implicit defaults equal ssh built-ins; opt out of them explicitly.
    enableDefaultConfig = false;
    matchBlocks = sshBlocks { inherit hosts; current = hostName; };
  };

  # Append-only and idempotent. Never replaces authorized_keys, never removes a line.
  home.activation.authorizedKeysFromRepo = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run mkdir -p "$HOME/.ssh"
    run chmod 700 "$HOME/.ssh"
    run touch "$HOME/.ssh/authorized_keys"
    run chmod 600 "$HOME/.ssh/authorized_keys"
    while IFS= read -r key; do
      [ -n "$key" ] || continue
      if ! ${pkgs.gnugrep}/bin/grep -qxF -- "$key" "$HOME/.ssh/authorized_keys"; then
        run sh -c 'printf "%s\n" "$1" >> "$HOME/.ssh/authorized_keys"' sh "$key"
      fi
    done < ${allKeys}
  '';
}
