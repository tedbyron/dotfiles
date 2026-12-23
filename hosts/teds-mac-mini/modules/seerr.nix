{
  pkgs,
  lib,
  unstable,
  ...
}:
let
  dataDir = "/Users/ted/.local/share/seerr";
  log = "/Users/ted/Library/Logs/seerr.log";

  # Title cards only show the HD status, so a title with only a 4K copy looks
  # unrequested. Fall back to the 4K status when the HD one is unknown or
  # deleted (detail pages already show both badges).
  cardStatus =
    var:
    let
      none = "[undefined, 1, 7]";
      status = "${var}.mediaInfo?.status";
      status4k = "${var}.mediaInfo?.status4k";
    in
    "status={${none}.includes(${status}) && !${none}.includes(${status4k}) ? ${status4k} : ${status}}";

  # The Jellyfin scan calls any video wider than 2000 pixels 4K, so 2K web
  # releases (2048x1024) in the HD libraries showed as 4K and blocked 4K
  # requests. Each copy has its own library ("Movies 4K", "Shows 4K"), so go
  # by the library being scanned instead.
  in4kLibrary = "this.currentLibrary.name.endsWith(' 4K')";

  seerr = unstable.seerr.overrideAttrs (old: {
    postPatch = (old.postPatch or "") + ''
      for file in src/components/{TitleCard/TmdbTitleCard,MediaSlider/index,CollectionDetails/index,Common/ListView/index}.tsx; do
        substituteInPlace "$file" --replace-fail \
          'status={title.mediaInfo?.status}' ${lib.escapeShellArg (cardStatus "title")}
      done
      substituteInPlace src/components/PersonDetails/index.tsx --replace-fail \
        'status={media.mediaInfo?.status}' ${lib.escapeShellArg (cardStatus "media")}
      substituteInPlace server/lib/scanners/jellyfin/index.ts \
        --replace-fail '(MediaStream.Width ?? 0) > 2000' ${lib.escapeShellArg in4kLibrary} \
        --replace-fail '(MediaStream.Width ?? 0) <= 2000' ${lib.escapeShellArg "!${in4kLibrary}"}
    '';

    nativeBuildInputs = old.nativeBuildInputs ++ [
      pkgs.cctools
      pkgs.xcbuild
    ];

    meta = old.meta // {
      platforms = lib.platforms.unix;
    };
  });

  # Applied on every start, overriding changes made in the web UI. Requests are
  # tagged with the requester ("5-tb"), which Radarr and Sonarr use to send tb's
  # downloads to the bottom of qBittorrent's queue. The webhook goes to tedbot,
  # which posts new and available requests in Discord and forwards everything
  # to Moonfin (its URL and secret are in tedbot's config). Its types are a
  # bitmask; 128 is "Request Automatically Approved", so tedbot sees every new
  # request, not only ones waiting for approval. 4K requests go to the second
  # Radarr and Sonarr (is4k); 4K anime goes in tv-4k with other 4K shows.
  settings = ''
    .main.enableSpecialEpisodes = false
    | .notifications.agents.webhook.enabled = true
    | .notifications.agents.webhook.options.webhookUrl = "http://127.0.0.1:5056/seerr"
    | .notifications.agents.webhook.types |= (if (. / 128 | floor) % 2 == 0 then . + 128 else . end)
    | .jellyfin.libraries |= map(.enabled = true)
    | .radarr |= map(.activeDirectory = (if .is4k then "/Volumes/media/movies-4k" else "/Volumes/media/movies" end) | .tagRequests = true)
    | .sonarr |= map(if .is4k then .activeDirectory = "/Volumes/media/tv-4k" | .activeAnimeDirectory = "/Volumes/media/tv-4k" else .activeDirectory = "/Volumes/media/tv" | .activeAnimeDirectory = "/Volumes/media/anime" end | .tagRequests = true)
  '';

  start = pkgs.writeShellScript "start-seerr" ''
    file=${dataDir}/settings.json
    if [ -e "$file" ]; then
      ${lib.getExe pkgs.jq} ${lib.escapeShellArg settings} "$file" > "$file.tmp" \
        && mv "$file.tmp" "$file"
    fi

    exec ${lib.getExe seerr}
  '';
in
{
  launchd.user.agents.seerr.serviceConfig = {
    KeepAlive = true;
    ProgramArguments = lib.ted.waitForNix [ "${start}" ];
    RunAtLoad = true;
    StandardErrorPath = log;
    StandardOutPath = log;

    EnvironmentVariables = {
      CONFIG_DIRECTORY = dataDir;
      HOST = "127.0.0.1";
      PORT = "5055";
    };
  };
}
