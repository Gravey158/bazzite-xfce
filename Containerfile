# --- Stage 1: xorg-x11-nvidia-RPM aus negativo17 laden (dnf kommt mit der Repo klar,
#     rpm-ostree nicht: sed-enable wird ignoriert, --enablerepo deaktiviert fedora/updates).
#     Bis Fedora 44 lag die Paketquelle im Grundabbild, seit 45 fehlt sie dort. Zweig 580 ist der letzte,
#     der die GTX 10xx unterstützt; bazzite-nvidia (LTS) nutzt denselben.
#     Beim nächsten Fedora-Sprung hier die Nummer anheben, unten wird geprüft, dass alles zusammenpasst. ---
FROM registry.fedoraproject.org/fedora:45 AS dl
RUN rpm --import https://negativo17.org/repos/RPM-GPG-KEY-slaanesh \
 && dnf -y download --destdir=/rpms --repo=nv580 --setopt=nv580.gpgcheck=1 \
      --repofrompath='nv580,https://negativo17.org/repos/nvidia-580/fedora-$releasever/$basearch/' \
      xorg-x11-nvidia \
 && rpm -K /rpms/*.rpm && ls -l /rpms

# --- Stage 2: finales Image ---
FROM ghcr.io/ublue-os/bazzite-nvidia:stable
COPY --from=dl /rpms/xorg-x11-nvidia-*.rpm /tmp/

# Bazzite legt diese Wallpaper-Dateien herrenlos (ohne RPM-Zugehoerigkeit) ab -> Konflikt
# mit desktop-backgrounds-compat (Dep von xfdesktop) beim Layern. Vorher entfernen.
RUN rm -f /usr/share/backgrounds/default*.jxl \
          /usr/share/backgrounds/default*.png \
          /usr/share/backgrounds/default*.jpg 2>/dev/null || true

# NVIDIA-Xorg-DDX (lokales RPM, exakt passend zum gebackenen Kernelmodul) + XFCE +
# LightDM (X11-Greeter) + flatpak-builder. Deps des DDX (nvidia-driver-libs etc.) sind
# im Base-Image bereits vorhanden.
# Seit Fedora 45 im Abbild-Bau dnf5: rpm-ostree meldet dort "not booted via libostree".
RUN set -e; rpm -qa | sort > /tmp/vorher \
 && dnf5 -y install --setopt=install_weak_deps=False \
      /tmp/xorg-x11-nvidia-*.rpm \
      xorg-x11-server-Xorg xorg-x11-xinit \
      xfce4-session xfwm4 xfce4-panel xfdesktop xfce4-settings xfce4-terminal \
      Thunar thunar-volman xfce4-appfinder xfce4-whiskermenu-plugin xfce4-notifyd \
      xfce4-pulseaudio-plugin xfce4-power-manager network-manager-applet \
      xfce4-screenshooter x11vnc arc-theme papirus-icon-theme feh \
      lightdm lightdm-gtk-greeter xfce4-screensaver \
      flatpak-builder \
 && rm -f /tmp/xorg-x11-nvidia-*.rpm \
 && ln -s /var/home/dennis/.local/lib/winterszene/winterszene-bin /usr/libexec/xfce4-screensaver/winterszene \
 && echo "Kernelmodul $(rpm -q --qf '%{VERSION}' kmod-nvidia), Xorg-Treiber $(rpm -q --qf '%{VERSION}' xorg-x11-nvidia), Fedora $(rpm -E %fedora)" \
 && test "$(rpm -q --qf '%{VERSION}' kmod-nvidia)" = "$(rpm -q --qf '%{VERSION}' xorg-x11-nvidia)" \
 && test -L /usr/libexec/xfce4-screensaver/winterszene \
 && rpm -qa | sort > /tmp/nachher \
 && echo "=== im Grundabbild ersetzt oder entfernt:" && { comm -23 /tmp/vorher /tmp/nachher | tee /tmp/ersetzt; } \
 && if grep -E "^(kernel|kmod-|nvidia|libnvidia|mesa|kwin|plasma|systemd|glibc)" /tmp/ersetzt; then echo "Abbruch: Kernpakete geändert"; exit 1; fi \
 && echo "=== XFCE: $(rpm -qa --qf '%{name} ' 'xf*' 'Thunar*' 'thunar*' 'lightdm*' 'xorg-x11*' 'x11vnc')" \
 && dnf5 clean all && rm -rf /tmp/* /var/cache/dnf /var/cache/libdnf5 /var/lib/dnf /var/log/dnf5.log* \
 && bootc container lint
