# Das Package

This is a utility repository containing downstream packaging recipies for das libraries 
and related dependencies. Language dependend packaging such as [dub](https://code.dlang.org/) 
for D or [wheels](https://packaging.python.org/en/latest/specifications/binary-distribution-format/) 
for Python bindings are outside the scope of this repository, they live with the bindings.
The one exception is the PyPI wheel of the das2C programs, which carries no Python at all;
see below.

## PyPI Package
A wheel of the das2C command line programs, the ones a dasFlex server runs, so that
`pip install` into a venv sets up a server.  See pypi/das2C/README.md.

## Anaconda Packages
Example command lines.  First activate your version of anaconda or miniconda.
For example
```batchfile
rem Windows
cd %userprofile%\miniconda\condabin\activate 
```
```bash
# Linux, MacOS
eval "$(${HOME}/miniconda/bin/conda shell.bash hook)"
```

Then:
```bash
cd conda
conda install conda-build
conda install conda-verify
conda install anaconda-client

conda build pthreads4w          # Windows only
anaconda upload -u dasdevelopers PACKAGE_FILE_FROM_OUTPUT #Windows only

conda build -c dasdevelopers das2c
anaconda upload -u dasdevelopers PACKAGE_FILE_FROM_OUTPUT

conda build -c dasdevelopers das2py
anaconda upload -u dasdevelopers PACKAGE_FILE_FROM_OUTPUT
```

## DEB Packages
At placeholder stage, nothing here yet

## RPM Packages
das2C spec builds and passes its test suite on Rocky 9, see rpm/das2C/README.md



