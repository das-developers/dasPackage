# Pip wheel of the das2C programs a dasFlex server runs
#
# Programs only: no Python module, no headers.  The wheel is tagged
# py3-none-<platform>, one per platform, and pip puts the programs in the
# environment's bin/ and das2C's shared library in its lib/.  das2C's own
# SHARED=yes build makes both; this recipe picks the programs, adds the
# static dependencies, checks the result and zips it.
#
# Run from this directory.  For a wheel that may go to PyPI, run inside a
# manylinux container and give the matching PLAT, see README.md.  A build
# on the host gives a linux_<arch> wheel, good for local trials only.
#
#   make -j8             download, build, check and write the wheel
#   make try             install the wheel in a scratch venv and spot check
#   make das2c_test      das2C's own test suite on its SHARED=yes build
#   make clean           remove the build tree, keep the downloads
#
# Variables, set on the command line:
#
#   PLAT       wheel platform tag, default linux_<arch>
#   WORK       build tree, default ../../tmp/pypi_das2C (git ignored)
#   DL         downloads, default $(WORK)/dl
#   DAS2C_SHA256  to build an unreleased das2C: put the tarball in $(DL)
#              and give its sha256 here, see README.md
#   DIST       where the wheel goes, default ../../dist (git ignored)
#   POST       repackage suffix with no das2C change, e.g. .post1

##############################################################################
# What goes in

PKG_NAME:=das3-tools
DAS2C_VER:=3.0.10
POST:=

# The programs.  Starts from dasFlex's DAS2C_BINS; the ones dasFlex does not
# copy today are on the last lines.  das_fetch leads the package description.
PROGS:=das_fetch \
 das1_ascii das1_bin_avg das2_ascii das2_bin_avg das2_bin_avgsec \
 das2_bin_peakavgsec das2_bin_ratesec das2_cache_rdr das2_from_das1 \
 das2_from_tagged_das1 das2_hapi das2_histo das2_psd das3_cdf das3_csv \
 das3_text das3_bin_avgsec das3_cache_rdr das3_from_das2 \
 das3_spice das2_from_cdf das3_from_cdf

# SPICE and CDF are das2C's defaults, said here for the record.  OpenSSL is
# built from source and linked statically: shared libssl names differ
# between distributions.  A bundled OpenSSL gets no distro updates, so an
# OpenSSL CVE means a .postN wheel; see README.md.  SHARED=yes: das2C builds
# libdas3.so.<ver> and links the programs to it, in build_dyn./.
DAS2C_OPTS:=SPICE=yes CDF=yes OPENSSL=source SHARED=yes

DAS2C_URL:=https://github.com/das-developers/das2C/releases/download/v$(DAS2C_VER)/das2C-$(DAS2C_VER).tar.gz
# Of the release file, as published in its .sha256 (tag v3.0.10 = 5044c8f)
DAS2C_SHA256?=2020ac1cecc4f55b55ed6656aefb7f888dd405e8244942294066cbadf7414e73

# Expat and FFTW are built here as static PIC archives and linked into the
# shared library, so the wheel needs nothing from the system beyond the
# manylinux list.  Same expat as das3py's wheels.
EXPAT_VER:=2.11.0
EXPAT_SHA256:=b3e3fcbb629e4d357a9cc0af5b146b85959bcf1cefe87e529d2c0a9234be737f
EXPAT_URL:=https://github.com/libexpat/libexpat/releases/download/R_$(subst .,_,$(EXPAT_VER))/expat-$(EXPAT_VER).tar.gz

# The sha256 is not published by fftw.org; it was computed 2026-12-06 from a
# download whose md5 matched fftw-3.3.11.tar.gz.md5sum on fftw.org.
FFTW_VER:=3.3.11
FFTW_SHA256:=5630c24cdeb33b131612f7eb4b1a9934234754f9f388ff8617458d0be6f239a1
FFTW_URL:=https://www.fftw.org/fftw-$(FFTW_VER).tar.gz

# Target: any x86_64 back to the AMD Phenom II (SSE3 + SSE4a, no SSSE3,
# SSE4.1 or AVX).  So no -march anywhere, the baseline x86-64 instruction
# set only.  FFTW picks among its SIMD codelets at run time by CPUID (and
# checks the OS saves the AVX registers), so building the AVX ones does not
# stop the library running on a Phenom II; it uses the SSE2 codelets there.
#
# FFTW's configure picks its own CFLAGS only when none are given, and those
# include -mtune=native: tuned for whichever CPU built it, so two builds of
# one recipe differ.  These are its choices minus that, and minus
# -malign-double (a no-op on x86_64, an ABI change on i386).
FFTW_CFLAGS:=-O3 -fomit-frame-pointer -fstrict-aliasing -fno-schedule-insns

ARCH:=$(shell uname -m)
ifeq ($(ARCH),x86_64)
FFTW_SIMD:=--enable-sse2 --enable-avx --enable-avx2
# Said outright: compilers differ in their default.  RHEL 9's gcc defaults to
# x86-64-v2 (SSSE3, SSE4.1/4.2, POPCNT), which a Phenom II can't run.  Set
# in CC so that every build below gets it: expat's and FFTW's configure,
# das2C, OpenSSL's Configure (it takes CC from the environment, and make
# exports command line variables to recipes).  CDF
# ignores CC and gets it through UCOPTIONS, its hook for user flags.
# FFTW's explicit -mavx on its AVX codelets wins over -march, as gcc's
# explicit ISA options always do.  das2C puts CFLAGS, so CC, on the shared
# library link too.  check_isa.sh verifies the result.
ARCH_CFLAGS:=-march=x86-64 -mtune=generic
CC:=gcc $(ARCH_CFLAGS)
ISA_CHECK:=yes
else
FFTW_SIMD:=
ARCH_CFLAGS:=
ISA_CHECK:=no
endif

##############################################################################
# Where things go

PLAT?=linux_$(ARCH)
WORK?=$(abspath ../../tmp/pypi_das2C)
DL?=$(WORK)/dl
DIST?=$(abspath ../../dist)
PYTHON?=python3

# The wheel's file name spells the project name with underscores (PEP 427)
DIST_NAME:=$(subst -,_,$(PKG_NAME))
WHL_VER:=$(DAS2C_VER)$(POST)
WHEEL:=$(DIST)/$(DIST_NAME)-$(WHL_VER)-py3-none-$(PLAT).whl

# das2C names the library with its full version, file name and soname,
# and makes no libdas3.so or libdas3.so.3 links: there is no ABI promise,
# a program runs on the libdas3 it was linked with.
LIBSO:=libdas3.so.$(DAS2C_VER)

SRC:=$(WORK)/das2C-$(DAS2C_VER)
DEPS:=$(WORK)/deps
STAGE:=$(WORK)/stage

# das2C's install goes here, the stage takes what the wheel ships from it.
# das2C computes the programs' run path from this layout (bin/ beside lib/,
# so $ORIGIN/../lib), the same shape as a venv, ~/.local and /usr/local.
INST:=$(WORK)/inst

# das2C's make adds a /<arch> to its build and deps directories when N_ARCH
# is set; the paths below assume it is not.
#
# How das2C's -lexpat -lfftw3 find the static archives in $(DEPS)/lib and
# not a system libexpat.so or libfftw3.so: an -L, which gcc searches before
# everything else.  Not LIBRARY_PATH, which gcc searches after its own
# lib64 directories on multilib systems such as RHEL, so an installed
# expat-devel or fftw-devel wins and the wheel needs those libraries from
# the system.  (A manylinux image without the -devel packages hides that.)
#
# LDFLAGS in the environment, not on das2C's command line.  das2C never sets
# it and puts it first on the library link.  CDF's makefile sets its own,
# which beats the environment but would lose to a command line value and
# with it the flags that make libcdf.so.  OpenSSL's Configure reads it too,
# harmless since it builds static libraries only.  check_elf.sh fails the
# build if the library ends up needing either one.
DAS2C_ENV:=env -u N_ARCH LDFLAGS=-L$(DEPS)/lib C_INCLUDE_PATH=$(DEPS)/include

# The compiler for das2C and, through it, OpenSSL and CDF.  See ARCH_CFLAGS.
DAS2C_CC:=CC='$(CC)' UCOPTIONS='$(ARCH_CFLAGS)'

STRIP?=strip

# Command line variables (PLAT=, WORK=, ...) would otherwise be handed to
# every sub-make: das2C's, CDF's inside it, expat's and FFTW's, where they
# override whatever those makefiles set under the same name.  das2C gets
# what it needs, $(DAS2C_OPTS), on its own command line.
MAKEOVERRIDES:=

.DEFAULT_GOAL:=all
.PHONY: all stage check try das2c_test clean distclean
.DELETE_ON_ERROR:

##############################################################################
# Downloads

$(DL) $(WORK) $(STAGE)/bin $(STAGE)/lib $(STAGE)/licenses:
	mkdir -p $@

# Fetched only when missing.  The check is a separate step so a tarball
# put in $(DL) by hand is checked too.
$(DL)/das2C-$(DAS2C_VER).tar.gz: | $(DL)
	curl -fL -o $@.part $(DAS2C_URL)
	mv $@.part $@

$(WORK)/das2C.ok: $(DL)/das2C-$(DAS2C_VER).tar.gz | $(WORK)
	echo "$(DAS2C_SHA256)  $<" | sha256sum -c -
	touch $@

$(DL)/expat-$(EXPAT_VER).tar.gz: | $(DL)
	curl -fL -o $@.part $(EXPAT_URL)
	echo "$(EXPAT_SHA256)  $@.part" | sha256sum -c -
	mv $@.part $@

$(DL)/fftw-$(FFTW_VER).tar.gz: | $(DL)
	curl -fL -o $@.part $(FFTW_URL)
	echo "$(FFTW_SHA256)  $@.part" | sha256sum -c -
	mv $@.part $@

##############################################################################
# Static dependencies, PIC since they go into a shared library

$(DEPS)/lib/libexpat.a: $(DL)/expat-$(EXPAT_VER).tar.gz | $(WORK)
	rm -rf $(WORK)/expat-$(EXPAT_VER)
	tar -xzf $< -C $(WORK)
	cd $(WORK)/expat-$(EXPAT_VER) && ./configure CC="$(CC)" --prefix=$(DEPS) \
	 --enable-static --disable-shared --with-pic --without-xmlwf \
	 --without-docbook --without-examples --without-tests
	$(MAKE) -C $(WORK)/expat-$(EXPAT_VER)
	$(MAKE) -C $(WORK)/expat-$(EXPAT_VER) install

# Double precision only, it is all das2C's dft.c calls
$(DEPS)/lib/libfftw3.a: $(DL)/fftw-$(FFTW_VER).tar.gz | $(WORK)
	rm -rf $(WORK)/fftw-$(FFTW_VER)
	tar -xzf $< -C $(WORK)
	cd $(WORK)/fftw-$(FFTW_VER) && ./configure CC="$(CC)" --prefix=$(DEPS) \
	 --enable-static --disable-shared --with-pic --disable-fortran $(FFTW_SIMD) \
	 CFLAGS="$(FFTW_CFLAGS)"
	$(MAKE) -C $(WORK)/fftw-$(FFTW_VER)
	$(MAKE) -C $(WORK)/fftw-$(FFTW_VER) install

##############################################################################
# das2C's SHARED=yes build, installed into $(INST).  Fresh from the tarball
# each time, so nothing built on another system (a host build left in a
# container's bind mount) gets in.  Install takes everything das2C builds:
# all its programs, the schemas, libdas3.so; the stage below picks.

$(WORK)/das2C.built: $(WORK)/das2C.ok $(DEPS)/lib/libexpat.a $(DEPS)/lib/libfftw3.a
	rm -rf $(SRC) $(INST)
	tar -xzf $(DL)/das2C-$(DAS2C_VER).tar.gz -C $(WORK)
	cd $(SRC) && $(DAS2C_ENV) $(MAKE) $(DAS2C_OPTS) $(DAS2C_CC)
	cd $(SRC) && $(DAS2C_ENV) $(MAKE) $(DAS2C_OPTS) $(DAS2C_CC) PREFIX=$(INST) install
	touch $@

# Includes das2C's test_shared: no dependency names exported from the
# library, programs carry DT_RUNPATH.
das2c_test: $(WORK)/das2C.built
	cd $(SRC) && $(DAS2C_ENV) $(MAKE) $(DAS2C_OPTS) $(DAS2C_CC) test

##############################################################################
# The stage: the programs in PROGS and the library, stripped.  Stripping
# keeps DT_RUNPATH and the soname, it only drops symbol tables and debug
# info.

$(STAGE)/lib/$(LIBSO): $(WORK)/das2C.built | $(STAGE)/lib
	cp $(INST)/lib/$(LIBSO) $@
	$(STRIP) --strip-unneeded $@

$(STAGE)/bin/%: $(WORK)/das2C.built | $(STAGE)/bin
	@if [ ! -f $(INST)/bin/$* ]; then \
	 echo "das2C $(DAS2C_VER) with $(DAS2C_OPTS) installed no $*" >&2; exit 3; fi
	cp $(INST)/bin/$* $@
	$(STRIP) $@

##############################################################################
# License texts, taken from the sources that were built.  THIRD-PARTY.txt
# says which applies to what.  CSPICE has no license file, its terms are
# NAIF's rules page, named in THIRD-PARTY.txt.

LIC_FILES:=LICENSE THIRD-PARTY.txt LICENSES/tomlc17.txt LICENSES/json.txt \
 LICENSES/utf8.txt LICENSES/cdf.txt LICENSES/openssl.txt LICENSES/expat.txt \
 LICENSES/fftw3.txt

$(STAGE)/licenses/LICENSES/%.txt: $(WORK)/das2C.built
	@mkdir -p $(dir $@)
	cp $(SRC)/LICENSES/$*.txt $@

$(STAGE)/licenses/LICENSE: $(WORK)/das2C.built | $(STAGE)/licenses
	cp $(SRC)/LICENSE $@

$(STAGE)/licenses/THIRD-PARTY.txt: THIRD-PARTY.txt | $(STAGE)/licenses
	cp $< $@

# das2C's OPENSSL=source build keeps the license beside the libraries
$(STAGE)/licenses/LICENSES/openssl.txt: $(WORK)/das2C.built
	@mkdir -p $(dir $@)
	cp $(SRC)/deps./openssl/LICENSE.txt $@

$(STAGE)/licenses/LICENSES/expat.txt: $(DEPS)/lib/libexpat.a
	@mkdir -p $(dir $@)
	cp $(WORK)/expat-$(EXPAT_VER)/COPYING $@

$(STAGE)/licenses/LICENSES/fftw3.txt: $(DEPS)/lib/libfftw3.a
	@mkdir -p $(dir $@)
	cp $(WORK)/fftw-$(FFTW_VER)/COPYING $@

##############################################################################
# Staging, checks and the wheel

STAGED:=$(STAGE)/lib/$(LIBSO) $(PROGS:%=$(STAGE)/bin/%) \
 $(LIC_FILES:%=$(STAGE)/licenses/%)

# A program struck from PROGS must not linger in the stage from an earlier
# run.  Recipe-time expansion, so the wildcard sees the stage as built.
EXTRA_PROGS=$(filter-out $(PROGS),$(notdir $(wildcard $(STAGE)/bin/*)))

stage: $(STAGED)
	@if [ -n "$(EXTRA_PROGS)" ]; then \
	 echo "Not in PROGS, removed from the stage: $(EXTRA_PROGS)"; \
	 cd $(STAGE)/bin && rm -f $(EXTRA_PROGS); fi

# check_isa.sh gets das2C's library objects in place of libdas3.so: the
# OpenSSL and FFTW in the library have AVX code they run only after asking
# the CPU, which the scan can't tell apart.  lib_members lists them, as
# paths relative to the source tree.
check: stage
	./check_elf.sh $(PLAT) $(STAGE) $(LIBSO)
ifeq ($(ISA_CHECK),yes)
	cd $(SRC) && $(CURDIR)/check_isa.sh $(STAGE)/bin/* $$(cat build_dyn./lib_members)
endif

all: $(WHEEL)

$(WHEEL): check mkwheel.py DESCRIPTION.md
	@mkdir -p $(DIST)
	$(PYTHON) -I mkwheel.py --name $(PKG_NAME) --version $(WHL_VER) \
	 --tag py3-none-$(PLAT) --stage $(STAGE) --description DESCRIPTION.md \
	 --out $(DIST)

# Install into a scratch venv the way a server would, then check that every
# program resolves its libraries inside the venv or the system's base set,
# and push an example stream through one.
try: $(WHEEL)
	rm -rf $(WORK)/venv
	$(PYTHON) -m venv $(WORK)/venv
	$(WORK)/venv/bin/pip install --no-index --no-deps -q $(WHEEL)
	./try_venv.sh $(WORK)/venv "$(PROGS)" $(SRC)

clean:
	rm -rf $(WORK)/das2C-* $(WORK)/expat-* $(WORK)/fftw-* $(DEPS) $(STAGE) \
	 $(INST) $(WORK)/venv $(WORK)/*.ok $(WORK)/*.built

distclean: clean
	rm -rf $(WORK)
