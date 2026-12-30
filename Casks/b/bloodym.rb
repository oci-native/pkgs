cask "bloodym" do
  version "1.1.0"
  sha256 "41fbb9a8f7c74a2c8165080b06a55a93959a72dc036e3e853da756e364f228aa"

  url "https://github.com/oci-native/pkgs/releases/download/bloodym-v#{version}/Bloodym-#{version}-x86_64.AppImage"
  name "Bloodym"
  desc "Native YouTube Music player"
  homepage "https://github.com/gusquadri/bloodym"

  livecheck do
    skip "AppImage releases are packaged by this tap"
  end

  depends_on arch: :x86_64

  binary "bloodym"
  artifact "bloodym.desktop",
           target: "#{Dir.home}/.local/share/applications/bloodym.desktop"
  artifact "bloodym.png",
           target: "#{Dir.home}/.local/share/icons/hicolor/512x512/apps/bloodym.png"

  preflight_steps do
    set_permissions "Bloodym-#{version}-x86_64.AppImage", "0755"
    run "./Bloodym-#{version}-x86_64.AppImage",
        args:           ["--appimage-extract", "bloodym.png"],
        chdir:          ".",
        writable_paths: ["."]
    move "squashfs-root/bloodym.png", "bloodym.png"
    write_file "bloodym", <<~SH
      #!/bin/sh
      launcher=$(readlink -f "$0")
      export APPIMAGE_EXTRACT_AND_RUN="${APPIMAGE_EXTRACT_AND_RUN:-1}"
      exec "${launcher%/*}/Bloodym-#{version}-x86_64.AppImage" "$@"
    SH
    set_permissions "bloodym", "0755"
    write_file "bloodym.desktop", <<~DESKTOP
      [Desktop Entry]
      Type=Application
      Name=Bloodym
      Comment=YouTube Music player
      Exec={{HOMEBREW_PREFIX}}/bin/bloodym
      Icon=bloodym
      Categories=AudioVideo;Audio;Player;
      StartupWMClass=bloodym-gui
    DESKTOP
  end

  caveats <<~EOS
    Run `bloodym --tui` for the terminal player.

    The AppImage uses host graphics and audio libraries and requires glibc 2.39
    or newer. Signing in also needs Python GObject, GTK 3, WebKitGTK 4.1,
    libsecret, and a desktop keyring.
  EOS
end
