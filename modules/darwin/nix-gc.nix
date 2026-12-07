{ pkgs, lib, ... }:
let
  # macOS protects an app bundle once it has been launched (FlareSolverr's
  # Chrome, say), and a root daemon can't delete one without Full Disk Access,
  # which stops the whole gc. The permission is charged to the first non-Apple
  # program a launchd job runs and known by its path and code hash, so the gc
  # runs from this fixed program, allowed Full Disk Access once (System Settings
  # → Privacy & Security → Full Disk Access; it's listed after its first denial).
  path = "/usr/local/libexec/nix-gc";
  src = ./nix-gc.rs;
  program = pkgs.runCommandCC "nix-gc" {
    nativeBuildInputs = [ pkgs.rustc ];
  } "rustc --edition 2024 -C opt-level=3 -C strip=symbols -o $out ${src}";
in
{
  # Replaced only when the source changes, since a rebuilt one has to be allowed again
  system.activationScripts.extraActivation.text = ''
    if ! cmp -s ${src} ${path}.rs; then
      mkdir -p ${dirOf path}
      install -m 755 ${program} ${path}
      /usr/bin/codesign --force --sign - --identifier ooo.ted.nix-gc ${path}
      install -m 644 ${src} ${path}.rs
    fi
  '';

  launchd.daemons.nix-gc.serviceConfig = {
    ProgramArguments = lib.ted.waitForNix [ path ];
    StartCalendarInterval = [
      {
        Weekday = 0; # Sunday
        Hour = 3;
        Minute = 15;
      }
    ];
    StandardOutPath = "/var/log/nix-gc.log";
    StandardErrorPath = "/var/log/nix-gc.log";
  };
}
