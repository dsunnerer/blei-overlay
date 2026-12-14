# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit go-module shell-completion

DESCRIPTION="Glamorous agentic AI coding assistant for your terminal"
HOMEPAGE="https://charm.sh/crush https://github.com/charmbracelet/crush"

if [[ ${PV} == 9999 ]]; then
	inherit git-r3
	EGIT_REPO_URI="https://github.com/charmbracelet/crush.git"
else
	# Upstream does not vendor dependencies. Generate the vendor tarball with
	# `go mod vendor` in the unpacked source, then
	# `tar -caf ${P}-vendor.tar.xz ${P}/vendor`, and place it in DISTDIR.
	SRC_URI="
		https://github.com/charmbracelet/crush/archive/refs/tags/v${PV}.tar.gz -> ${P}.tar.gz
		${P}-vendor.tar.xz
	"
	KEYWORDS="~amd64 ~arm64"
fi

LICENSE="FSL-1.1-MIT"
# Dependent licenses
LICENSE+=" Apache-2.0 BSD BSD-2 ISC MIT MPL-2.0 Unlicense || ( FTL GPL-2+ )"
SLOT="0"
IUSE="test"
RESTRICT="!test? ( test )"

BDEPEND=">=dev-lang/go-1.27.4"

src_unpack() {
	if [[ ${PV} == 9999 ]]; then
		git-r3_src_unpack
		go-module_live_vendor
	else
		default
	fi
}

src_compile() {
	# Upstream builds statically with CGO disabled; all deps are pure Go.
	export CGO_ENABLED=0
	ego build -trimpath \
		-ldflags "-X github.com/charmbracelet/crush/internal/version.Version=${PV}" \
		-o crush .

	./crush completion bash > crush.bash || die
	./crush completion zsh > crush.zsh || die
	./crush completion fish > crush.fish || die
	./crush man > crush.1 || die
}

src_test() {
	ego test ./...
}

src_install() {
	dobin crush
	doman crush.1
	newbashcomp crush.bash crush
	newzshcomp crush.zsh _crush
	newfishcomp crush.fish crush.fish
	einstalldocs
}
