# das2C programs

Command line programs from [das2C](https://github.com/das-developers/das2C)
for finding, reading, reducing and converting space physics data in das
streams.  They are compiled C programs, not Python: `pip install` puts them
in the environment's `bin/`, ready for the shell, scripts, and das servers
such as dasFlex.

## das_fetch

Get data by name instead of by URL.  The das federated catalog is a tree
of small JSON nodes describing data sources across many servers.
`das_fetch` follows a path through it, builds the query, and writes the
server's reply to standard output:

```bash
das_fetch node uiowa                           # look around the catalog
das_fetch node uiowa/cassini/rpws/survey       # what this source offers
das_fetch data uiowa/cassini/rpws/survey | das3_csv > example.csv
das_fetch data uiowa/cassini/rpws/survey time=2017-09-14,2017-09-14T01 > out.d2s
das3_cdf < out.d2s > out.cdf
```

`das_fetch -h` and `das_fetch data -h` explain paths and query keys.
Credentials for servers that ask for a login are kept in `~/.das`, or in
`$DAS_USERDIR` when that is set.

## The other programs

Most read a stream on standard input and write one on standard output,
so they chain with pipes.  Run any of them with `-h` for its manual.

| Program | |
|---|---|
| `das3_csv`, `das3_text`, `das2_ascii`, `das1_ascii` | streams to delimited or readable text |
| `das3_cdf` | das2 or das3 streams to a CDF file |
| `das3_from_cdf`, `das2_from_cdf` | time series from CDF files as das3 or das2 streams |
| `das3_from_das2`, `das2_from_das1`, `das2_from_tagged_das1` | upconvert older stream versions |
| `das3_bin_avgsec`, `das2_bin_avgsec`, `das2_bin_avg`, `das1_bin_avg` | reduce data by averaging into bins |
| `das2_bin_peakavgsec` | peaks and averages in each time bin |
| `das2_bin_ratesec` | packet or byte rates over time |
| `das2_psd` | time series to power spectral density |
| `das2_histo` | histograms of das2 streams |
| `das2_hapi` | das2 streams to HAPI (Heliophysics API) output |
| `das3_spice` | add SPICE locations and rotate vectors between frames |
| `das3_cache_rdr`, `das2_cache_rdr` | read a time range from a cache of pre-computed stream files |

## Requirements

These are compiled programs, so the machine matters, not the Python:

- **CPU: any x86_64.**  Built for the baseline x86-64 instruction set
  (x86-64-v1), the same target Fedora builds its x86_64 packages for, so if
  Fedora runs on a machine these programs do too.  No SSE3, SSSE3, SSE4 or
  AVX is required.  FFTW and OpenSSL check the CPU at run time and use AVX
  and AVX2 where present.
- **OS: Linux with glibc 2.28 or newer** (the wheel is tagged
  `manylinux_2_28`): RHEL, Rocky and AlmaLinux 8 and later, Debian 10 and
  later, Ubuntu 20.04 and later, current Fedora.  Not musl distributions
  such as Alpine.
- **pip 20.3 or newer**, the first to recognize `manylinux_2_28` wheels.
  Older pips report that no matching distribution was found.
- **zlib** (`libz.so.1`) from the system, which every distribution
  installs.  OpenSSL, FFTW and Expat are built in, so the system's copies
  are neither needed nor used.
- No ARM (aarch64) wheels: NAIF publishes no prebuilt CSPICE for Linux on
  ARM, and `das3_spice` needs it.  No macOS or Windows wheels yet; das2C builds for
  those are on the [das2C releases](https://github.com/das-developers/das2C/releases)
  page.

## Notes

- FFTW is under the GPL, so these programs are distributed under the GPL's
  terms; das2C itself is LGPL 2.1.  The installed package's
  `dist-info/licenses` has every license text and a THIRD-PARTY.txt saying
  which applies where.
- If das2C is also installed from a distribution package, the system has two
  copies of each program; name this environment's `bin/` explicitly rather
  than relying on `PATH` order.
- The package version is the das2C version.  A `.postN` release repackages
  the same das2C, usually for an OpenSSL update.
