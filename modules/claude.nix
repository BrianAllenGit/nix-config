{ pkgs, lib, ... }:
{
  # Thin on purpose: the vault owns the Claude content, this only links it.
  # All logic lives in claude/activate.sh so tests/claude-module.sh can run it without Nix.
  home.packages = [ pkgs.jq ];

  home.activation.claudeLinks = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run env PATH="${lib.makeBinPath [ pkgs.coreutils pkgs.gnugrep pkgs.jq ]}:$PATH" \
      ${pkgs.bash}/bin/bash ${../claude}/activate.sh
  '';
}
