#!/bin/zsh
# Runs the in-app self-test against a fresh store in /tmp. Exit code 0 when every check passed.
# Set AGES_ROM_PATH and/or SEASONS_ROM_PATH to your own ROMs (.gbc, .zip or .7z) to check them too;
# they are read in place. With APP_SELFTEST_BUILD=1 as well, each game is built and played headless.
set -u
rm -rf ~/Library/Saved\ Application\ State/com.mathieuares.zoraclelauncherplus.savedState
store=/tmp/zOracleLauncherPlus-self.store
rm -f $store $store-shm $store-wal ${store:r}.log
rm -rf ${store:r}-data ${store:r}-data-build
APP_STORE=$store ~/Applications/zOracleLauncherPlus.app/Contents/MacOS/zOracleLauncherPlus --selftest
