{
  pkgs,
  unstable,
  lib,
  darwin,
  ...
}:
{
  home.packages =
    with pkgs;
    [
      cargo
      cargo-binutils
      cargo-edit
      cargo-expand
      cargo-features-manager
      cargo-generate
      cargo-pgo
      cargo-watch
      # Not in nixpkgs 26.05
      (lib.warnIf (pkgs ? cf && lib.versionAtLeast pkgs.cf.version "1.0.0")
        "packages.nix: stable nixpkgs now has cf ${pkgs.cf.version}; switch unstable.cf to cf"
        unstable.cf
      )
      unstable.claude-code
      delta
      fd
      ffmpeg
      hexyl
      hyperfine
      imagemagickBig
      just
      just-lsp
      lychee
      nil
      nixd
      nixfmt
      statix
      nodejs
      ouch
      rustc
      tokei
      tree
      tree-sitter
      wabt
      wasm-pack
      zig
    ]
    ++ lib.optionals darwin [
      unstable.mas
      pinentry_mac
    ]
    ++ lib.optionals (!darwin) [
      gcr_4
      nautilus
      vlc
      wl-clipboard
    ];
}
