"""Zip a staged tree of programs into a wheel.

The wheel holds no Python.  Programs go under ``<name>.data/scripts`` and
the shared library under ``<name>.data/data/lib``, which pip installs to
``<prefix>/bin`` and ``<prefix>/lib``.  pip rewrites a script only if it
starts with ``#!python``; an ELF file is copied as is, keeping the mode
bits recorded here.

Standard library only, so it runs on whatever Python a manylinux image
or build host has, with nothing installed.  A build backend (setuptools,
hatchling) would add a dependency and a sdist, and an sdist of this package
would try to build das2C, OpenSSL, CDF and CSPICE on the user's machine.

Stage layout read::

    STAGE/bin/*          programs
    STAGE/lib/*          shared library
    STAGE/licenses/...   license texts, kept as laid out

The zip is reproducible: entries are sorted and dated SOURCE_DATE_EPOCH,
or 1980-01-01 if that is not set.
"""

import argparse
import base64
import hashlib
import os
import stat
import sys
import time
import zipfile

SUMMARY = ("das2C programs for das servers and stream pipelines: "
           "das_fetch, binners, format converters, CDF output and SPICE")

# Must parse as SPDX; PyPI rejects the upload otherwise.  Components and
# what they cover are in THIRD-PARTY.txt.  The rpm spec says the same, minus
# the libraries it takes from the system (OpenSSL, FFTW, expat).
LICENSE_EXPR = ("LGPL-2.1-only AND GPL-2.0-or-later AND Apache-2.0 AND MIT "
                "AND Unlicense AND LicenseRef-Public-Domain "
                "AND LicenseRef-NASA-CDF AND LicenseRef-NAIF-CSPICE")

CLASSIFIERS = [
	"Development Status :: 5 - Production/Stable",
	"Environment :: Console",
	"Intended Audience :: Science/Research",
	"Operating System :: POSIX :: Linux",
	"Programming Language :: C",
	"Topic :: Scientific/Engineering :: Astronomy",
	"Topic :: Scientific/Engineering :: Physics",
]

URLS = [
	("Source", "https://github.com/das-developers/das2C"),
	("Packaging", "https://github.com/das-developers/dasPackage"),
	("Changelog", "https://github.com/das-developers/das2C/blob/master/CHANGELOG.md"),
]


def _digest(data):
	"""RECORD's hash form: urlsafe base64 sha256 without padding (PEP 376)"""
	h = base64.urlsafe_b64encode(hashlib.sha256(data).digest())
	return "sha256=" + h.rstrip(b"=").decode("ascii")


def _metadata(name, version, desc, lic_files):
	"""Core metadata 2.4, which License-Expression and License-File need"""
	lines = [
		"Metadata-Version: 2.4",
		"Name: " + name,
		"Version: " + version,
		"Summary: " + SUMMARY,
		"Author: Chris Piker",
		"License-Expression: " + LICENSE_EXPR,
	]
	lines += ["License-File: " + f for f in lic_files]
	lines += ["Classifier: " + c for c in CLASSIFIERS]
	lines += ["Project-URL: %s, %s" % u for u in URLS]
	lines.append("Description-Content-Type: text/markdown")
	return "\n".join(lines) + "\n\n" + desc


def _walk(top):
	"""Relative paths of the regular files under top, sorted"""
	out = []
	for d, _, files in os.walk(top):
		for f in files:
			out.append(os.path.relpath(os.path.join(d, f), top))
	return sorted(out)


def main(argv):
	"""Build the wheel; returns a process exit code"""
	p = argparse.ArgumentParser(description=__doc__.split("\n")[0])
	p.add_argument("--name", required=True, help="project name, e.g. das3-tools")
	p.add_argument("--version", required=True)
	p.add_argument("--tag", required=True, help="e.g. py3-none-manylinux_2_28_x86_64")
	p.add_argument("--stage", required=True)
	p.add_argument("--description", required=True, help="markdown long description")
	p.add_argument("--out", required=True, help="directory for the wheel")
	a = p.parse_args(argv[1:])

	dist = a.name.replace("-", "_")
	data = "%s-%s.data" % (dist, a.version)
	info = "%s-%s.dist-info" % (dist, a.version)
	whl = os.path.join(a.out, "%s-%s-%s.whl" % (dist, a.version, a.tag))

	# (archive name, source path or None, bytes or None, mode)
	entries = []
	for sub, dest in (("bin", data + "/scripts"), ("lib", data + "/data/lib")):
		for rel in _walk(os.path.join(a.stage, sub)):
			entries.append((dest + "/" + rel, os.path.join(a.stage, sub, rel)))
	lic_files = _walk(os.path.join(a.stage, "licenses"))
	for rel in lic_files:
		entries.append((info + "/licenses/" + rel,
		                os.path.join(a.stage, "licenses", rel)))
	if not any(e[0].startswith(data + "/scripts/") for e in entries):
		sys.stderr.write("No programs in %s/bin\n" % a.stage)
		return 3

	with open(a.description, encoding="utf-8") as f:
		desc = f.read()
	wheel_txt = ("Wheel-Version: 1.0\nGenerator: dasPackage mkwheel.py\n"
	             "Root-Is-Purelib: false\nTag: %s\n" % a.tag)
	generated = [
		(info + "/METADATA", _metadata(a.name, a.version, desc, lic_files)),
		(info + "/WHEEL", wheel_txt),
	]

	epoch = int(os.environ.get("SOURCE_DATE_EPOCH", "315532800"))
	stamp = time.gmtime(max(epoch, 315532800))[:6]

	def add(zf, arcname, payload, mode):
		zi = zipfile.ZipInfo(arcname, stamp)
		zi.external_attr = (stat.S_IFREG | mode) << 16
		zi.compress_type = zipfile.ZIP_DEFLATED
		zf.writestr(zi, payload)

	record = []
	tmp = whl + ".part"
	with zipfile.ZipFile(tmp, "w") as zf:
		for arcname, src in sorted(entries):
			with open(src, "rb") as f:
				payload = f.read()
			# Executable bits as staged; everything else 644
			mode = 0o755 if os.stat(src).st_mode & 0o111 else 0o644
			add(zf, arcname, payload, mode)
			record.append("%s,%s,%d" % (arcname, _digest(payload), len(payload)))
		for arcname, text in generated:
			payload = text.encode("utf-8")
			add(zf, arcname, payload, 0o644)
			record.append("%s,%s,%d" % (arcname, _digest(payload), len(payload)))
		record.append(info + "/RECORD,,")
		add(zf, info + "/RECORD", ("\n".join(record) + "\n").encode("utf-8"), 0o644)
	os.replace(tmp, whl)

	print("%s  %.1f MB" % (whl, os.path.getsize(whl) / 1e6))
	return 0


if __name__ == "__main__":
	sys.exit(main(sys.argv))
