#!/usr/bin/env bash
# Runs in the final image after the staged files are copied in.
set -euo pipefail

ldconfig
update-mime-database /usr/share/mime
[[ -d /usr/share/icons/hicolor ]] && gtk-update-icon-cache -f /usr/share/icons/hicolor 2>/dev/null || true
command -v glib-compile-schemas >/dev/null && glib-compile-schemas /usr/share/glib-2.0/schemas || true

# Make sure the dynamic linker still resolves libplasma to the files we installed.
# libPlasma.so (shipped by our build) points at the soname link, e.g. libPlasma.so.8.
soname=$(readlink /usr/lib64/libPlasma.so)
target=$(readlink -f "/usr/lib64/$soname")
echo "$soname -> $target"
(cd / && sha256sum -c /usr/share/vistathemeplasma-image/libplasma.sha256)
[[ "$target" == /$(awk '{print $2}' /usr/share/vistathemeplasma-image/libplasma.sha256) ]] || {
    echo "!! $soname does not point at the VistaThemePlasma build"; exit 1; }

echo "VistaThemePlasma image finalized."
