# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit go-module git-r3

DESCRIPTION="A cross-platform command-line tool for executing jobs in parallel"
HOMEPAGE="https://github.com/shenwei356/rush"
EGIT_REPO_URI="https://github.com/shenwei356/rush.git"

# Notice we completely removed SRC_URI

LICENSE="MIT"
SLOT="0"
KEYWORDS="" # Live ebuilds must have empty keywords
IUSE="test"

RESTRICT="!test? ( test )"

src_unpack() {
	git-r3_src_unpack
	go-module_live_vendor
}

src_compile() {
	ego build -o rush
}

src_test() {
	ego test ./...
}

src_install() {
	dobin rush
	einstalldocs
}
