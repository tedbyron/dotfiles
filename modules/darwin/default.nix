{
  config,
  lib,
  pkgs,
  ...
}:
{
  imports = [
    ./nix-gc.nix
    ./system.nix
  ];

  security.pam.services.sudo_local.touchIdAuth = true;
  system.primaryUser = "ted";

  # /nix/store may not be mounted yet when launchd loads this job at login
  launchd.user.agents.gnupg-agent.serviceConfig.ProgramArguments = lib.mkForce (
    lib.ted.waitForNix [
      (lib.getExe' config.programs.gnupg.package "gpg-connect-agent")
      "/bye"
    ]
  );

  environment = {
    etc."pam.d/sudo_local".text = ''
      # nix-darwin environment.etc."pam.d/sudo_local".text
      auth        optional        ${pkgs.pam-reattach}/lib/pam/pam_reattach.so ignore_ssh
      auth        sufficient      pam_tid.so
    '';

    variables = {
      HOMEBREW_NO_ANALYTICS = "1";
      HOMEBREW_NO_ENV_HINTS = "1";
    };
  };

  homebrew = {
    enable = true;
    # enableZshIntegration = true;

    casks = [
      "lunar"
      "nextdns-app"
      "rectangle"
      "spotify"
      "zen"
    ];

    masApps = {
      Bitwarden = 1352778147;
    };

    onActivation = {
      autoUpdate = true;
      cleanup = "zap";
      upgrade = true;
    };
  };

  networking = {
    wakeOnLan.enable = false;

    # networksetup -listallnetworkservices
    knownNetworkServices = [
      "Ethernet"
      "Thunderbolt Bridge"
      "Wi-Fi"
    ];
  };

  launchd.daemons.nix-optimise = {
    command = "/nix/var/nix/profiles/default/bin/nix store optimise";
    serviceConfig = {
      StartCalendarInterval = [
        {
          Weekday = 0; # Sunday
          Hour = 3;
          Minute = 45;
        }
      ];
      StandardOutPath = "/var/log/nix-optimise.log";
      StandardErrorPath = "/var/log/nix-optimise.log";
    };
  };
}
