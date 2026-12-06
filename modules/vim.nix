{ pkgs, lib, ... }:
{
  programs.vim = {
    enable = true;
    # mkForce: home-manager always appends vim-sensible, which the live setup does not use.
    plugins = lib.mkForce (with pkgs.vimPlugins; [
      catppuccin-vim
      fzf-vim
      lightline-vim
      fzf-wrapper
    ]);
    # Verbatim copy of the live ~/.vimrc (Ctrl+P, Ctrl+F, Ctrl+B maps call GFiles and Rg).
    extraConfig = builtins.readFile ../config/vimrc;
  };

  home.packages = with pkgs; [
    fzf
    ripgrep
  ];
}
