# Pure function: hosts table -> programs.ssh.matchBlocks for every machine except `current`.
# Hosts whose zt is still a TODO placeholder are skipped, so no broken HostName is written.
{ lib }:
{ hosts, current }:
lib.mapAttrs
  (_: h: {
    hostname = h.zt;
    user = h.user;
  })
  (lib.filterAttrs
    (name: h: name != current && !(lib.hasPrefix "TODO" h.zt))
    hosts)
