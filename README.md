# bazzite-vista

Bazzite (KDE) with [VistaThemePlasma](https://github.com/aeroshell-desktop/vistathemeplasma)
(Plasma 6.8 branch) built in.

GitHub Actions rebuilds two images every day, so system updates keep working as
usual (`ujust update` / automatic updates):

| Image | Built on | For |
|---|---|---|
| `bazzite-vista` | `ghcr.io/ublue-os/bazzite:stable` | AMD / Intel graphics |
| `bazzite-vista-nvidia` | `ghcr.io/ublue-os/bazzite-nvidia-open:stable` | NVIDIA RTX / GTX 16xx and newer |

## What's in it

Built from source, same set as upstream `install.sh`:

- aeroshell `libplasma` fork (replaces the system libplasma, same version)
- `uac-polkit-agent` (replaces the KDE polkit agent)
- `smod`, `aeroshell-workspace`, `aeroshell-kwin-components` (Wayland)
- VistaThemePlasma icons, sounds, WMP toolbar plasmoid
- VistaThemePlasma itself, including the "VistaThemePlasma" Wayland session

The login manager is switched from Plasma Login Manager to SDDM (Plasma Login
Manager can't load themes), using the Vista SMOD login theme.

Not included: `aeroshell-sddm-kcm` (SDDM settings module; it has no Plasma 6.8 branch).

`/usr/share/vistathemeplasma-image/sources.txt` lists the exact commit of each
project in the image.

## Safety checks

The build fails (and no new image is published) if:

- Fedora's KDE/Qt packages are newer than the ones in the Bazzite image, or
- Bazzite's libplasma version differs from the VistaThemePlasma fork's.

When that happens you stay on your last good image until both sides catch up.

## Switching to this image

AMD / Intel graphics:

```bash
rpm-ostree rebase ostree-unverified-registry:ghcr.io/cuadra8998/bazzite-vista:latest
systemctl reboot
```

NVIDIA (use this if you're on `bazzite-nvidia-open`, or you'll lose the NVIDIA driver):

```bash
rpm-ostree rebase ostree-unverified-registry:ghcr.io/cuadra8998/bazzite-vista-nvidia:latest
systemctl reboot
```

Then pick the **VistaThemePlasma** session on the login screen.

## Going back to stock Bazzite

```bash
rpm-ostree rebase ostree-image-signed:docker://ghcr.io/ublue-os/bazzite:stable
systemctl reboot
```

For NVIDIA, use `bazzite-nvidia-open:stable` instead of `bazzite:stable`.

Or, right after a bad update, choose the previous entry in the boot menu
(or run `rpm-ostree rollback`).
