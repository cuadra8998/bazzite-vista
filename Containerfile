# Bazzite + VistaThemePlasma (Plasma 6.8)
#
# Stage 1 builds every VistaThemePlasma component against the exact Bazzite
# image it will run on, and stages the installed files in /out.
# Stage 2 is a clean Bazzite image with only those files copied in, so none of
# the build tools or -devel packages end up on your system.

# The GitHub workflow builds this twice: on bazzite:stable and on bazzite-nvidia-open:stable.
ARG BASE_IMAGE=ghcr.io/ublue-os/bazzite:stable

FROM ${BASE_IMAGE} AS builder
COPY build_files/build-vtp.sh /tmp/build-vtp.sh
COPY build_files/patches/ /tmp/patches/
RUN bash /tmp/build-vtp.sh

FROM ${BASE_IMAGE}
COPY --from=builder /out/ /
# Kvantum: the theme's app widget style (the WindowsVistaAero Kvantum theme comes from the build).
# SDDM: Plasma Login Manager can't load themes, so switch to SDDM for the Vista login screen.
RUN dnf5 -y install --setopt=install_weak_deps=False kvantum sddm sddm-wayland-plasma \
    && dnf5 clean all && rm -rf /var/lib/dnf /var/log/dnf5.log \
    && systemctl disable plasmalogin.service \
    && systemctl enable sddm.service
COPY build_files/sddm-vistathemeplasma.conf /usr/lib/sddm/sddm.conf.d/zz-vistathemeplasma.conf
COPY build_files/finalize.sh /tmp/finalize.sh
RUN bash /tmp/finalize.sh && rm -f /tmp/finalize.sh
RUN bootc container lint
