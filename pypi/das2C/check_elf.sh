#!/bin/bash
# Checks the staged programs and library against a wheel platform tag
# before they are zipped.  Run by 'make check'.
#
#   check_elf.sh PLAT STAGE LIBSO
#
# For manylinux_X_Y_<arch> tags:
#   - every NEEDED library is one manylinux lets a wheel assume (glibc's
#     own, libz, libgcc_s), or the package's own LIBSO;
#   - no versioned glibc symbol is newer than X.Y.
# For any tag:
#   - each program that uses LIBSO finds it through DT_RUNPATH
#     $ORIGIN/../lib, and has no DT_RPATH;
#   - the library exports no OpenSSL, FFTW or expat symbols.
#
# Stands in for auditwheel, which can't follow this layout: it resolves a
# program's $ORIGIN/../lib inside the unpacked wheel, where the library is
# not (wheel/<name>.data/scripts/../lib), and its repair would move the
# library into <name>.libs/ where the installed programs won't look.
# 'auditwheel show' is still worth reading as a second opinion.

set -u -o pipefail

if [ $# -ne 3 ]; then
	echo "usage: $0 PLAT STAGE LIBSO" >&2
	exit 2
fi
PLAT=$1
STAGE=$2
LIBSO=$3

# What manylinux_2_28 lets a wheel take from the system, cut down to what a
# C program could plausibly pick up.  From auditwheel's policy list; libz is
# there too, which das3py's wheels rely on as well.
ALLOWED="libc.so.6 libm.so.6 libdl.so.2 librt.so.1 libpthread.so.0
libz.so.1 libgcc_s.so.1 ld-linux-x86-64.so.2 ld-linux-aarch64.so.1"

GLIBC_MAX=
if [[ $PLAT =~ ^manylinux_([0-9]+)_([0-9]+)_ ]]; then
	GLIBC_MAX="${BASH_REMATCH[1]}.${BASH_REMATCH[2]}"
fi

nErr=0
err(){ echo "FAIL: $*" >&2; nErr=$((nErr + 1)); }

# Highest GLIBC_x.y a file asks for, "0" if none
glibc_need(){
	objdump -T "$1" | grep -o 'GLIBC_[0-9.]*' | sed 's/GLIBC_//' \
		| sort -t. -k1,1n -k2,2n -k3,3n | tail -1
}

# True if version $1 > version $2
ver_gt(){
	[ "$1" != "$2" ] && \
	[ "$(printf '%s\n%s\n' "$1" "$2" | sort -t. -k1,1n -k2,2n -k3,3n | tail -1)" = "$1" ]
}

files=("$STAGE/lib/$LIBSO" "$STAGE"/bin/*)
worst=0
for f in "${files[@]}"; do
	name=${f#$STAGE/}
	# The magic number, since manylinux images have no file(1)
	if [ "$(head -c 4 "$f" | od -An -tx1 | tr -d ' ')" != 7f454c46 ]; then
		err "$name: not an ELF file"
		continue
	fi

	needed=$(readelf -dW "$f" | sed -n 's/.*(NEEDED).*\[\(.*\)\]/\1/p')
	for n in $needed; do
		[ "$n" = "$LIBSO" ] && continue
		case " $(echo $ALLOWED) " in
		*" $n "*) ;;
		*) err "$name: needs $n" ;;
		esac
	done

	need=$(glibc_need "$f")
	need=${need:-0}
	ver_gt "$need" "$worst" && worst=$need
	if [ -n "$GLIBC_MAX" ] && ver_gt "$need" "$GLIBC_MAX"; then
		err "$name: needs GLIBC_$need, $PLAT allows $GLIBC_MAX"
	fi

	if [ "${name%%/*}" = bin ]; then
		# A program that calls nothing in the library (das1_bin_avg) loses
		# it to --as-needed, which is fine; one that does must find it.
		# DT_RUNPATH, not the older DT_RPATH that RHEL's ld writes unless
		# told otherwise: only RUNPATH yields to LD_LIBRARY_PATH, and das2C
		# links with --enable-new-dtags to get it.
		if echo "$needed" | grep -qxF "$LIBSO"; then
			rp=$(readelf -dW "$f" | sed -n 's/.*(RUNPATH).*\[\(.*\)\]/\1/p')
			old=$(readelf -dW "$f" | sed -n 's/.*(RPATH).*\[\(.*\)\]/\1/p')
			[ -z "$old" ] || err "$name: has DT_RPATH '$old', want DT_RUNPATH"
			[ "$rp" = '$ORIGIN/../lib' ] || err "$name: DT_RUNPATH is '$rp'"
		else
			echo "note: $name does not use $LIBSO"
		fi
	fi
done

# Statically linked dependencies stay private to the library
leaks=$(nm -D --defined-only "$STAGE/lib/$LIBSO" | awk '{print $3}' \
	| grep -E '^(SSL_|EVP_|OPENSSL_|CRYPTO_|ERR_|BIO_|fftw_|XML_)' | head -5)
[ -n "$leaks" ] && err "$LIBSO exports dependency symbols: $leaks ..."

nExp=$(nm -D --defined-only "$STAGE/lib/$LIBSO" | wc -l)
echo "checked ${#files[@]} files for $PLAT: newest glibc symbol GLIBC_$worst," \
     "$LIBSO exports $nExp symbols"

if [ $nErr -gt 0 ]; then
	echo "$nErr problem(s)" >&2
	exit 1
fi
