cask "signal-desktop" do
  version "8.37.0"
  sha256 "a8783bbadf7a4eefc5e3191a5b4667b2fb14499f53567b4cc74a3648994c9e93"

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
