# das2C programs wheel for PyPI

Builds a pip wheel of the das2C command line programs a dasFlex server runs,
so a server is set up as: make a venv, `pip install`, connect Apache.  The
package name is set by `PKG_NAME` in the Makefile.  `DESCRIPTION.md` is the
PyPI page.

Programs only: no Python module, no headers, no sdist.  An sdist would have
pip build das2C, OpenSSL, CDF and CSPICE on the user's machine.

## Layout of the wheel

```
das3_tools-3.0.10.data/scripts/das_fetch ...    -> <prefix>/bin/
das3_tools-3.0.10.data/data/lib/libdas3.so.3.0.10      -> <prefix>/lib/
das3_tools-3.0.10.dist-info/licenses/...
```

Programs and library come from das2C's own `make SHARED=yes` build (new in
3.0.10), installed into a scratch prefix, from which the recipe takes the
programs in `PROGS` and the library.  das2C links each program with
DT_RUNPATH `$ORIGIN/../lib`, so it finds the library from a venv,
`pip install --user` (`~/.local`) or `/usr/local` alike.  `libdas3.so` has
OpenSSL, Expat and FFTW linked in statically and exports only the `DAS_API`
names.  CDF goes into the three CDF programs, and CSPICE into `das3_spice`,
statically, since nothing else calls them.

What the recipe adds: static PIC builds of Expat and FFTW (found through
an `-L` in `LDFLAGS`, so das2C's `-lexpat -lfftw3` pick them up), the compiler
flags for the CPU target, the program list, stripping, the checks and the
zip.

The library's file name and soname carry the full das2C version, and das2C
makes no `libdas3.so` or `libdas3.so.3` links: there is no ABI promise, so
nothing outside this package should link it.  If das3py ever ships a shared
libdas3 into `<prefix>/lib` too, the two wheels would install the same file;
it doesn't today.

Wheels are tagged `py3-none-<platform>`: one per platform, not one per
Python.

## Building

For PyPI, in a manylinux container (podman, or `ENGINE=docker`):

```bash
cd pypi/das2C
./manylinux.sh               # build, check, then install in a venv and try
```

The wheel lands in `dist/` at the top of this repository.  The build tree is
`tmp/pypi_das2C.manylinux_2_28_x86_64`.

With a home directory on NFS, rootless podman fails to pull the image
(`lsetxattr ... operation not supported`): its image store defaults to
`~/.local/share/containers`, and overlay layers need extended attributes,
which NFS (v3 at least) lacks.  Put the store on local disk in
`~/.config/containers/storage.conf`:

```
[storage]
driver = "overlay"
graphroot = "/var/tmp/<user>/containers/storage"
```

Run `podman system reset -f` before the change to clear the half-pulled
store.  The build tree can stay on NFS; only the image layers need the
attributes.

On the host, for trials only (the wheel is tagged `linux_x86_64`, which
PyPI refuses, and it needs the host's glibc):

```bash
make -j8
make try
make das2c_test       # das2C's own tests, SHARED=yes, incl. test_shared
```

Host needs: gcc, make, perl with IPC::Cmd and Time::Piece (OpenSSL's
Configure), zlib-devel, ncompress (uncompress, for CSPICE), curl, binutils,
python3.

The das2C release tarball is checked against `DAS2C_SHA256` in the Makefile,
copied from the `.sha256` published with the release.  To build an
unreleased das2C, put a tarball in the download directory first and give its
checksum; `make` then skips the download:

```bash
D=$PWD/../../tmp/pypi_das2C/dl; mkdir -p $D
git -C ../../../das2C archive --format=tar.gz --prefix=das2C-3.0.10/ -o $D/das2C-3.0.10.tar.gz HEAD
make -j8 DAS2C_SHA256=$(sha256sum < $D/das2C-3.0.10.tar.gz | cut -d' ' -f1)
```

## What the checks cover

`make check` (part of `make`) runs `check_isa.sh`, see Target CPU, and
`check_elf.sh` on the staged files:
- Every needed library is on the manylinux list or is `libdas3.so.<ver>`.
- No glibc symbol version is newer than the platform tag allows.
- Each program finds the library through DT_RUNPATH `$ORIGIN/../lib` and
  has no DT_RPATH.
- The library exports no OpenSSL, FFTW or Expat names.

das2C's `make SHARED=yes test` checks the last two as well; the recipe
keeps them because it checks the stripped files it ships.

This stands in for auditwheel.  auditwheel resolves `$ORIGIN/../lib` inside
the unpacked wheel, where the library isn't, and `auditwheel repair` would
move it to `<name>.libs/`, where the installed programs won't look.
`auditwheel show` is still worth reading as a second opinion.

`make try` installs the wheel in a fresh venv. It checks with `ldd` that
every program loads `libdas3.so` from the venv. It then runs each
program's `-h` and runs example streams through `das2_bin_avg`, `das2_psd`
(FFTW) and `das3_cdf` (CDF).  For a real acceptance test, also install the
wheel on a machine with no das2C at all.

## Release checklist

1. Set `DAS2C_VER` and clear `POST`.  Check `PROGS` against dasFlex's list.
2. `./manylinux.sh`, read the output of the check and try steps.
3. `twine check dist/*.whl`, then upload.

Repackaging the same das2C, for instance after an OpenSSL, Expat or FFTW
fix, is `POST=.post1` and so on.  **The bundled OpenSSL gets no distro
security updates**: an OpenSSL CVE that reaches the TLS client means a new
`.postN` wheel.  das2C pins the OpenSSL version in `buildfiles/Linux.mak`.
Expat and FFTW are pinned in this Makefile.

## Target CPU

The rule: if Fedora x86_64 runs on a machine, so does the wheel.  Fedora 42
builds every package with `-march=x86-64 -mtune=generic`, the baseline
instruction set (x86-64-v1); its redhat-rpm-config adds `-v2` or `-v3` only
for RHEL 9 and 10.  An AMD Phenom II (SSE3 and SSE4a; no SSSE3, SSE4.1 or
AVX) clears that bar easily.

Every compile gets the same `-march=x86-64 -mtune=generic`, set in `CC`.  A
compiler's default isn't baseline everywhere: RHEL 9's gcc defaults to
x86-64-v2, and a build that trusts the default dies with SIGILL on old
machines.  The first host build of this recipe would have: check_isa.sh
found SSE4.1 `roundsd` in das2C's time code and SSSE3 in libcdf.  FFTW and
OpenSSL still carry AVX code, chosen at run time after checking the CPU.

The user-facing statement of this, and of the glibc, pip and zlib
requirements, is the Requirements section of `DESCRIPTION.md`, the PyPI
page.  Keep the two in step.

`check_isa.sh` (part of `make check`) disassembles the programs and das2C's
library objects and fails on any instruction newer than baseline x86-64.

## Platforms

Linux x86_64 only.  NAIF publishes no prebuilt CSPICE for Linux aarch64,
and das3_spice is required, so there is no aarch64 wheel (the same choice
as the rpm, see `../../rpm/das2C/README.md`).  macOS and Windows wheels
would need their own link steps; not done yet.
