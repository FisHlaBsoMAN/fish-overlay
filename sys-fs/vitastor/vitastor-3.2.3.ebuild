# Copyright 2024-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit cmake git-r3

DESCRIPTION="Fast, strongly-consistent distributed block storage"
HOMEPAGE="https://vitastor.io/"
EGIT_REPO_URI="https://git.yourcmc.ru/vitalif/vitastor.git"
EGIT_SUBMODULES=( '*' )
EGIT_COMMIT="v3.2.3" # пин на релизный тег v3.2.3 (версия, на которой работаем), а не плывущий master

# Указываем версию fio, исходники которой будем использовать для сборки плагина.
# 3.37 - актуальная на данный момент версия, можно менять при необходимости.
FIO_PV="3.37"
SRC_URI="fio? ( https://brick.kernel.dk/snaps/fio-${FIO_PV}.tar.gz )"

LICENSE="GPL-2+"
SLOT="0"
IUSE="fio rdma isal"

DEPEND="
	net-dns/c-ares
	dev-libs/jerasure
	dev-libs/libnl:3
	rdma? ( sys-cluster/rdma-core )
	isal? ( dev-libs/isa-l )
"
# Если собираем плагин, логично, что в системе должен быть установлен сам fio
RDEPEND="${DEPEND}
	fio? ( sys-block/fio )
"
BDEPEND="
	virtual/pkgconfig
"

PATCHES=(
	"${FILESDIR}/${PN}-nbd-headers.patch"
)

src_unpack() {
	# Если флаг fio включен, распаковываем тарбол с исходниками fio
	if use fio; then
		unpack "fio-${FIO_PV}.tar.gz"
	fi
	
	# Скачиваем и распаковываем vitastor (тег v3.2.3)
	git-r3_src_unpack
}

src_prepare() {
	# Применяем патчи (наш nbd-headers.patch)
	cmake_src_prepare

	# Делаем симлинк, как просит документация Vitastor
	if use fio; then
		ln -s "${WORKDIR}/fio-${FIO_PV}" "${S}/fio" || die "Failed to symlink fio sources"
	fi
}

src_configure() {
	
	local mycmakeargs=(
		# usex вернет "yes", если USE="fio" включен, и "no", если выключен
		-DWITH_FIO=$(usex fio yes no)
		-DWITH_QEMU=no
	)
	
	cmake_src_configure
}