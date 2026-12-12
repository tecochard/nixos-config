{ ... }:

{
  programs.zsh = {
    enable = true;
    enableCompletion = true;
    oh-my-zsh.enable = true;
    autosuggestion.enable = true;
    syntaxHighlighting.enable = true;

    shellAliases = {
      deploy_awale = "~/Documents/dev/awale/tools/awale-runner --once";
      zed = "zeditor";
      zshr = "source ~/.zshrc";
      nixr = "sudo nixos-rebuild switch --flake ~/nixos-config#nixos";
      nixs = "nix-shell";
      rtr = "cd ~/Documents/dev/opengl/opengl-real-time-rendering";
      plasmar = "systemctl --user restart plasma-plasmashell";
      gpu = "git push -u origin HEAD";
      gco = "git checkout";
      gcob = "git checkout -b";
      vps = "ssh ubuntu@51.83.42.59";
      cc = "claude --continue";
      reboot-windows = "sudo efibootmgr -n 0000 && reboot";
      system = "hardinfo2";
    };

    initContent = ''
      zstyle ':completion:*' matcher-list 'm:{[:lower:][:upper:]}={[:upper:][:lower:]}'

      autoload -Uz add-zsh-hook vcs_info
      zstyle ':vcs_info:git:*' formats ' %F{blue}(%b)%f'
      add-zsh-hook precmd vcs_info
      setopt prompt_subst
      PROMPT='%F{green}%n%f@%m:%~''${vcs_info_msg_0_} > '

      vpscp() {
        scp "$@" ubuntu@51.83.42.59:~
      }
    '';
  };
}
