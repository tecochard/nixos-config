{ pkgs, ... }:

{
  programs.git = {
    enable = true;

    signing.format = "openpgp";

    settings = {
      user.name = "Theoe";
      user.email = "theo.eco@outlook.fr";
      init.defaultBranch = "main";
      pull.rebase = false;
    };
  };
}
