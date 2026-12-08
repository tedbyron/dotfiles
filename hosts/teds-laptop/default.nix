{
  config,
  lib,
  pkgs,
  ...
}:
{
  imports = [ ../../users/ted ];

  system.stateVersion = 5;

  networking =
    let
      hostName = baseNameOf (toString ./.);
    in
    {
      inherit hostName;
      computerName = hostName;
    };

  homebrew = {
    casks = [
      "affinity"
      "discord"
      "protonvpn"
      "steam"
    ];

    masApps = {
      "DaVinci Resolve" = 571213070;
      Infuse = 1136220934;
    };
  };

  environment.etc."nix/nix.conf".text = lib.mkAfter ''
    extra-substituters = ssh-ng://ted@teds-mac-mini?ssh-key=/etc/nix/mini-cache_ed25519&trusted=true
    fallback = true
  '';

  home-manager.users.ted = {
    home.packages = with pkgs; [
      qbittorrent
    ];

    # The mini only accepts the key kept in Bitwarden (App Store build, hence the container)
    programs.ssh.settings.teds-mac-mini.IdentityAgent =
      "~/Library/Containers/com.bitwarden.desktop/Data/.bitwarden-ssh-agent.sock";
  };

  programs.ssh = {
    extraConfig = ''
      Host teds-mac-mini
        HostName 192.168.2.2
        HostKeyAlias teds-mac-mini
        ConnectTimeout 3
    '';

    knownHosts.teds-mac-mini = {
      hostNames = [ "teds-mac-mini" ];
      publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIDoLoThmAw9bdLGUhv7iQcg0/XLS90dUZmHGqypaNoDk";
    };
  };

  system = {
    activationScripts.postActivation.text = ''
      if [[ ! -f /etc/nix/mini-cache_ed25519 ]]; then
        /usr/bin/ssh-keygen -q -t ed25519 -N "" -C root@teds-laptop -f /etc/nix/mini-cache_ed25519
      fi
    '';

    defaults.dock.persistent-apps =
      let
        userPrograms = name: (builtins.getAttr name config.home-manager.users.ted.programs).package;
      in
      map (app: { inherit app; }) [
        "/Applications/Zen.app/"
        "/Applications/Bitwarden.app/"
        "/System/Applications/Music.app/"
        "/Applications/Discord.app/"
        "${userPrograms "ghostty"}/Applications/Ghostty.app/"
        "${userPrograms "vscode"}/Applications/Visual Studio Code.app/"
        "/Applications/Affinity.app/"
        "/Applications/DaVinci Resolve.app/"
        "/Applications/Steam.app/"
        "/Applications/Infuse.app/"
      ];
  };

  # launchd.daemons.linux-builder = {
  #   serviceConfig = {
  #     StandardOutPath = "/var/log/linux-builder.log";
  #     StandardErrorPath = "/var/log/linux-builder.log";
  #   };
  # };

  # nix.linux-builder = with inputs.utils.lib.system; {
  #   enable = true;
  #   ephemeral = true;
  #   maxJobs = 4;

  #   # NOTE: linux-builder should be run once before using `config`.
  #   # nix build --impure --expr '(with import <nixpkgs> { system = "aarch64-linux"; }; runCommand "uname" {} "uname -a > $out")'
  #   config = {
  #     boot.binfmt.emulatedSystems = [ x86_64-linux ];
  #     nix.settings.sandbox = false;

  #     virtualisation = {
  #       darwin-builder = {
  #         diskSize = 50 * 1024;
  #         memorySize = 14 * 1024;
  #       };
  #     };
  #   };

  #   supportedFeatures = [
  #     "kvm"
  #     "benchmark"
  #     "big-parallel"
  #     "nixos-test"
  #   ];

  #   systems = [
  #     aarch64-linux
  #     x86_64-linux
  #   ];
  # };
}
