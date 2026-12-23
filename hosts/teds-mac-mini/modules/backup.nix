{
  config,
  pkgs,
  lib,
  mediaLaunch,
  ...
}:
let
  nasDir = "/Volumes/media/backups";
  localDir = "/Users/ted/Backups/media/archives";
  stage = "/Users/ted/Backups/media/staging";
  keep = 7;
  log = "/Users/ted/Library/Logs/media-backup.log";
  share = "/Users/ted/.local/share";
  appSupport = "/Users/ted/Library/Application Support";

  arrExcludes = [
    "logs/"
    "logs.db*"
    "MediaCover/"
    "Sentry/"
    "*.pid"
  ];

  sources = [
    {
      name = "jellyfin-config";
      path = "/Users/ted/.config/jellyfin";
      exclude = [ ];
    }
    {
      name = "jellyfin";
      path = "${share}/jellyfin";
      exclude = [
        "cache/"
        "log/"
        "metadata/"
        "data/subtitles"
        "data/trickplay/"
      ];
    }
    {
      name = "sonarr";
      path = "${share}/sonarr";
      exclude = arrExcludes;
    }
    {
      name = "sonarr-4k";
      path = "${share}/sonarr-4k";
      exclude = arrExcludes;
    }
    {
      name = "radarr";
      path = "${share}/radarr";
      exclude = arrExcludes;
    }
    {
      name = "radarr-4k";
      path = "${share}/radarr-4k";
      exclude = arrExcludes;
    }
    {
      name = "prowlarr";
      path = "${share}/prowlarr";
      exclude = arrExcludes;
    }
    {
      name = "cleanuparr";
      path = "${share}/cleanuparr";
      exclude = [ "logs/" ];
    }
    {
      name = "seerr";
      path = "${share}/seerr";
      exclude = [
        "cache/"
        "logs/"
      ];
    }
    {
      name = "bazarr";
      path = "${share}/bazarr";
      exclude = [
        "cache/"
        "log/"
      ];
    }
    {
      name = "bazarr-4k";
      path = "${share}/bazarr-4k";
      exclude = [
        "cache/"
        "log/"
      ];
    }
    {
      name = "grafana";
      path = "${share}/grafana";
      exclude = [
        "log/"
        "plugins/"
      ];
    }
    {
      name = "ersatztv";
      path = "${appSupport}/ersatztv";
      # Channel logos, uploaded or made by ersatztv-logos, live in the cache
      include = [
        "/cache/"
        "/cache/artwork/"
        "/cache/artwork/logos/***"
      ];
      exclude = [
        "/cache/**"
        "ffmpeg"
        "logs/"
        "search-index/"
        "temp-pool/"
      ];
    }
    {
      # Which logos it made, so a restore doesn't take them for uploaded ones
      name = "ersatztv-logos";
      path = "${share}/ersatztv-logos";
      exclude = [ ];
    }
    {
      # Users that got the language defaults, so a restore doesn't reapply them
      # over "Any language"
      name = "jellyfin-user-defaults";
      path = "${share}/jellyfin-user-defaults";
      exclude = [ ];
    }
    {
      name = "qbittorrent";
      path = "${appSupport}/qBittorrent";
      exclude = [
        "GeoDB/"
        "logs/"
      ];
    }
    {
      name = "qbittorrent-config";
      path = "/Users/ted/.config/qBittorrent";
      exclude = [ ];
    }
    {
      name = "tedbot-config";
      path = "/Users/ted/.config/tedbot";
      exclude = [ ];
    }
  ];

  copy =
    source:
    let
      # rsync takes the first matching rule, so includes go first
      includes = lib.concatMapStringsSep " " (e: "--include ${lib.escapeShellArg e}") (
        source.include or [ ]
      );
      excludes = lib.concatMapStringsSep " " (e: "--exclude ${lib.escapeShellArg e}") source.exclude;
    in
    "copy ${lib.escapeShellArg source.name} ${lib.escapeShellArg source.path} ${includes} ${excludes}";

  backup = pkgs.writeShellScript "media-backup" ''
    set -euo pipefail
    umask 077

    stage=${stage}
    mkdir -p "$stage"

    copy() {
      local name=$1 src=$2
      shift 2
      if [ ! -d "$src" ]; then
        echo "skipping $name: $src is missing"
        return
      fi

      # 24 means files vanished mid-copy (apps rotating their own files), which
      # is fine for a snapshot
      ${lib.getExe pkgs.rsync} -a --delete --delete-excluded "$@" "$src/" "$stage/$name/" || [ $? -eq 24 ]

      find "$stage/$name" -type f \( -name '*.db' -o -name '*.sqlite' -o -name '*.sqlite3' \) | while read -r copied; do
        rm -f "$copied" "$copied-wal" "$copied-shm" "$copied-journal"
        db=$src/''${copied#"$stage/$name/"}
        # Wait out the app's write locks instead of failing on the first busy
        # page
        if ! ${pkgs.sqlite}/bin/sqlite3 -cmd '.timeout 60000' "$db" ".backup '$copied'"; then
          echo "failed to back up $db"
          exit 1
        fi
      done
    }

    ${lib.concatMapStringsSep "\n" copy sources}

    prune() {
      find "$1" -maxdepth 1 -name 'media-*.tar.gz' | sort -r | tail -n +${toString (keep + 1)} | while read -r old; do
        echo "removing $old"
        rm -f "$old"
      done
    }

    # Archive locally first, so there's still a copy when the NAS is down or lost
    name=media-$(date +%F).tar.gz
    archive=${localDir}/$name
    mkdir -p ${localDir}
    tar -C "$stage" -czf "$archive.partial" .
    mv "$archive.partial" "$archive"
    echo "wrote $archive ($(du -h "$archive" | cut -f1))"
    prune ${localDir}

    until [ -d ${nasDir} ]; do
      echo "waiting for ${nasDir}"
      sleep 30
    done

    nasArchive=${nasDir}/$name
    cp "$archive" "$nasArchive.partial"
    # The NAS makes new files world-readable whatever the umask, and these hold API keys
    chmod 600 "$nasArchive.partial"
    mv "$nasArchive.partial" "$nasArchive"
    echo "copied to $nasArchive"
    prune ${nasDir}

    # For Homepage's Backup card
    metrics=/Users/ted/.local/share/node-exporter/textfile
    mkdir -p "$metrics"
    tmp=$(mktemp "$metrics/.media-backup.XXXXXX")
    {
      echo "media_backup_last_success_timestamp_seconds $(date +%s)"
      echo "media_backup_size_bytes $(${pkgs.coreutils}/bin/stat -c %s "$archive")"
    } > "$tmp"
    chmod 644 "$tmp"
    mv "$tmp" "$metrics/media-backup.prom"
  '';

  # Starts the agent rather than running the script, so its NAS access goes through
  # mediaLaunch and not the terminal, and it can't overlap a nightly run
  backupCli = pkgs.writeShellApplication {
    name = "backup";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.gawk
    ];
    text = ''
      target="gui/$(id -u)/${config.launchd.user.agents.media-backup.serviceConfig.Label}"
      offset=$(stat -c %s ${log} 2>/dev/null || echo 0)
      pid=$(/bin/launchctl kickstart -p "$target")

      tail -c +$((offset + 1)) -f --pid="$pid" ${log}

      code=$(/bin/launchctl print "$target" | awk '$1 == "last" && $2 == "exit" { print $NF }')
      exit "''${code:-1}"
    '';
  };
in
{
  home-manager.users.ted.home.packages = [ backupCli ];

  launchd.user.agents.media-backup.serviceConfig = {
    ProgramArguments = mediaLaunch [ "${backup}" ];
    StandardErrorPath = log;
    StandardOutPath = log;

    StartCalendarInterval = [
      {
        Hour = 4;
        Minute = 0;
      }
    ];
  };
}
