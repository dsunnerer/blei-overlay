# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

RUST_MIN_VER="1.99.0"

inherit cargo git-r3

DESCRIPTION="A terminal user interface client for Discord"
HOMEPAGE="https://github.com/chojs23/concord"
EGIT_REPO_URI="https://github.com/chojs23/concord.git"

LICENSE="GPL-3"
# Dependent crate licenses
LICENSE+="
	0BSD Apache-2.0 Apache-2.0-with-LLVM-exceptions BSD-2 BSD Boost-1.0
	CDLA-Permissive-2.0 ISC MIT MPL-2.0 UoI-NCSA Unicode-3.0
	Unicode-DFS-2016 WTFPL-2 ZLIB
"
SLOT="0"
IUSE="+screencast +voice"
REQUIRED_USE="screencast? ( voice )"

DEPEND="
	voice? ( media-libs/alsa-lib )
	screencast? (
		media-libs/libva:=
		media-video/pipewire:=
	)
"
# EGL is dlopen()ed for GPU-assisted screen capture
RDEPEND="
	${DEPEND}
	screencast? ( media-libs/libglvnd )
"
# cmake + git: bundled BoringSSL (btls-sys runs `git init`/`git apply`)
# clang: bindgen for BoringSSL, ThorVG, PipeWire and libva
# nasm: bundled OpenH264 on amd64
BDEPEND="
	dev-build/cmake
	dev-vcs/git
	llvm-core/clang
	virtual/pkgconfig
	screencast? (
		amd64? ( dev-lang/nasm )
	)
"

DOCS=( README.md CHANGELOG.md docs/{keymap-options,theme-options,voice-state-export}.md )

src_unpack() {
	git-r3_src_unpack
	# Fetches crates.io and git dependencies (incl. thorvg-sys submodules)
	cd "${S}" || die
	cargo_live_src_unpack
}

src_configure() {
	local myfeatures=(
		$(usev voice voice-playback)
		$(usev screencast stream-broadcast)
	)
	cargo_src_configure --no-default-features
}

src_install() {
	cargo_src_install
	einstalldocs
}
