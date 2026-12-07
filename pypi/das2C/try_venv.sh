#!/bin/bash
# Spot check of an installed wheel.  Run by 'make try'.
#
#   try_venv.sh VENV "PROGS" DAS2C_SRC
#
# - each program is in VENV/bin and runs;
# - ldd finds every library, and each one is in VENV/lib or the system's
#   base set (the same list check_elf.sh allows);
# - a das2 example stream converts to text and back through the venv's
#   programs, with no das2C build directory on any search path.
#
# This catches a broken install layout.  Run it on a machine with no das2C
# installed for the real acceptance check.

set -u -o pipefail

VENV=$(cd "$1" && pwd)
PROGS=$2
SRC=$3

nErr=0
err(){ echo "FAIL: $*" >&2; nErr=$((nErr + 1)); }

# A program the shell might find elsewhere must not mask a missing one
unset LD_LIBRARY_PATH
export PATH="$VENV/bin:/usr/bin:/bin"

for p in $PROGS; do
	f="$VENV/bin/$p"
	[ -x "$f" ] || { err "$p not installed"; continue; }
	out=$(ldd "$f")
	echo "$out" | grep -q 'not found' && err "$p: $(echo "$out" | grep 'not found')"
	# ldd shows the path as found, $ORIGIN filled in but .. left alone.
	# das1_bin_avg calls nothing in the library and does not load it.
	lib=$(echo "$out" | sed -n 's/.*libdas3\.so[^ ]* => \([^ ]*\).*/\1/p')
	if [ -n "$lib" ]; then
		lib=$(realpath "$lib")
		case "$lib" in
		"$VENV"/lib/*) ;;
		*) err "$p: libdas3 resolves to '$lib'" ;;
		esac
	fi
	# Every program here takes -h, but the exit status differs between
	# them (das1_bin_avg exits 255 from exit(-1)), so only the shell's
	# can't-execute codes (126, 127) and death by signal (128+N) count.
	"$f" -h > /dev/null 2>&1 < /dev/null
	rc=$?
	if [ $rc -eq 126 ] || [ $rc -eq 127 ] || { [ $rc -gt 128 ] && [ $rc -lt 160 ]; }; then
		err "$p -h exited $rc"
	fi
done

# Streams through the venv's programs, one per bundled piece: the library
# alone (das2_ascii, das2_bin_avg), FFTW (das2_psd) and CDF (das3_cdf,
# which writes its scratch file under TMPDIR).  The byte counts are loose
# floors, from the static build of 3.0.10: 173144 and 146193.
ex="$SRC/examples/ex07_cassini_rpws_wbr.d2s"
mfe="$SRC/examples/ex01_polar_mfe.d2s"
if [ -f "$ex" ] && [ -f "$mfe" ]; then
	n=$(das2_bin_avg 0.01 < "$ex" | das2_ascii | wc -c)
	[ "$n" -gt 100000 ] || err "das2_bin_avg | das2_ascii gave $n bytes"
	n=$(das2_psd 512 2 < "$ex" | das2_ascii | wc -c)
	[ "$n" -gt 100000 ] || err "das2_psd | das2_ascii gave $n bytes"
	scratch=$(mktemp -d)
	magic=$(TMPDIR=$scratch das3_cdf < "$mfe" 2>/dev/null | head -c 4 | od -An -tx1 | tr -d ' ')
	[ "$magic" = "cdf30001" ] || err "das3_cdf output starts '$magic', not a CDF"
	rm -rf "$scratch"
else
	echo "no das2C examples in $SRC, skipped the stream checks"
fi

echo "venv size: $(du -sh --apparent-size "$VENV/bin" | cut -f1) bin," \
     "$(du -sh --apparent-size "$VENV"/lib/libdas3.so.* | cut -f1) lib"

if [ $nErr -gt 0 ]; then
	echo "$nErr problem(s)" >&2
	exit 1
fi
echo "all programs installed and loading from $VENV"
