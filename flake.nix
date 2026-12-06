{
  description = "Brian's Mac and Linux environments (nix-darwin and Home Manager)";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    nix-darwin = {
      url = "github:LnL7/nix-darwin";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = inputs@{ self, nixpkgs, nix-darwin, home-manager }:
    let
      hosts = import ./hosts.nix;
      lib = nixpkgs.lib;
      linuxHosts = lib.filterAttrs (_: h: h.kind == "linux") hosts;
      extraSpecialArgs = name: { host = hosts.${name}; inherit hosts; hostName = name; };

      # Linux machines: user env only (no nix-darwin). One output per host: <user>@<name>.
      linuxConfigs = lib.mapAttrs'
        (name: h: lib.nameValuePair "${h.user}@${name}"
          (home-manager.lib.homeManagerConfiguration {
            pkgs = nixpkgs.legacyPackages.${h.system};
            modules = [ ./home.nix ];
            extraSpecialArgs = extraSpecialArgs name;
          }))
        linuxHosts;

      linuxPkgs = nixpkgs.legacyPackages.${hosts.linux-pc.system};
      check = name: cond:
        linuxPkgs.runCommand name { } (
          if cond then "touch $out" else throw "check failed: ${name}");
      sshBlocks = import ./lib/sshBlocks.nix { inherit lib; };
      fixture = {
        a = { system = "x86_64-linux"; user = "u1"; home = "/home/u1"; zt = "10.0.0.9"; kind = "linux"; };
        b = { system = "x86_64-linux"; user = "u2"; home = "/home/u2"; zt = "TODO-ZT-IP-B"; kind = "linux"; };
        me = { system = "x86_64-linux"; user = "u3"; home = "/home/u3"; zt = "10.0.0.3"; kind = "linux"; };
      };
      darwinCfg = self.darwinConfigurations.mac.config;
      macHm = darwinCfg.home-manager.users.${hosts.mac.user};
      hmCfg = linuxConfigs."brian@linux-pc".config;
    in
    {
      # Personal Mac (Apple Silicon)
      darwinConfigurations."mac" = nix-darwin.lib.darwinSystem {
        specialArgs = { host = hosts.mac; };
        modules = [
          ./darwin.nix
          home-manager.darwinModules.home-manager
          {
            home-manager.useGlobalPkgs = true;
            home-manager.useUserPackages = true;
            # Existing ~/.ssh/config, ~/.vimrc etc. are moved to <name>.bak instead of failing activation.
            home-manager.backupFileExtension = "bak";
            home-manager.users.${hosts.mac.user} = import ./home.nix;
            home-manager.extraSpecialArgs = extraSpecialArgs "mac";
          }
        ];
      };

      # Linux machines, user env only.
      homeConfigurations = linuxConfigs;

      # Pinned home-manager CLI, so bootstrap.sh needs no unpinned download.
      packages.${hosts.linux-pc.system}.home-manager = home-manager.packages.${hosts.linux-pc.system}.default;

      checks.${hosts.linux-pc.system} = {
        hosts-sane = check "hosts-sane" (
          builtins.all
            (h: builtins.all (k: builtins.hasAttr k h) [ "system" "user" "home" "zt" "kind" ] && h.user != "")
            (builtins.attrValues hosts)
          && hmCfg.home.username == "brian");
        wezterm-link-target = check "wezterm-link-target" (
          let src = hmCfg.xdg.configFile."wezterm/wezterm.lua".source.buildCommand;
          in lib.hasInfix "/home/brian/Code/nix-config/wezterm.lua" src && !(lib.hasInfix "dotfiles" src));
        linux-home-builds = hmCfg.home.activationPackage;
        vim-plugins = check "vim-plugins" (
          builtins.length hmCfg.programs.vim.plugins == 4
          && builtins.elem "fzf" (map lib.getName hmCfg.home.packages)
          && builtins.elem "ripgrep" (map lib.getName hmCfg.home.packages));
        # Mac keeps the Proton Pass agent: no block may pin an identity agent or IdentitiesOnly.
        mac-ssh-agent-ok = check "mac-ssh-agent-ok" (
          builtins.all
            (b: (b.identityAgent or null) == null && (b.identitiesOnly or null) == null)
            (builtins.attrValues macHm.programs.ssh.matchBlocks)
          && macHm.home.sessionVariables.SSH_AUTH_SOCK == "$HOME/.ssh/proton-pass-agent.sock"
          && darwinCfg.home-manager.backupFileExtension == "bak");
        darwin-evals = check "darwin-evals" (builtins.isString self.darwinConfigurations.mac.system.drvPath);
        ssh-hosts = check "ssh-hosts" (
          let blocks = sshBlocks { hosts = fixture; current = "me"; };
          in blocks.a.hostname == "10.0.0.9" && blocks.a.user == "u1"
            && !(blocks ? b) && !(blocks ? me));
      };
    };
}
