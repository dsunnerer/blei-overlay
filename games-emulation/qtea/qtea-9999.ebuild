# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

AUTOTOOLS_AUTO_DEPEND=no
inherit autotools cmake flag-o-matic git-r3 toolchain-funcs xdg

DESCRIPTION="Qt6 frontend building standalone Jolly Good emulators from static cores"
HOMEPAGE="https://gitlab.com/jgemu/qtea"

# QTea only supports cores linked in statically, so every enabled core is
# built from source here and gets its own executable named after it. The
# core's assets are read from its games-emulation/<core>-jg package, so the
# versions below must match the ones in the tree.
QTEA_CORES=(
	bsnes cega cen64 gambatte geolith jollycv mednafen melonds mgba nestopia
	prosystem sameboy vecx
)
declare -gA QTEA_CORE_PV=(
	[bsnes]=2.1.1
	[cega]=0.6.3
	[cen64]=0.4.1
	[gambatte]=0.6.1
	[geolith]=0.5.0
	[jollycv]=2.1.0
	[mednafen]=1.32.1.2
	[melonds]=1.1.0.1
	[mgba]=0.10.5.1
	[nestopia]=2.0.0
	[prosystem]=1.5.4
	[sameboy]=1.0.3.1
	[vecx]=1.2.4
)
# Cores whose Jolly Good Makefile is not at the top of the source tree.
declare -gA QTEA_CORE_SUBDIR=(
	[mednafen]=jollygood
	[melonds]=jollygood
	[mgba]=jollygood
	[sameboy]=jollygood
)

EGIT_REPO_URI="https://gitlab.com/jgemu/${PN}.git"
SRC_URI=
IUSE="cpu_flags_x86_avx"
REQUIRED_USE="|| ( ${QTEA_CORES[*]} )"
QTEA_CORE_RDEPEND=
for _qtea_core in "${QTEA_CORES[@]}"; do
	_qtea_pv=${QTEA_CORE_PV[${_qtea_core}]}
	SRC_URI+=" ${_qtea_core}? (
		https://gitlab.com/jgemu/${_qtea_core}/-/archive/${_qtea_pv}/${_qtea_core}-${_qtea_pv}.tar.bz2
	)"
	IUSE+=" ${_qtea_core}"
	QTEA_CORE_RDEPEND+=" ${_qtea_core}? ( ~games-emulation/${_qtea_core}-jg-${_qtea_pv} )"
done
unset _qtea_core _qtea_pv
IUSE=${IUSE/ nestopia/ +nestopia}

LICENSE="
	BSD MIT public-domain ZLIB
	bsnes? ( GPL-3+ ISC LGPL-2.1+ )
	cega? ( MPL-2.0 )
	cen64? ( BSD-2 )
	gambatte? ( GPL-2 )
	geolith? ( MIT-0 )
	mednafen? ( GPL-2 GPL-2+ LGPL-2.1+ )
	melonds? ( BSD-2 FatFs GPL-3+ LGPL-2.1+ Unlicense )
	mgba? ( BSD-2 MPL-2.0 )
	nestopia? ( GPL-2+ )
	prosystem? ( GPL-2+ )
"
SLOT="0"

DEPEND="
	app-arch/libarchive:=
	dev-qt/qtbase:6[gui,opengl,widgets]
	>=media-libs/jg-2.0.0:1
	media-libs/libepoxy
	media-libs/libsdl3
	media-libs/speexdsp
	bsnes? ( media-libs/libsamplerate )
	geolith? ( dev-libs/miniz:= )
	mednafen? (
		app-arch/zstd
		dev-libs/lzo:2
		>=dev-libs/trio-1.17
		media-libs/flac
		virtual/minizip:=
		virtual/libiconv
	)
"
# Each executable is named after its core, as are the ones these install.
RDEPEND="
	${DEPEND}
	${QTEA_CORE_RDEPEND}
	mednafen? ( !games-emulation/mednafen )
	mgba? ( !games-emulation/mgba )
	nestopia? ( !games-emulation/nestopia )
"
BDEPEND="
	virtual/pkgconfig
	mednafen? ( ${AUTOTOOLS_DEPEND} )
	sameboy? ( >=dev-util/rgbds-0.6.0 )
"

# Prints the directory holding the core's Jolly Good Makefile; the static
# build lands in its <core> subdirectory.
qtea_core_makedir() {
	local core=${1}
	echo "${WORKDIR}/${core}-${QTEA_CORE_PV[${core}]}/${QTEA_CORE_SUBDIR[${core}]:-.}"
}

# Builds the core's static archive and the jg-static.mk QTea reads.
qtea_core_compile() {
	local core=${1}
	# Scoped to this core: the flag-o-matic calls below edit these.
	local -x CFLAGS=${CFLAGS} CXXFLAGS=${CXXFLAGS} CPPFLAGS=${CPPFLAGS}
	local -x LDFLAGS=${LDFLAGS} FFLAGS=${FFLAGS} FCFLAGS=${FCFLAGS}
	local args=(
		AR="$(tc-getAR)"
		CC="$(tc-getCC)"
		CXX="$(tc-getCXX)"
		CC_FOR_BUILD="$(tc-getBUILD_CC)"
		CXX_FOR_BUILD="$(tc-getBUILD_CXX)"
		PKG_CONFIG="$(tc-getPKG_CONFIG)"
		PREFIX="${EPREFIX}"/usr
		LIBDIR="${EPREFIX}/usr/$(get_libdir)"
		ENABLE_STATIC_JG=1
	)

	case ${core} in
		geolith)
			args+=( ENABLE_CHDR=0 USE_EXTERNAL_MINIZ=1 )
			;;
		mednafen)
			args+=( USE_EXTERNAL_TRIO=1 )
			;;
		melonds)
			# https://bugs.gentoo.org/931907
			# https://github.com/melonDS-emu/melonDS/issues/2349
			append-flags -fno-strict-aliasing
			filter-lto
			;;
	esac

	emake -C "$(qtea_core_makedir "${core}")" "${args[@]}" static-jg
}

src_unpack() {
	# git-r3 fetches QTea only; the released cores come as tarballs.
	git-r3_src_unpack
	default
}

src_prepare() {
	cmake_src_prepare

	if use mednafen; then
		pushd "$(qtea_core_makedir mednafen)"/conf >/dev/null || die
		eautoreconf
		popd >/dev/null || die
	fi
}

src_configure() {
	# QTea's CMake configure needs the built core archive, so it runs in
	# src_compile once that exists.
	if use mednafen; then
		pushd "$(qtea_core_makedir mednafen)"/conf >/dev/null || die
		econf $(use_enable cpu_flags_x86_avx avx)
		popd >/dev/null || die
	fi
}

src_compile() {
	local core
	for core in "${QTEA_CORES[@]}"; do
		use "${core}" || continue

		einfo "Building ${core} static core"
		qtea_core_compile "${core}"

		einfo "Building QTea for ${core}"
		local mycmakeargs=(
			-DQTEA_CORE_DIR="$(qtea_core_makedir "${core}")/${core}"
			-DQTEA_SYSTEM_CORE_ASSETS=ON
		)
		BUILD_DIR="${WORKDIR}/${core}_build" cmake_src_configure
		BUILD_DIR="${WORKDIR}/${core}_build" cmake_src_compile
	done
}

src_install() {
	local core
	for core in "${QTEA_CORES[@]}"; do
		use "${core}" || continue
		BUILD_DIR="${WORKDIR}/${core}_build" DESTDIR="${D}" cmake_build install
	done
	einstalldocs
}
