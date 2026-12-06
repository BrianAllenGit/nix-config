# One attrset per machine. Pure data: no functions, no secrets.
# system: nix system string. user/home: login name and home directory on that machine.
# zt: ZeroTier IP. Placeholders start with TODO and are skipped by the ssh module.
# kind: "darwin" (nix-darwin + home-manager) or "linux" (home-manager only).
{
  linux-pc = {
    system = "x86_64-linux";
    user = "brian";
    home = "/home/brian";
    zt = "TODO-ZT-IP-LINUX-PC";
    kind = "linux";
  };

  mac = {
    system = "aarch64-darwin";
    user = "brianallen";
    home = "/Users/brianallen";
    zt = "TODO-ZT-IP-MAC";
    kind = "darwin";
  };
}
