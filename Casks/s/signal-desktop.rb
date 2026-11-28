cask "signal-desktop" do
  version "8.36.0"
  sha256 "45381fe0d4872770fbc68e1fadecff1c77549ec91af6d17cee69b8b5859a4a14"

  url "https://updates.signal.org/desktop/apt/pool/s/signal-desktop/signal-desktop_#{version}_amd64.deb"
  name "Signal"
  desc "Instant messaging application focusing on security"
  homepage "https://signal.org/"

  livecheck do
    url "https://updates.signal.org/desktop/apt/dists/xenial/main/binary-amd64/Packages"
    regex(/signal-desktop_(\d+(?:\.\d+)+)_amd64\.deb/i)
  end

  depends_on arch: :x86_64

  binary "opt/Signal/signal-desktop"
  artifact "usr/share/applications/signal-desktop.desktop",
           target: "#{Dir.home}/.local/share/applications/signal-desktop.desktop"
  artifact "usr/share/icons/hicolor/512x512/apps/signal-desktop.png",
           target: "#{Dir.home}/.local/share/icons/hicolor/512x512/apps/signal-desktop.png"

  preflight_steps do
    run "/usr/bin/bsdtar", args: ["-xf", "signal-desktop_#{version}_amd64.deb"], chdir: "."
    run "/usr/bin/bsdtar", args: ["-xf", "data.tar.xz"], chdir: "."
    inreplace "usr/share/applications/signal-desktop.desktop",
              "Exec=/opt/Signal/signal-desktop",
              "Exec={{HOMEBREW_PREFIX}}/bin/signal-desktop"
  end

  zap trash: "~/.config/Signal"
end
