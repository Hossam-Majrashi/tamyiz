#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_NAME="tamyiz"
VERSION="1.0.0"
ARCH_DEB="amd64"
ARCH_RPM="x86_64"
BUNDLE_DIR="$ROOT_DIR/build/linux/x64/release/bundle"
PACKAGING_DIR="$ROOT_DIR/linux/packaging"
OUT_DIR="$ROOT_DIR/dist/linux"
WORK_DIR="$(mktemp -d)"

cleanup() {
  rm -rf "$WORK_DIR"
}
trap cleanup EXIT

if [[ "${1:-}" != "--skip-build" ]]; then
  echo "==> Building Flutter Linux release bundle..."
  (cd "$ROOT_DIR" && PATH="$HOME/.cargo/bin:$PATH" flutter build linux --release)
fi

if [[ ! -x "$BUNDLE_DIR/$APP_NAME" ]]; then
  echo "Error: Release bundle not found at $BUNDLE_DIR/$APP_NAME" >&2
  exit 1
fi

echo "==> Generating PNG icon & validating desktop entry..."
rsvg-convert -w 256 -h 256 "$ROOT_DIR/assets/icon.svg" -o "$PACKAGING_DIR/tamyiz.png"
desktop-file-validate "$PACKAGING_DIR/tamyiz.desktop"

rm -rf "$OUT_DIR"
mkdir -p "$OUT_DIR"

# 1. Portable tar.gz archive
echo "==> Creating portable tarball (.tar.gz)..."
TAR_STAGE="$WORK_DIR/tar_stage/${APP_NAME}-${VERSION}-linux-x64"
mkdir -p "$TAR_STAGE"
cp -a "$BUNDLE_DIR/." "$TAR_STAGE/"
cp "$PACKAGING_DIR/tamyiz.desktop" "$TAR_STAGE/"
cp "$PACKAGING_DIR/tamyiz.png" "$TAR_STAGE/"
cp "$ROOT_DIR/LICENSE" "$TAR_STAGE/"
tar -C "$WORK_DIR/tar_stage" -czf "$OUT_DIR/${APP_NAME}-${VERSION}-linux-x64.tar.gz" "${APP_NAME}-${VERSION}-linux-x64"

# 2. Debian package (.deb)
if command -v dpkg-deb >/dev/null 2>&1; then
  echo "==> Creating Debian package (.deb)..."
  DEB_STAGE="$WORK_DIR/deb_stage"
  mkdir -p "$DEB_STAGE/DEBIAN" \
           "$DEB_STAGE/opt/$APP_NAME" \
           "$DEB_STAGE/usr/bin" \
           "$DEB_STAGE/usr/share/applications" \
           "$DEB_STAGE/usr/share/icons/hicolor/256x256/apps" \
           "$DEB_STAGE/usr/share/icons/hicolor/scalable/apps"

  cp -a "$BUNDLE_DIR/." "$DEB_STAGE/opt/$APP_NAME/"
  ln -s "/opt/$APP_NAME/$APP_NAME" "$DEB_STAGE/usr/bin/$APP_NAME"
  cp "$PACKAGING_DIR/tamyiz.desktop" "$DEB_STAGE/usr/share/applications/tamyiz.desktop"
  cp "$PACKAGING_DIR/tamyiz.png" "$DEB_STAGE/usr/share/icons/hicolor/256x256/apps/tamyiz.png"
  cp "$ROOT_DIR/assets/icon.svg" "$DEB_STAGE/usr/share/icons/hicolor/scalable/apps/tamyiz.svg"

  INSTALLED_KB="$(du -sk "$DEB_STAGE/opt/$APP_NAME" | awk '{print $1}')"
  cat > "$DEB_STAGE/DEBIAN/control" <<EOF
Package: $APP_NAME
Version: $VERSION
Section: video
Priority: optional
Architecture: $ARCH_DEB
Installed-Size: $INSTALLED_KB
Depends: libgtk-3-0, libstdc++6, libc6
Maintainer: Hossam Majrashi <Hossam.Majrashi@gmail.com>
Homepage: https://github.com/Hossam-Majrashi/tamyiz
Description: Tamyiz - Local Media Studio (Compare, Laqtat, Cover Editor)
 Offline-first media utility combining Video Quality Compare, Laqtat frame
 grid generator, and lossless audio/video Cover & ID3 Metadata Editor.
EOF
  chmod 0755 "$DEB_STAGE/DEBIAN"
  dpkg-deb --root-owner-group --build "$DEB_STAGE" "$OUT_DIR/${APP_NAME}_${VERSION}_${ARCH_DEB}.deb"
fi

# 3. RPM package (.rpm)
if command -v rpmbuild >/dev/null 2>&1; then
  echo "==> Creating RPM package (.rpm)..."
  RPM_TOP="$WORK_DIR/rpmbuild"
  mkdir -p "$RPM_TOP"/{BUILD,BUILDROOT,RPMS,SOURCES,SPECS,SRPMS}
  cp "$OUT_DIR/${APP_NAME}-${VERSION}-linux-x64.tar.gz" "$RPM_TOP/SOURCES/"
  cp "$ROOT_DIR/assets/icon.svg" "$RPM_TOP/SOURCES/"

  cat > "$RPM_TOP/SPECS/$APP_NAME.spec" <<EOF
%global __os_install_post %{nil}
%global debug_package %{nil}

Name:           $APP_NAME
Version:        $VERSION
Release:        1
Summary:        Tamyiz - Local Media Studio (Compare, Laqtat, Cover Editor)
License:        MIT
URL:            https://github.com/Hossam-Majrashi/tamyiz
Source0:        ${APP_NAME}-${VERSION}-linux-x64.tar.gz
Source1:        icon.svg
BuildArch:      $ARCH_RPM
AutoReqProv:    no

%description
Offline-first media studio combining Video Quality Compare, Laqtat frame grid
generator, and lossless audio/video Cover & ID3 Metadata Editor.

%prep
%setup -q -n ${APP_NAME}-${VERSION}-linux-x64

%install
mkdir -p %{buildroot}/opt/$APP_NAME
cp -a ./* %{buildroot}/opt/$APP_NAME/
mkdir -p %{buildroot}/usr/bin
ln -s /opt/$APP_NAME/$APP_NAME %{buildroot}/usr/bin/$APP_NAME
mkdir -p %{buildroot}/usr/share/applications
cp %{buildroot}/opt/$APP_NAME/tamyiz.desktop %{buildroot}/usr/share/applications/tamyiz.desktop
mkdir -p %{buildroot}/usr/share/icons/hicolor/256x256/apps
cp %{buildroot}/opt/$APP_NAME/tamyiz.png %{buildroot}/usr/share/icons/hicolor/256x256/apps/tamyiz.png
mkdir -p %{buildroot}/usr/share/icons/hicolor/scalable/apps
cp %{SOURCE1} %{buildroot}/usr/share/icons/hicolor/scalable/apps/tamyiz.svg

%files
/opt/$APP_NAME
/usr/bin/$APP_NAME
/usr/share/applications/tamyiz.desktop
/usr/share/icons/hicolor/256x256/apps/tamyiz.png
/usr/share/icons/hicolor/scalable/apps/tamyiz.svg
EOF

  rpmbuild --define "_topdir $RPM_TOP" -bb "$RPM_TOP/SPECS/$APP_NAME.spec"
  find "$RPM_TOP/RPMS" -name "*.rpm" -exec cp {} "$OUT_DIR/" \;
fi

# 4. AppImage (.AppImage)
if command -v appimagetool >/dev/null 2>&1; then
  echo "==> Creating AppImage (.AppImage)..."
  APPDIR="$WORK_DIR/Tamyiz.AppDir"
  mkdir -p "$APPDIR/usr/lib/$APP_NAME" \
           "$APPDIR/usr/share/applications" \
           "$APPDIR/usr/share/icons/hicolor/256x256/apps"

  cp -a "$BUNDLE_DIR/." "$APPDIR/usr/lib/$APP_NAME/"
  cp "$PACKAGING_DIR/tamyiz.desktop" "$APPDIR/tamyiz.desktop"
  cp "$PACKAGING_DIR/tamyiz.desktop" "$APPDIR/usr/share/applications/tamyiz.desktop"
  cp "$PACKAGING_DIR/tamyiz.png" "$APPDIR/tamyiz.png"
  cp "$PACKAGING_DIR/tamyiz.png" "$APPDIR/.DirIcon"
  cp "$PACKAGING_DIR/tamyiz.png" "$APPDIR/usr/share/icons/hicolor/256x256/apps/tamyiz.png"

  cat > "$APPDIR/AppRun" <<'EOF'
#!/usr/bin/env bash
HERE="$(dirname "$(readlink -f "${0}")")"
export LD_LIBRARY_PATH="$HERE/usr/lib/tamyiz/lib:${LD_LIBRARY_PATH:-}"
exec "$HERE/usr/lib/tamyiz/tamyiz" "$@"
EOF
  chmod +x "$APPDIR/AppRun"

  APPIMAGE_EXTRACT_AND_RUN=1 ARCH="$ARCH_RPM" appimagetool --no-appstream \
    "$APPDIR" "$OUT_DIR/Tamyiz-${VERSION}-${ARCH_RPM}.AppImage"
fi

# 5. Arch Linux package (.pkg.tar.zst)
if command -v makepkg >/dev/null 2>&1; then
  echo "==> Creating Arch Linux package (.pkg.tar.zst)..."
  ARCH_STAGE="$WORK_DIR/archpkg"
  mkdir -p "$ARCH_STAGE"
  cp "$OUT_DIR/${APP_NAME}-${VERSION}-linux-x64.tar.gz" "$ARCH_STAGE/"
  cp "$ROOT_DIR/assets/icon.svg" "$ARCH_STAGE/"

  cat > "$ARCH_STAGE/PKGBUILD" <<EOF
pkgname=$APP_NAME
pkgver=$VERSION
pkgrel=1
pkgdesc="Tamyiz - Local Media Studio (Compare, Laqtat, Cover Editor)"
arch=('x86_64')
url="https://github.com/Hossam-Majrashi/tamyiz"
license=('MIT')
depends=('gtk3' 'gcc-libs' 'glibc')
options=('!strip' '!debug')
source=("${APP_NAME}-${VERSION}-linux-x64.tar.gz" "icon.svg")
sha256sums=('SKIP' 'SKIP')

package() {
  cd "\${srcdir}/${APP_NAME}-${VERSION}-linux-x64"
  install -dm755 "\${pkgdir}/opt/$APP_NAME"
  cp -a ./* "\${pkgdir}/opt/$APP_NAME/"
  install -dm755 "\${pkgdir}/usr/bin"
  ln -s "/opt/$APP_NAME/$APP_NAME" "\${pkgdir}/usr/bin/$APP_NAME"
  install -Dm644 "\${pkgdir}/opt/$APP_NAME/${APP_NAME}.desktop" \
    "\${pkgdir}/usr/share/applications/${APP_NAME}.desktop"
  install -Dm644 "\${pkgdir}/opt/$APP_NAME/${APP_NAME}.png" \
    "\${pkgdir}/usr/share/icons/hicolor/256x256/apps/${APP_NAME}.png"
  install -Dm644 "\${srcdir}/icon.svg" \
    "\${pkgdir}/usr/share/icons/hicolor/scalable/apps/${APP_NAME}.svg"
  install -Dm644 "\${pkgdir}/opt/$APP_NAME/LICENSE" \
    "\${pkgdir}/usr/share/licenses/$APP_NAME/LICENSE"
}
EOF

  (
    cd "$ARCH_STAGE"
    PKGDEST="$OUT_DIR" PKGEXT=".pkg.tar.zst" makepkg --nodeps --noconfirm -f
  )
fi

echo "==> Generating SHA256SUMS.txt..."
(cd "$OUT_DIR" && sha256sum * > SHA256SUMS.txt)

echo "==> Built Linux packages in $OUT_DIR:"
ls -lh "$OUT_DIR"
