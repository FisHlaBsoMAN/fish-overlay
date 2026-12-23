# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

CRATES="
"
RUST_MIN_VER="1.85.0"

KFMIN=9999
QTMIN=6.11.2
inherit cargo ecm flag-o-matic plasma.kde.org linux-info pam tmpfiles

DESCRIPTION="Plasma Login Manager"
HOMEPAGE="https://invent.kde.org/plasma/plasma-login-manager"

if [[ ${KDE_BUILD_TYPE} == release && ${PKGBUMPING} != ${PVR} ]]; then
	SRC_URI+=" https://github.com/gentoo-crate-dist/${PN}/releases/download/v${PV}/${P}-crates.tar.xz"
fi

LICENSE="GPL-2+ MIT CC-BY-3.0 CC-BY-SA-3.0 public-domain"
# Dependent crate licenses
LICENSE+=" Apache-2.0 MIT"
SLOT="0"
KEYWORDS=""
IUSE="test"
RESTRICT="!test? ( test )"

DEPEND="
	>=dev-qt/qtbase-${QTMIN}:6[dbus,gui,network]
	>=dev-qt/qtdeclarative-${QTMIN}:6
	>=kde-frameworks/kauth-${KFMIN}:6
	>=kde-frameworks/kcmutils-${KFMIN}:6
	>=kde-frameworks/kconfig-${KFMIN}:6
	>=kde-frameworks/kcoreaddons-${KFMIN}:6
	>=kde-frameworks/kdbusaddons-${KFMIN}:6
	>=kde-frameworks/ki18n-${KFMIN}:6
	>=kde-frameworks/kio-${KFMIN}:6
	>=kde-frameworks/kpackage-${KFMIN}:6
	>=kde-frameworks/kwindowsystem-${KFMIN}:6
	>=kde-plasma/kscreen-${KDE_CATV}:6
	>=kde-plasma/layer-shell-qt-${KDE_CATV}:6
	>=kde-plasma/libplasma-${KDE_CATV}:6=
	>=kde-plasma/plasma-workspace-${KDE_CATV}:6
	sys-apps/systemd:=[pam]
	sys-libs/pam
	x11-libs/libXau
"
RDEPEND="${DEPEND}
	acct-user/plasmalogin
	>=kde-plasma/kwin-${KDE_CATV}
"
BDEPEND="
	dev-build/corrosion
	dev-python/docutils
	>=dev-qt/qttools-${QTMIN}[linguist]
	virtual/pkgconfig
"

pkg_setup() {
	local CONFIG_CHECK="~DRM"
	use kernel_linux && linux-info_pkg_setup
	rust_pkg_setup
}

src_unpack() {
	# Upstream restructuring moved the daemon crate manifest into the
	# pam_plasmalogin_loadkey/ subdirectory. kde.org.eclass'
	# _kde.org_live_corrosion_unpack assumes Cargo.toml sits next to the
	# CMakeLists.txt carrying corrosion_import_crate (it sets S to that dir
	# and fetches ${S}/Cargo.toml), so it dies on the missing
	# src/daemon/Cargo.toml.
	#
	# cargo_live_src_unpack must not be called per crate either: cargo
	# vendor REPLACES the contents of the vendor directory, so a second
	# call deletes the first crate's vendored deps (plasma-login-failure
	# lost gettext-rs that way). Instead synthesize a temporary cargo
	# workspace at the source root covering both corrosion crates and
	# vendor the union in a single call. cargo vendor disambiguates
	# same-name crates at different versions by suffixing the older dir
	# (shlex-1.3.0 next to shlex), so the flat vendor layout stays
	# complete for both crates.
	git-r3_src_unpack
	default

	cat > "${S}/Cargo.toml" <<-EOF || die
	[workspace]
	resolver = "3"
	members = [
		"src/failure",
		"src/daemon/pam_plasmalogin_loadkey",
	]
	EOF

	cargo_live_src_unpack "${S}/Cargo.toml"

	# corrosion (invoked from src_configure via corrosion_import_crate)
	# cannot import a workspace: it would see both crates in one manifest
	# and die with "Found no targets in 2 packages". Drop the temporary
	# workspace so each crate is a standalone package again. Upstream also
	# commits a per-crate Cargo.lock whose pinned versions differ from the
	# workspace resolution that built the vendor dir, so remove those (and
	# the workspace lock) too; each crate then re-resolves offline against
	# the union vendor dir instead of failing on a lock/vendor mismatch.
	rm -f "${S}/Cargo.toml" \
		"${S}/Cargo.lock" \
		"${S}/src/failure/Cargo.lock" \
		"${S}/src/daemon/pam_plasmalogin_loadkey/Cargo.lock"
}

src_prepare() {
	touch 01gentoo.conf || die

	cat <<-EOF >> 01gentoo.conf
	[General]
	# Remove qtvirtualkeyboard as InputMethod default
	InputMethod=
	EOF

	ecm_src_prepare

	if ! use test; then
		sed -e "/^find_package/s/ Test//" -i CMakeLists.txt || die
		cmake_comment_add_subdirectory test
	fi
}

src_configure() {
	# Rust extensions are incompatible with C/C++ LTO compiler see e.g.
	# https://bugs.gentoo.org/910220
	filter-lto

	local mycmakeargs=(
		# Don't use the generic name, bug #980039
		-DDBUS_CONFIG_FILENAME=org.freedesktop.plasmalogin.conf
		-DRUNTIME_DIR=/run/plasmalogin
		# We install our own, our layout isn't in the upstream repo
		-DINSTALL_PAM_CONFIGURATION=OFF
		# If non-systemd compat ever arrives, we can try 7
		# again to be in sync with CHECKVT from display-manager,
		# but until then, stick with upstream default of 1.
		#-DPLASMALOGIN_INITIAL_VT=7
	)

	ecm_src_configure
}

src_install() {
	ecm_src_install

	insinto /etc/plasmalogin.conf.d/
	doins "${S}"/01gentoo.conf

	newpamd "${FILESDIR}"/plasmalogin.pam plasmalogin
	newpamd "${FILESDIR}"/plasmalogin-autologin.pam plasmalogin-autologin
	newpamd "${FILESDIR}"/plasmalogin-greeter.pam plasmalogin-greeter
}

pkg_postinst() {
	tmpfiles_process plasmalogin.conf
}
