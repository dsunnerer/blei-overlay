# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI="8"

UNIPATCH_STRICTORDER="yes"
K_NOUSENAME="yes"
K_NOUSEPR="yes"
K_SECURITY_UNSUPPORTED="1"
K_BASE_VER="7.3"
K_EXP_GENPATCHES_NOUSE="1"
K_FROM_GIT="yes"
K_NODRYRUN="yes"
ETYPE="sources"
CKV="${PVR/-r/-git}"

# only use this if it's not an _rc/_pre release
[ "${PV/_pre}" == "${PV}" ] && [ "${PV/_rc}" == "${PV}" ] && OKV="${PV}"
inherit kernel-2
detect_version

# Suffix after detect_version: KERNEL_URI must use the plain -rc tag. Keeps
# /usr/src/linux-* and uname -r distinct from other -rc sources (cachy-sources-git).
EXTRAVERSION+="-tkg"
KV_FULL+="-tkg"
KV="${KV_FULL}"
S="${WORKDIR}/linux-${KV_FULL}"

# files/tkg-patches/${TKG_BRANCH} is a copy of linux-tkg-patches/${TKG_BRANCH} at
# https://github.com/Frogging-Family/linux-tkg/tree/75418c93801edda2cc80d7a37ce057e5dbd0f25b,
# plus 0009-prjc.patch: a local port of linux-tkg-patches/7.3/0009-prjc.patch to 7.4
# (upstream ships no 7.4 Project C patch yet).
TKG_BRANCH="$(ver_cut 1-2)"

DESCRIPTION="Linux kernel with the TKG patchset from Frogging-Family/linux-tkg"
HOMEPAGE="https://github.com/Frogging-Family/linux-tkg"
SRC_URI="${KERNEL_URI}"

KEYWORDS="~amd64"
IUSE="acs-override bmq +bore +clear +misc o3 openrgb pds polly"
REQUIRED_USE="?? ( bmq bore pds )"

K_EXTRAEINFO="This kernel is not supported by Gentoo due to its unstable and
experimental nature. If you have any issues, try a matching vanilla-sources
ebuild -- if the problem is not there, report it to linux-tkg upstream at
https://github.com/Frogging-Family/linux-tkg/issues"

src_prepare() {
	local p="${FILESDIR}/tkg-patches/${TKG_BRANCH}"

	# Same order as _tkg_srcprep in linux-tkg-config/prepare (_distro=Gentoo)
	PATCHES=( "${p}"/0001-add-sysctl-to-disallow-unprivileged-CLONE_NEWUSER-by.patch )
	use clear && PATCHES+=( "${p}"/0002-clear-patches.patch )
	PATCHES+=(
		"${p}"/0003-glitched-base.patch
		"${p}"/0013-gentoo-kconfig.patch
		"${p}"/0013-gentoo-print-loaded-firmware.patch
	)
	use misc && PATCHES+=( "${p}"/0012-misc-additions.patch )
	if use bmq || use pds; then
		PATCHES+=( "${p}"/0009-prjc.patch )
	else
		if use bore; then
			PATCHES+=( "${p}"/0001-bore.patch )
		else
			PATCHES+=( "${p}"/0003-glitched-eevdf-additions.patch )
		fi
		PATCHES+=( "${p}"/0003-glitched-cfs.patch )
	fi
	use o3 && PATCHES+=( "${p}"/0013-optimize_harder_O3.patch )
	use polly && PATCHES+=( "${p}"/0013-clang-polly.patch )
	use acs-override && PATCHES+=( "${p}"/0006-add-acs-overrides_iommu.patch )
	use openrgb && PATCHES+=( "${p}"/0014-OpenRGB.patch )

	kernel-2_src_prepare
}

pkg_postinst() {
	kernel-2_pkg_postinst

	einfo "TKG tweaks are gated by CONFIG_ZENIFY (General setup), enabled by default."
	use bore && einfo "BORE scheduler: CONFIG_SCHED_BORE."
	use bmq && einfo "BMQ scheduler: CONFIG_SCHED_ALT + CONFIG_SCHED_BMQ."
	use pds && einfo "PDS scheduler: CONFIG_SCHED_ALT + CONFIG_SCHED_PDS."
	use o3 && einfo "-O3 build: CONFIG_CC_OPTIMIZE_FOR_PERFORMANCE_O3."
	use polly && einfo "LLVM Polly: CONFIG_POLLY_CLANG (requires LLVM=1 and clang built with polly)."
	use openrgb && einfo "OpenRGB: enable CONFIG_I2C_NCT6775."
	use acs-override && einfo "ACS override: boot with pcie_acs_override=downstream,multifunction."
}
