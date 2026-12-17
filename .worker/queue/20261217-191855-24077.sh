
sw_vers -productVersion; uname -m
~/venv/bin/python tools/macho_to_bundle.py "work/sa/Flash Player.app/Contents/MacOS/Flash Player" work/core.bundle
codesign --force -s - work/core.bundle
clang -o work/loadtest tests/loadtest.c && work/loadtest "$PWD/work/core.bundle"

