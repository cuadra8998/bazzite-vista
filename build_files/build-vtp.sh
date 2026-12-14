#!/usr/bin/env bash
# Builds VistaThemePlasma and its companion projects (same set as upstream
# install.sh), installing each one into the builder (so later projects can find
# it) and into /out (which becomes part of the final image).
set -euo pipefail

BRANCH="Plasma/6.8"
STAGE=/out
SRC=/tmp/vtp-src
mkdir -p "$STAGE" "$SRC"

# --- Build dependencies ------------------------------------------------------
# The -devel packages must be the exact build of what the image runs, or the
# KWin effects / libplasma fork break. Bazzite can lag behind Fedora's repos, so
# any exact build the repos no longer carry is fetched from Fedora's Koji.
PKGS=(
    git gcc gcc-c++ cmake ninja-build make extra-cmake-modules unzip curl patchelf binutils
    qt6-qtbase-devel qt6-qtbase-private-devel qt6-qtdeclarative-devel
    qt6-qtsvg-devel qt6-qtwayland-devel qt6-qtmultimedia-devel qt6-qt5compat-devel
    qt6-qttools-devel
    kwin-devel kdecoration-devel libplasma-devel plasma-workspace-devel
    plasma-activities-devel plasma-activities-stats-devel plasma5support-devel
    libksysguard-devel layer-shell-qt-devel polkit-qt6-1-devel
    kf6-karchive-devel kf6-kauth-devel kf6-kbookmarks-devel kf6-kcmutils-devel
    kf6-kcodecs-devel kf6-kcolorscheme-devel kf6-kcompletion-devel kf6-kconfig-devel
    kf6-kconfigwidgets-devel kf6-kcoreaddons-devel kf6-kcrash-devel kf6-kdbusaddons-devel
    kf6-kdeclarative-devel kf6-kglobalaccel-devel kf6-kguiaddons-devel kf6-ki18n-devel
    kf6-kiconthemes-devel kf6-kio-devel kf6-kirigami-devel kf6-kitemmodels-devel
    kf6-kitemviews-devel kf6-kjobwidgets-devel kf6-knewstuff-devel kf6-knotifications-devel
    kf6-knotifyconfig-devel kf6-kpackage-devel kf6-krunner-devel kf6-kservice-devel
    kf6-ksvg-devel kf6-kstatusnotifieritem-devel kf6-kwidgetsaddons-devel
    kf6-kwindowsystem-devel kf6-kxmlgui-devel kf6-qqc2-desktop-style kf6-solid-devel
    kf6-sonnet-devel kf6-attica-devel kf6-frameworkintegration-devel kf6-kdoctools-devel
    wayland-devel wayland-protocols-devel plasma-wayland-protocols-devel
    libepoxy-devel libdrm-devel vulkan-headers vulkan-loader-devel
    libX11-devel libxcb-devel xcb-util-devel xcb-util-keysyms-devel
    gmp-ecm-devel
)

# Source package -> "version-release" of everything installed in the image.
declare -A INSTALLED
while read -r srpm; do
    [[ $srpm =~ ^(.+)-([^-]+)-([^-]+)\.src\.rpm$ ]] && INSTALLED[${BASH_REMATCH[1]}]="${BASH_REMATCH[2]}-${BASH_REMATCH[3]}"
done < <(rpm -qa --qf '%{SOURCERPM}\n' | sort -u)

# Every version of those packages the repos offer.
declare -A AVAILABLE
while read -r nvra; do AVAILABLE[$nvra]=1; done < <(
    dnf5 -q repoquery --arch=x86_64,noarch --qf '%{name}-%{version}-%{release}.%{arch}\n' "${PKGS[@]}")

mkdir -p /tmp/koji
specs=()
while read -r name src arch; do
    vr=${INSTALLED[$src]:-}
    if [[ -z $vr ]]; then specs+=("$name"); continue; fi      # nothing from this source ships in the image
    rpm -q "$name-$vr.$arch" &>/dev/null && continue           # already installed
    if [[ -n ${AVAILABLE[$name-$vr.$arch]:-} ]]; then specs+=("$name-$vr.$arch"); continue; fi
    v=${vr%-*}; r=${vr##*-}
    echo "Fetching $name-$vr.$arch from Koji"
    curl -fsSL --retry 3 -o "/tmp/koji/$name-$vr.$arch.rpm" \
        "https://kojipkgs.fedoraproject.org/packages/$src/$v/$r/$arch/$name-$vr.$arch.rpm"
    specs+=("/tmp/koji/$name-$vr.$arch.rpm")
done < <(dnf5 -q repoquery --latest-limit=1 --arch=x86_64,noarch \
             --qf '%{name} %{source_name} %{arch}\n' "${PKGS[@]}" | sort -u)

rpm -qa --qf '%{NAME} %{EVR}\n' | sort > /tmp/rpms-before
dnf5 -y install --setopt=install_weak_deps=False "${specs[@]}"
rpm -qa --qf '%{NAME} %{EVR}\n' | sort > /tmp/rpms-after

changed=$(join /tmp/rpms-before /tmp/rpms-after | awk '$2 != $3 {print $1": "$2" -> "$3}')
if [[ -n "$changed" ]]; then
    echo "!! Installing build dependencies changed packages that ship in the image:"
    echo "$changed"
    if grep -qE '^(kwin|libplasma|plasma-|kdecoration|qt6-|kf6-|layer-shell)' <<<"$changed"; then
        echo "!! Refusing to build the theme against different KDE/Qt versions than the image runs."
        exit 1
    fi
fi

# --- Build helper ------------------------------------------------------------
# build <dir> <git url> <branch or ""> [extra cmake args...]
build() {
    local name=$1 url=$2 branch=$3; shift 3
    echo "::group::Building $name"
    if [[ ! -d "$SRC/$name" ]]; then
        if [[ -n "$branch" ]]; then
            git clone --depth 1 -b "$branch" "$url" "$SRC/$name"
        else
            git clone --depth 1 "$url" "$SRC/$name"
        fi
    fi
    echo "$name $(git -C "$SRC/$name" rev-parse HEAD)" >> "$STAGE/usr/share/vistathemeplasma-image/sources.txt"
    # Local fixes, applied in order; the build fails if one no longer applies.
    for p in /tmp/patches/"$name"/*.patch; do
        [[ -e "$p" ]] || continue
        echo "Applying $(basename "$p")"
        git -C "$SRC/$name" apply --verbose "$p"
        echo "  patch: $(basename "$p")" >> "$STAGE/usr/share/vistathemeplasma-image/sources.txt"
    done
    cmake -S "$SRC/$name" -B "$SRC/$name/build" -G Ninja \
        -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr -DBUILD_TESTING=OFF "$@"
    cmake --build "$SRC/$name/build"
    cmake --install "$SRC/$name/build"
    DESTDIR="$STAGE" cmake --install "$SRC/$name/build"
    echo "::endgroup::"
}

mkdir -p "$STAGE/usr/share/vistathemeplasma-image"
: > "$STAGE/usr/share/vistathemeplasma-image/sources.txt"

# Modified libplasma replaces the system one file-for-file, so it has to be the
# same version as the libplasma in the image.
git clone --depth 1 -b "$BRANCH" https://gitgud.io/aeroshell/libplasma.git "$SRC/libplasma"
vtp_ver=$(sed -nE 's/^set\(PROJECT_VERSION "([^"]+)"\).*/\1/p' "$SRC/libplasma/CMakeLists.txt")
sys_ver=$(rpm -q --qf '%{VERSION}' libplasma)
if [[ "$vtp_ver" != "$sys_ver" ]]; then
    echo "!! Bazzite ships libplasma $sys_ver but the VistaThemePlasma fork is $vtp_ver; refusing to build."
    exit 1
fi

build libplasma                https://gitgud.io/aeroshell/libplasma.git                 "$BRANCH"
(cd "$STAGE" && sha256sum "usr/lib64/libPlasma.so.$vtp_ver") > "$STAGE/usr/share/vistathemeplasma-image/libplasma.sha256"
build uac-polkit-agent         https://gitgud.io/aeroshell/uac-polkit-agent.git          "$BRANCH" -DCMAKE_INSTALL_LIBEXECDIR=libexec/kf6
build smod                     https://gitgud.io/aeroshell/smod.git                      "$BRANCH"
build aeroshell-workspace      https://gitgud.io/aeroshell/aeroshell-workspace.git       "$BRANCH"
build aeroshell-kwin-components https://gitgud.io/aeroshell/aeroshell-kwin-components.git "$BRANCH" -DKWIN_BUILD_WAYLAND=ON
# aeroshell-sddm-kcm is skipped: Bazzite uses Plasma Login Manager, not SDDM.
build vistathemeplasma-icons   https://gitgud.io/aeroshell/vtp/vistathemeplasma-icons.git  ""
build vistathemeplasma-sounds  https://gitgud.io/aeroshell/vtp/vistathemeplasma-sounds.git ""
build wmp-toolbar-plasmoid     https://gitgud.io/catpswin56/wmp-toolbar-plasmoid.git        ""
build vistathemeplasma         https://github.com/aeroshell-desktop/vistathemeplasma.git   "$BRANCH" -DCMAKE_INSTALL_LIBEXECDIR=libexec

# /var and /opt contents are not updated by image deployments; keep everything
# in /usr and /etc.
# Some KWin effects (smodglow) link to the SMOD decoration plugin by name. That
# only resolves if KWin happened to load the decoration first, so give every
# such library a search path to the plugin directory.
while IFS= read -r -d '' f; do
    if readelf -d "$f" 2>/dev/null | grep -q 'NEEDED.*\[org\.smod\.smod\.so\]'; then
        rel=$(realpath -m --relative-to="$(dirname "$f")" "$STAGE/usr/lib64/qt6/plugins/org.kde.kdecoration3")
        echo "Adding \$ORIGIN/$rel to the search path of ${f#$STAGE}"
        patchelf --add-rpath "\$ORIGIN/$rel" "$f"
    fi
done < <(find "$STAGE/usr" -type f -name '*.so*' -print0)

# List every shipped library/executable so the final image can check that all
# of them resolve their dependencies.
(cd "$STAGE" && find usr -type f \( -name '*.so*' -o -perm -u+x \) -exec sh -c \
    'head -c4 "$1" | grep -q ELF && echo "/$1"' _ {} \;) > "$STAGE/usr/share/vistathemeplasma-image/elf-files.txt"

for d in var opt usr/local; do
    if [[ -e "$STAGE/$d" ]]; then
        echo "!! Build installed files under /$d, which an image can't ship reliably:"
        find "$STAGE/$d" | head -20
        exit 1
    fi
done

echo "Staged files:"
du -sh "$STAGE"
