# Bazzite + VistaThemePlasma (Plasma 6.8)
#
# Stage 1 builds every VistaThemePlasma component against the exact Bazzite
# image it will run on, and stages the installed files in /out.
# Stage 2 is a clean Bazzite image with only those files copied in, so none of
# the build tools or -devel packages end up on your system.

ARG BASE_IMAGE=ghcr.io/ublue-os/bazzite:stable

FROM ${BASE_IMAGE} AS builder
COPY build_files/build-vtp.sh /tmp/build-vtp.sh
RUN bash /tmp/build-vtp.sh

FROM ${BASE_IMAGE}
COPY --from=builder /out/ /
COPY build_files/finalize.sh /tmp/finalize.sh
RUN bash /tmp/finalize.sh && rm -f /tmp/finalize.sh
RUN bootc container lint
