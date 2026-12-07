#!/bin/bash
# Fails if compiled code uses instructions beyond the baseline x86-64 set
# (x86-64-v1: SSE2, CMOV, CX8, FXSR, MMX).  The rule is: if Fedora x86_64
# runs on a machine, so does the wheel.  Fedora 42 builds everything with
# -march=x86-64 -mtune=generic (redhat-rpm-config's macros; only RHEL adds
# -v2 or -v3), so that is the bar, not a particular CPU.  An AMD Phenom II
# (SSE3, SSE4a, no SSSE3/SSE4.1/AVX) clears it with room to spare; early
# Athlon 64 and Pentium 4 parts without SSE3, CMPXCHG16B or 64-bit
# LAHF/SAHF are why those are flagged too.  Run by 'make check' on x86_64.
#
#   check_isa.sh FILE ...
#
# Give it the programs and das2C's library objects, not libdas3.so:
# the OpenSSL and FFTW inside it carry AVX code on purpose and pick it only
# after asking the CPU (CPUID), which a scan can't tell from careless code.
#
# Why this exists: a compiler's default -march is not baseline everywhere.
# RHEL 9's gcc defaults to x86-64-v2, which allows SSSE3, SSE4.1, SSE4.2
# and POPCNT, so a build that forgets -march=x86-64 there makes programs a
# Phenom II can't run, and nothing else in the build would notice.
#
# Not flagged: tzcnt.  gcc emits 'rep bsf' for count-trailing-zeros, which
# objdump prints as tzcnt but which older CPUs execute as plain bsf, with
# the same result for the non-zero inputs __builtin_ctz allows.

set -u -o pipefail

if [ $# -eq 0 ]; then
	echo "usage: $0 FILE ..." >&2
	exit 2
fi

# Everything x86-64-v2 adds (SSE3, SSSE3, SSE4.1, SSE4.2, POPCNT,
# CMPXCHG16B, LAHF/SAHF), AMD's SSE4a, LZCNT, BMI1/2, MOVBE, and every
# VEX/EVEX (AVX and later) mnemonic, which all start with v.  SSE2's
# pextrw, pinsrw and pmovmskb are allowed and the patterns miss them.
NEWER='fisttp[a-z]*|addsubp[sd]|hadd[ps][sd]|hsubp[sd]|lddqu|movddup|movs[hl]dup|monitor|mwait'
NEWER+='|cmpxchg16b|lahf|sahf|extrq|insertq|movnts[sd]'
NEWER+='|pshufb|phadd[wd]|phaddsw|phsub[wd]|phsubsw|pmaddubsw|pmulhrsw|psign[bwd]|pabs[bwd]|palignr'
NEWER+='|pblendw|blendv?p[sd]|pblendvb|dpp[sd]|insertps|extractps|pextr[bdq]|pinsr[bdq]'
NEWER+='|pmax(sb|sd|ud|uw)|pmin(sb|sd|ud|uw)|pmov[sz]x[a-z]*|pmuldq|pmulld|ptest'
NEWER+='|round[ps][sd]|packusdw|pcmpeqq|mpsadbw|phminposuw|movntdqa'
NEWER+='|pcmpgtq|pcmp[ei]str[im]|crc32[a-z]*|popcnt|lzcnt'
NEWER+='|andn|bextr|blsi|blsmsk|blsr|bzhi|shlx|shrx|sarx|rorx|pdep|pext|mulx|movbe'
NEWER+='|v[a-z0-9]+'

# The mnemonic of each instruction line.  objdump prints prefixes as their
# own words ("lock cmpxchg16b", "rep stos", "notrack jmp"), so skip those
# to reach the instruction they modify.
MNEMONIC='NF >= 2 {
	n = split($2, a, " ")
	for (i = 1; i <= n; i++)
		if (a[i] !~ /^(lock|rep|repz|repe|repnz|repne|data16|addr32|cs|ds|es|ss|fs|gs|notrack|bnd|xacquire|xrelease|rex(\.[A-Z]+)?)$/) {
			print a[i]; break
		}
}'

nBad=0
for f in "$@"; do
	hits=$(objdump -d --no-show-raw-insn "$f" 2>/dev/null \
		| awk -F'\t' "$MNEMONIC" \
		| grep -xE "($NEWER)" | sort | uniq -c | sort -rn | head -5 \
		| awk '{printf "%s(%s) ", $2, $1}')
	if [ -n "$hits" ]; then
		echo "FAIL: ${f##*/} uses instructions newer than x86-64: $hits" >&2
		nBad=$((nBad + 1))
	fi
done

if [ $nBad -gt 0 ]; then
	echo "$nBad file(s) would not run on a baseline x86_64 CPU" >&2
	exit 1
fi
echo "checked $# files: baseline x86-64 instructions only"
