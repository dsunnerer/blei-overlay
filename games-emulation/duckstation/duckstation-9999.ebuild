# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

CMAKE_ECM_MODE=false
inherit cmake desktop flag-o-matic toolchain-funcs xdg

# Must match dep/PREBUILT-VERSION in the DuckStation source tree.
DEPS_VERSION="release-20261209"

if [[ ${PV} == 9999 ]]; then
	inherit git-r3
	EGIT_REPO_URI="https://github.com/stenzek/duckstation.git"
	EGIT_SUBMODULES=()
	SRC_URI="
		amd64? (
			https://github.com/duckstation/dependencies/releases/download/${DEPS_VERSION}/deps-linux-x64.tar.xz
				-> ${PN}-deps-${DEPS_VERSION}-linux-x64.tar.xz
		)
	"
else
	MY_PV="v${PV/_p/-}"
	SRC_URI="
		https://github.com/stenzek/duckstation/archive/refs/tags/${MY_PV}.tar.gz
			-> ${P}.tar.gz
		amd64? (
			https://github.com/duckstation/dependencies/releases/download/${DEPS_VERSION}/deps-linux-x64.tar.xz
				-> ${PN}-deps-${DEPS_VERSION}-linux-x64.tar.xz
		)
	"
	S="${WORKDIR}/${PN}-${PV/_p/-}"
	KEYWORDS="~amd64"
fi

DESCRIPTION="Fast Sony PlayStation (PSX) emulator"
HOMEPAGE="https://www.duckstation.org/ https://github.com/stenzek/duckstation"

# Upstream licenses DuckStation under CC-BY-NC-ND-4.0 (with packaging
# restrictions in the build scripts). Suitable for personal overlays only;
# do not redistribute built binary packages.
LICENSE="CC-BY-NC-ND-4.0"
SLOT="0"
IUSE="alsa +clang cpu_flags_x86_sse4_1 jack +opengl pulseaudio sndio test +vulkan"
RESTRICT="bindist !test? ( test )"

# DuckStation requires its own prebuilt dependency pack (Qt6, SDL3, Shaderc,
# SPIRV-Cross, SQLite3, libbacktrace, SoundTouchDLL, DiscordRPC, plutosvg,
# FFmpeg, etc.) alongside the host system libraries listed here.
COMMON_DEPEND="
	dev-libs/wayland
	media-libs/fontconfig
	media-libs/libglvnd[X]
	net-misc/curl
	sys-apps/dbus
	virtual/libudev:=
	x11-libs/libX11
	x11-libs/libXext
	x11-libs/libXrandr
	x11-libs/libXScrnSaver
	x11-libs/libxcb[xkb]
	x11-libs/libxkbcommon[X]
	x11-libs/xcb-util-cursor
	x11-libs/xcb-util-image
	x11-libs/xcb-util-keysyms
	x11-libs/xcb-util-renderutil
	x11-libs/xcb-util-wm
	alsa? ( media-libs/alsa-lib )
	jack? ( virtual/jack )
	pulseaudio? ( media-libs/libpulse )
	sndio? ( media-sound/sndio:= )
	vulkan? ( media-libs/vulkan-loader )
"
DEPEND="
	${COMMON_DEPEND}
	x11-base/xorg-proto
"
RDEPEND="${COMMON_DEPEND}"
BDEPEND="
	dev-util/patchelf
	kde-frameworks/extra-cmake-modules
	virtual/pkgconfig
	clang? (
		llvm-core/clang:*
		llvm-core/lld:*
	)
"

QA_PREBUILT="
	opt/${PN}/lib/*
	opt/${PN}/plugins/*
"

src_unpack() {
	if [[ ${PV} == 9999 ]]; then
		git-r3_src_unpack
	else
		unpack "${P}.tar.gz"
	fi

	mkdir -p "${S}/dep/prebuilt" || die
	pushd "${S}/dep/prebuilt" >/dev/null || die
	unpack "${PN}-deps-${DEPS_VERSION}-linux-x64.tar.xz"
	popd >/dev/null || die
}

PATCHES=(
	# Honor UI/UnofficialBuildWarningConfirmed for installs outside /home.
	"${FILESDIR}"/${PN}-unofficial-warning-no-home-check.patch
)

src_prepare() {
	cmake_src_prepare

	local expected_deps
	expected_deps=$(<dep/PREBUILT-VERSION) || die
	if [[ ${expected_deps} != "${DEPS_VERSION}" ]]; then
		eerror "Upstream expects prebuilt deps '${expected_deps}', but DEPS_VERSION='${DEPS_VERSION}'."
		die "Please update DEPS_VERSION in the ebuild to match dep/PREBUILT-VERSION."
	fi

	if [[ ${PV} != 9999 ]]; then
		# Release tarballs lack .git metadata; provide static version info
		# without creating tag.h so the built-in self-updater stays disabled.
		cat <<-EOF > src/scmversion/gen_scmversion.sh || die
			#!/bin/sh
			cat > scmversion.cpp << 'EOS'
			const char* g_scm_hash_str = "${MY_PV}";
			const char* g_scm_branch_str = "release";
			const char* g_scm_tag_str = "${MY_PV}";
			const char* g_scm_version_str = "${MY_PV}";
			const char* g_scm_date_str = "";
			EOS
		EOF
		chmod +x src/scmversion/gen_scmversion.sh || die
	fi
}

src_configure() {
	# Upstream only supports Clang + LLD on Linux.
	if use clang; then
		if ! tc-is-clang; then
			local -x CC=${CHOST}-clang CXX=${CHOST}-clang++
			strip-unsupported-flags
		fi
		if ! tc-ld-is-lld; then
			filter-ldflags '-fuse-ld=*'
			append-ldflags -fuse-ld=lld
		fi
	fi

	local mycmakeargs=(
		-DBUILD_REGTEST=OFF
		# Override cmake.eclass default (ON); in-tree deps/components are
		# meant to be linked statically into duckstation-qt.
		-DBUILD_SHARED_LIBS=OFF
		# Override cmake.eclass default (ON); upstream headers rely on the
		# precompiled headers for common includes (e.g. common/types.h).
		-DCMAKE_DISABLE_PRECOMPILE_HEADERS=OFF
		-DBUILD_TESTS=$(usex test)
		# DuckStation does not use C++20/23 modules; disable scanning to avoid
		# CMake failing to locate CHOST-prefixed clang-scan-deps under Gentoo.
		-DCMAKE_CXX_SCAN_FOR_MODULES=OFF
		-DDISABLE_SSE4=$(usex cpu_flags_x86_sse4_1 OFF ON)
		-DENABLE_OPENGL=$(usex opengl)
		-DENABLE_VULKAN=$(usex vulkan)

		# Explicitly control bundled cubeb audio backends to avoid automagic.
		-DLAZY_LOAD_LIBS=ON
		-DUSE_ALSA=$(usex alsa)
		-DUSE_JACK=$(usex jack)
		-DUSE_PULSE=$(usex pulseaudio)
		-DUSE_SNDIO=$(usex sndio)
	)

	cmake_src_configure
}

src_test() {
	cmake_build common-tests util-tests core-tests
	"${BUILD_DIR}"/bin/common-tests || die
	"${BUILD_DIR}"/bin/util-tests || die
	"${BUILD_DIR}"/bin/core-tests || die
}

src_install() {
	local deps_dir="${S}/dep/prebuilt/linux-x64"
	local app_dir="/opt/${PN}"

	# DuckStation resolves resources/ and translations/ relative to the real
	# executable directory (/proc/self/exe), so keep binary, resources,
	# translations, and prebuilt runtime libraries together under /opt.
	exeinto "${app_dir}/bin"
	doexe "${BUILD_DIR}"/bin/duckstation-qt

	# Replace build-tree relative RPATH with installed layout using DT_RPATH
	# (required so dlopen() finds bundled libraries even under interposers).
	patchelf --force-rpath --set-rpath '$ORIGIN/../lib' \
		"${ED}${app_dir}/bin/duckstation-qt" || die

	insinto "${app_dir}/bin"
	doins -r "${BUILD_DIR}"/bin/resources
	if [[ -d "${BUILD_DIR}"/bin/translations ]]; then
		doins -r "${BUILD_DIR}"/bin/translations
	fi

	# Point bundled Qt6 to its own ABI-matching plugins and translations.
	newins - qt.conf <<-EOF
		[Paths]
		Prefix = ..
		Libraries = lib
		Plugins = plugins
		Translations = bin/translations
	EOF

	# Install prebuilt runtime shared libraries and Qt plugins.
	dodir "${app_dir}/lib"
	find "${deps_dir}/lib" -maxdepth 1 \( -type f -o -type l \) -name '*.so*' \
		-exec cp -a -t "${ED}${app_dir}/lib/" {} + || die
	find "${ED}${app_dir}/lib" -maxdepth 1 -type f -name '*.so*' \
		-exec chmod 0755 {} + || die

	if [[ -d "${deps_dir}/plugins" ]]; then
		dodir "${app_dir}/plugins"
		cp -a "${deps_dir}/plugins/." "${ED}${app_dir}/plugins/" || die
		find "${ED}${app_dir}/plugins" -type f -name '*.so*' \
			-exec chmod 0755 {} + || die
	fi

	dostrip -x "${app_dir}/lib" "${app_dir}/plugins"

	dosym -r "${app_dir}/bin/duckstation-qt" /usr/bin/duckstation-qt

	doicon -s 512 scripts/appimage/org.duckstation.DuckStation.png
	domenu scripts/appimage/org.duckstation.DuckStation.desktop

	dodoc README.md
}

pkg_postinst() {
	xdg_pkg_postinst

	elog "A PS1 or PS2 BIOS ROM image is required to run games and should be"
	elog "placed in ~/.local/share/duckstation/bios/ (or configured via the setup wizard)."
	elog
	elog "Optional community cheat and patch archives (cheats.zip, patches.zip) from"
	elog "https://github.com/duckstation/chtdb/releases/tag/latest can be placed in"
	elog "/opt/${PN}/bin/resources/ if desired."
}
