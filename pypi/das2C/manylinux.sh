#!/bin/bash
# Build the PyPI wheel in a manylinux container, then install and spot
# check it there.  Arguments are passed to make, e.g.
#
#   ./manylinux.sh              build, check, try
#   ./manylinux.sh clean
#
# Environment:
#
#   ENGINE   podman (default) or docker.  Rootless podman leaves the build
#            tree owned by you; docker leaves it owned by root.
#   JOBS     parallel make jobs, default half the processors
#
# The image is pinned to manylinux_2_28 (AlmaLinux 8, glibc 2.28), as
# das3py's wheels are.  The build tree is kept apart from a host build's,
# so no object compiled against the host's C library gets in.
set -e -o pipefail

ENGINE=${ENGINE:-podman}
JOBS=${JOBS:-$(( $(nproc) / 2 > 0 ? $(nproc) / 2 : 1 ))}
PLAT=manylinux_2_28_x86_64
IMAGE=quay.io/pypa/$PLAT

TOP=$(cd "$(dirname "$0")/../.." && pwd)
SUB=pypi/das2C

# The Perl modules are for OpenSSL's Configure; the image's perl lacks them.
# ncompress gives uncompress, which das2C's make runs on NAIF's cspice.tar.Z.
# zlib-devel since the programs link the system zlib, which manylinux
# allows.  No expat-devel or fftw-devel: the recipe builds both, and with no
# system copy a link that strays to one fails instead of quietly working.
# Python 3.12 runs mkwheel.py and the trial venv; any 3.x would do.
#
# TAR_OPTIONS: the build runs as root in the container, and GNU tar as root
# gives extracted files the owners recorded in the archive (expat, FFTW,
# OpenSSL, CDF, CSPICE).  Under rootless podman those are unprivileged host
# IDs, and on an NFS-mounted tree the chown fails and stops the build.  Set
# in the environment, so it reaches the tar calls inside das2C's make too.
$ENGINE run --rm -e TAR_OPTIONS=--no-same-owner \
	-v "$TOP:/dasPackage:Z" -w "/dasPackage/$SUB" "$IMAGE" \
	bash -c '
		set -e
		dnf install -y -q perl-IPC-Cmd perl-Time-Piece zlib-devel ncompress
		make -j'"$JOBS"' PLAT='"$PLAT"' WORK=/dasPackage/tmp/pypi_das2C.'"$PLAT"' \
		     PYTHON=/opt/python/cp312-cp312/bin/python "${@:-all}"
		[ $# -gt 0 ] || make PLAT='"$PLAT"' WORK=/dasPackage/tmp/pypi_das2C.'"$PLAT"' \
		     PYTHON=/opt/python/cp312-cp312/bin/python try
	' -- "$@"
