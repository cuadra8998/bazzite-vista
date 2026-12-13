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

# Every library/program we ship must find all of its dependencies.
missing=0
while read -r f; do
    if out=$(ldd "$f" 2>&1 | grep 'not found'); then
        echo "!! $f: $out"; missing=1
    fi
done < /usr/share/vistathemeplasma-image/elf-files.txt
[[ $missing == 0 ]] || { echo "!! Some shipped files have unresolved libraries"; exit 1; }

# The theme sets apps to the Kvantum widget style.
command -v kvantummanager >/dev/null || { echo "!! Kvantum is missing"; exit 1; }
[[ -d /usr/share/Kvantum/WindowsVistaAero ]] || { echo "!! WindowsVistaAero Kvantum theme is missing"; exit 1; }

# Login manager: SDDM with the Vista theme.
[[ "$(readlink /etc/systemd/system/display-manager.service)" == */sddm.service ]] || {
    echo "!! display-manager.service is not SDDM"; exit 1; }
[[ -f /usr/share/sddm/themes/vista-theme-mod/Main.qml ]] || { echo "!! Vista SDDM theme missing"; exit 1; }

rm -f /var/cache/ldconfig/aux-cache
echo "VistaThemePlasma image finalized."
