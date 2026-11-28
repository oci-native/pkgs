cask "brave-oci" do
  version "1.100.59"
  sha256 "eff29257c56974a79d74aa8c168d5062557da36c0c82c8c2412de70fdcb17861"

  # The brew-verified .deb stays in the Caskroom; the launcher bakes it
  # into a debian-based image on first run.
  url "https://brave-browser-apt-release.s3.brave.com/pool/main/b/brave-browser/brave-browser_#{version}_amd64.deb"
  name "Brave (OCI)"
  desc "Web browser running inside a rootless container"
  homepage "https://brave.com/"

  livecheck do
    url "https://brave-browser-apt-release.s3.brave.com/dists/stable/main/binary-amd64/Packages"
    regex(/brave-browser_(\d+(?:\.\d+)+)_amd64\.deb/i)
  end

  depends_on arch: :x86_64

  binary "oci/bin/brave-oci"
  artifact "oci/share/brave-oci.desktop",
           target: "#{Dir.home}/.local/share/applications/brave-oci.desktop"

  # Same icon name as the native package ships, so launchers, docks and
  # notifications resolve the real Brave logo for the brave-browser window.
  [16, 24, 32, 48, 64, 128, 256].each do |size|
    artifact "opt/brave.com/brave/product_logo_#{size}.png",
             target: "#{Dir.home}/.local/share/icons/hicolor/#{size}x#{size}/apps/brave-browser.png"
  end

  preflight_steps do
    run "/bin/sh",
        args:         ["-c",
                       "t='{{HOMEBREW_PREFIX}}/Homebrew/Library/Taps/oci-native/homebrew-pkgs/containers'; " \
                       "echo '==> containers/brave-oci/Containerfile'; " \
                       "cat \"$t/brave-oci/Containerfile\""],
        print_stdout: true
    run "/usr/bin/bsdtar", args: ["-xf", "brave-browser_#{version}_amd64.deb", "data.tar.xz"], chdir: "."
    run "/usr/bin/bsdtar",
        args:  ["-xf", "data.tar.xz",
                "./opt/brave.com/brave/product_logo_16.png",
                "./opt/brave.com/brave/product_logo_24.png",
                "./opt/brave.com/brave/product_logo_32.png",
                "./opt/brave.com/brave/product_logo_48.png",
                "./opt/brave.com/brave/product_logo_64.png",
                "./opt/brave.com/brave/product_logo_128.png",
                "./opt/brave.com/brave/product_logo_256.png"],
        chdir: "."
    mkdir_p "oci/bin"
    mkdir_p "oci/share"
    write_file "oci/bin/brave-oci", <<~SCRIPT
      #!/bin/sh
      # Launcher for Brave running from an OCI image: pulls the published
      # image first, or builds it from the tap's Containerfile plus the
      # Caskroom .deb when the pull fails.
      set -eu

      APP="brave-oci"
      VERSION="{{version}}"
      # Digest of the signed image; the publish workflow rewrites this
      # line after every push (version stays as the side comment).
      DIGEST="sha256:f1f9d6135f551682a480e60221a805c9785794b5844f9026f4d8425b20e7611a" # 1.100.59
      STATE="${XDG_DATA_HOME:-$HOME/.local/share}/oci-apps/$APP"

      if command -v podman >/dev/null 2>&1; then
        ENGINE=podman
      elif command -v docker >/dev/null 2>&1; then
        ENGINE=docker
      else
        echo "$APP: need podman or docker on PATH" >&2
        exit 1
      fi

      # Registry-first: pull the published image, fall back to a local
      # build when the pull fails (offline, or the registry lacks the
      # tag). OCI_NATIVE_BUILD=1 skips the pull entirely.
      REGISTRY="${OCI_NATIVE_REGISTRY:-8gcr.container-registry.dev/oci-native}"
      if [ -n "$DIGEST" ]; then
        IMAGE="$REGISTRY/$APP@$DIGEST"
      else
        IMAGE="$REGISTRY/$APP:$VERSION"
      fi
      PULLED=""
      if ! "$ENGINE" image inspect "$IMAGE" >/dev/null 2>&1; then
        # Without a signed digest the registry may never have this tag;
        # reuse an earlier local build instead of waiting on failed pulls.
        if [ -z "${OCI_NATIVE_BUILD:-}" ] && { [ -n "$DIGEST" ] ||
          ! "$ENGINE" image inspect "localhost/oci-native/$APP:$VERSION" >/dev/null 2>&1; }; then
          echo "$APP: pulling $IMAGE" >&2
          if "$ENGINE" pull "$IMAGE"; then
            PULLED=1
          fi
        fi
      else
        PULLED=1
      fi
      if [ -z "$PULLED" ]; then
        IMAGE="localhost/oci-native/$APP:$VERSION"
        if ! "$ENGINE" image inspect "$IMAGE" >/dev/null 2>&1; then
          TAP_DIR=$(brew --repository oci-native/pkgs 2>/dev/null || true)
          CONTEXT="$TAP_DIR/containers/$APP"
          DEB="{{HOMEBREW_PREFIX}}/Caskroom/$APP/$VERSION/brave-browser_${VERSION}_amd64.deb"
          if [ ! -f "$CONTEXT/Containerfile" ]; then
            echo "$APP: no Containerfile at $CONTEXT (is the tap installed?)" >&2
            exit 1
          fi
          if [ ! -f "$DEB" ]; then
            echo "$APP: missing $DEB (reinstall the cask?)" >&2
            exit 1
          fi
          BUILD_DIR=$(mktemp -d)
          trap 'rm -rf "$BUILD_DIR"' EXIT
          cp "$CONTEXT"/* "$BUILD_DIR/"
          cp "$DEB" "$BUILD_DIR/cask.deb"
          echo "$APP: building $IMAGE" >&2
          "$ENGINE" build --build-arg "APP_VERSION=$VERSION" -t "$IMAGE" "$BUILD_DIR"
        fi
      fi

      mkdir -p "$STATE/.config" "$STATE/.cache"

      set -- "$IMAGE" "$@"
      # Stable hostname lets Chromium recognise its own stale profile
      # lock after an unclean exit instead of refusing to start.
      set -- --security-opt label=disable --shm-size=1g --hostname "$APP" -e HOME=/data -v "$STATE:/data" "$@"
      # Host fonts, read-only: the image ships only DejaVu; everything
      # else (indic scripts, emoji, user fonts) comes from the host.
      # The container's fontconfig scans these paths by default.
      if [ -d /usr/share/fonts ]; then
        set -- -v /usr/share/fonts:/usr/local/share/fonts/host:ro "$@"
      fi
      if [ -d "$HOME/.local/share/fonts" ]; then
        set -- -v "$HOME/.local/share/fonts:/data/.local/share/fonts:ro" "$@"
      fi
      if [ -d "$HOME/.fonts" ]; then
        set -- -v "$HOME/.fonts:/data/.fonts:ro" "$@"
      fi
      # Host download dir over the in-profile one, so saved files show
      # up on the host. Follow the host's XDG setting (localised or
      # custom names); an unset entry resolves to $HOME, which must
      # never be mounted, so fall back to ~/Downloads then.
      DOWNLOADS=$(xdg-user-dir DOWNLOAD 2>/dev/null || true)
      DOWNLOADS="${DOWNLOADS%/}"
      if [ -z "$DOWNLOADS" ] || [ "$DOWNLOADS" = "${HOME%/}" ]; then
        DOWNLOADS="$HOME/Downloads"
      fi
      if [ -d "$DOWNLOADS" ]; then
        set -- -v "$DOWNLOADS:/data/Downloads" "$@"
      fi
      if [ "$ENGINE" = podman ]; then
        # keep-groups carries the host's render/video group membership
        # into the container so /dev/dri render nodes stay accessible
        set -- --userns=keep-id --group-add keep-groups "$@"
      fi
      if [ -e /dev/dri ]; then
        set -- --device /dev/dri "$@"
      fi
      # NVIDIA: the image has mesa only, which cannot drive the card, so
      # Chromium falls back to software and WebGL is off. Pass the device
      # nodes and bind the host's userspace driver libs over the image's
      # lib dir (the image is Arch, same flat /usr/lib layout as the
      # host), so they always match the loaded kernel module.
      if [ -e /dev/nvidiactl ]; then
        for dev in /dev/nvidia*; do
          [ -c "$dev" ] && set -- --device "$dev" "$@"
        done
        for lib in /usr/lib/libEGL_nvidia.so* /usr/lib/libGLX_nvidia.so* \
                   /usr/lib/libnvidia-eglcore.so* /usr/lib/libnvidia-glcore.so* \
                   /usr/lib/libnvidia-glsi.so* /usr/lib/libnvidia-gpucomp.so* \
                   /usr/lib/libnvidia-tls.so* /usr/lib/gbm/nvidia-drm_gbm.so \
                   /usr/share/glvnd/egl_vendor.d/10_nvidia.json; do
          [ -e "$lib" ] && set -- -v "$lib:$lib:ro" "$@"
        done
      fi
      for dev in /dev/video*; do
        [ -e "$dev" ] && set -- --device "$dev" "$@"
      done
      if [ -S "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/pulse/native" ]; then
        RUNTIME="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
        set -- -e PULSE_SERVER=unix:/run/xdg/pulse/native -v "$RUNTIME/pulse/native:/run/xdg/pulse/native" "$@"
      fi
      if [ -S "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/pipewire-0" ]; then
        RUNTIME="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
        set -- -v "$RUNTIME/pipewire-0:/run/xdg/pipewire-0" "$@"
      fi
      if [ -S "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/bus" ]; then
        RUNTIME="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
        set -- -e DBUS_SESSION_BUS_ADDRESS=unix:path=/run/xdg/bus -v "$RUNTIME/bus:/run/xdg/bus" "$@"
      fi
      if [ -n "${WAYLAND_DISPLAY:-}" ] && [ -S "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/$WAYLAND_DISPLAY" ]; then
        RUNTIME="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
        set -- -e "WAYLAND_DISPLAY=$WAYLAND_DISPLAY" -e XDG_RUNTIME_DIR=/run/xdg -v "$RUNTIME/$WAYLAND_DISPLAY:/run/xdg/$WAYLAND_DISPLAY" "$@"
      fi
      if [ -n "${DISPLAY:-}" ] && [ -d /tmp/.X11-unix ]; then
        set -- -e "DISPLAY=$DISPLAY" -v /tmp/.X11-unix:/tmp/.X11-unix "$@"
        if [ -n "${XAUTHORITY:-}" ] && [ -f "$XAUTHORITY" ]; then
          set -- -e XAUTHORITY=/data/.Xauthority -v "$XAUTHORITY:/data/.Xauthority:ro" "$@"
        fi
      fi

      # OCI_NATIVE_NETWORK=host joins the host's network namespace so
      # localhost:PORT reaches dev servers on the machine. Off by default:
      # Brave runs with --no-sandbox, and the container's own namespace is
      # what keeps web content away from host loopback services and
      # abstract unix sockets.
      if [ -n "${OCI_NATIVE_NETWORK:-}" ]; then
        set -- --network "$OCI_NATIVE_NETWORK" "$@"
      fi

      exec "$ENGINE" run --rm --name "oci-$APP-$$" "$@"
    SCRIPT
    set_permissions "oci/bin/brave-oci", "0755"
    write_file "oci/share/brave-oci.desktop", <<~DESKTOP
      [Desktop Entry]
      Version=1.0
      Name=Brave (OCI)
      GenericName=Web Browser
      Comment=Access the Internet
      Exec={{HOMEBREW_PREFIX}}/bin/brave-oci %U
      StartupNotify=true
      StartupWMClass=brave-browser
      Terminal=false
      Icon=brave-browser
      Type=Application
      Categories=Network;WebBrowser;
      MimeType=application/pdf;application/rdf+xml;application/rss+xml;application/xhtml+xml;application/xhtml_xml;application/xml;image/gif;image/jpeg;image/png;image/webp;text/html;text/xml;x-scheme-handler/http;x-scheme-handler/https;x-scheme-handler/chromium;
      Actions=new-window;new-private-window;

      [Desktop Action new-window]
      Name=New Window
      Exec={{HOMEBREW_PREFIX}}/bin/brave-oci

      [Desktop Action new-private-window]
      Name=New Incognito Window
      Exec={{HOMEBREW_PREFIX}}/bin/brave-oci --incognito
    DESKTOP
  end

  zap trash: "~/.local/share/oci-apps/brave-oci"

  caveats <<~EOS
    Runs inside a container via podman (or docker). On first launch the
    image is pulled from 8gcr.container-registry.dev/oci-native, falling
    back to a local build from the tap's Containerfile using the .deb
    this cask downloaded and verified. Set OCI_NATIVE_REGISTRY to use
    another registry, or OCI_NATIVE_BUILD=1 to always build locally. App
    data lives in ~/.local/share/oci-apps/brave-oci.

    Brave gets its own network namespace, so localhost in the browser is
    the container. Set OCI_NATIVE_NETWORK=host to share the host's network
    instead and reach dev servers on localhost:PORT. That also exposes
    every service bound to the host's loopback, and the host's abstract
    unix sockets, to web content running without Chromium's sandbox.
    Rootless docker before 29.5 keeps host networking inside RootlessKit,
    so localhost there is still not the host's.

    Uninstalling the cask leaves the image behind (brew's sandbox cannot
    reach the container storage). Remove it with:
      podman rmi 8gcr.container-registry.dev/oci-native/brave-oci:#{version}
    (or localhost/oci-native/brave-oci:#{version} if it was built locally)
  EOS
end
