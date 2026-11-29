#!/bin/zsh
# The wallet core (AndroidStudioProjects/DarkProof-wallet-core) built for the iPhone app: a static library for real
# iPhones (aarch64-apple-ios) and one for the simulator on an Apple Silicon Mac (aarch64-apple-ios-sim), release,
# WITHOUT the test route (no local-test feature, checked in each library) and without JNI, packed with the C header
# and its module map into ios/Vendor/DarkProofWallet.xcframework. Not committed (.gitignore): run this once, and again
# whenever the core changes.
#
#   ios/Vendor/build-wallet.sh
#
# Offline: cargo runs only inside the trial's closed box (box-off-core: no internet, home folder off limits), with the
# trial's own Rust 1.99.1 and its phone targets, exactly as the core's tools/test-phones.sh builds. Downloads nothing.
#
# How the app uses it (project.pbxproj): the app's Swift finds the module CDarkProofWallet through SWIFT_INCLUDE_PATHS
# and the library through LIBRARY_SEARCH_PATHS, both pointing into this xcframework's slice for the SDK being built.
# The module map names what to link (the library and the system frameworks it needs), so the linker gets them only
# when Swift imports the module: a build without this xcframework still compiles, and simply has no wallet
# (`#if canImport(CDarkProofWallet)`).
set -e
setopt pipefail
ROOT=${0:A:h:h:h:h}   # the folder that holds this app, the wallet core and the audit folder side by side
CORE=$ROOT/DarkProof-wallet-core
TRIAL=$ROOT/DarkProof-audit/payments-trial
BOX=$TRIAL/box-off-core
VENDOR=${0:A:h}
OUT=$VENDOR/DarkProofWallet.xcframework
STAGE=$CORE/target/ios-app/xcframework   # inside the core: the box may write there
LOG=$CORE/target/ios-app/build-wallet.log
export RUSTUP_HOME=$TRIAL/rustup PATH=$TRIAL/cargo-home/bin:$PATH
export IPHONEOS_DEPLOYMENT_TARGET=26.0     # the app's own (project.pbxproj)
cd $CORE

# The Swift layer in the app is a copy of the core's: it must still be the same, or the app speaks an older door.
COPY=$VENDOR/../Blackout/WalletCore.swift
if ! diff -q <(sed -n '/^\/\/ ---- copied unchanged from/,/^\/\/ ---- end of the copy/p' $COPY | sed '1d;$d') $CORE/swift/Sources/WalletCore.swift > /dev/null; then
  print "ios/Blackout/WalletCore.swift is not the core's swift/Sources/WalletCore.swift any more: copy it again between its two marker lines"
  exit 1
fi

tools/check-pins.sh
mkdir -p $CORE/target/ios-app
: > $LOG
check() { [[ "$(strings $1 | grep -c 'the test route reaches this Mac only')" == 0 ]] || { print "$1 has the test route: stopping"; exit 1 } }

LINKS=""
for T in aarch64-apple-ios aarch64-apple-ios-sim; do
  print "== $T (offline, in the box)"
  # Only the static library, no features: no test route, no JNI. `--print native-static-libs` says what it needs.
  $BOX cargo rustc --offline --release --lib --crate-type staticlib --target $T --target-dir target/ios-app \
    -- --print native-static-libs >> $LOG 2>&1 || { tail -30 $LOG; exit 1 }
  LIB=target/ios-app/$T/release/libdarkproof_wallet.a
  check $LIB
  mkdir -p $STAGE/$T; cp $LIB $STAGE/$T/
  NEEDS=$(sed -n 's/.*native-static-libs: //p' $LOG | tail -1)
  [[ -n "$NEEDS" ]] || { print "rustc did not say what the library needs"; exit 1 }
  [[ -z "$LINKS" || "$LINKS" == "$NEEDS" ]] || { print "the two builds need different libraries: $LINKS / $NEEDS"; exit 1 }
  LINKS=$NEEDS
  ls -la $STAGE/$T/libdarkproof_wallet.a | awk '{print $5" bytes, no test route"}'
done

# The header as the core has it; the module map as the core's, plus what to link (see above).
H=$STAGE/Headers
rm -rf $H; mkdir -p $H
cp $CORE/swift/CDarkProofWallet/darkproof_wallet.h $H/
{
  print "// The core's module map (swift/CDarkProofWallet/module.modulemap), with what to link: the library itself and what"
  print "// rustc says it needs (native-static-libs: $LINKS). Written by ios/Vendor/build-wallet.sh."
  print "module CDarkProofWallet {"
  print "    header \"darkproof_wallet.h\""
  print "    export *"
  print "    link \"darkproof_wallet\""
  for w in ${=LINKS}; do
    case $w in
      -framework) next=framework ;;
      -l*) [[ "$w" == -lSystem || "$w" == -lc || "$w" == -lm ]] || print "    link \"${w#-l}\"" ;;
      *) [[ "$next" == framework ]] && print "    link framework \"$w\""; next="" ;;
    esac
  done
  print "}"
} > $H/module.modulemap

rm -rf $OUT
xcodebuild -create-xcframework \
  -library $STAGE/aarch64-apple-ios/libdarkproof_wallet.a -headers $H \
  -library $STAGE/aarch64-apple-ios-sim/libdarkproof_wallet.a -headers $H \
  -output $OUT > /dev/null
for s in ios-arm64 ios-arm64-simulator; do
  [[ -f $OUT/$s/libdarkproof_wallet.a && -f $OUT/$s/Headers/module.modulemap ]] || { print "the xcframework has no $s slice"; exit 1 }
  check $OUT/$s/libdarkproof_wallet.a
done
print "== $OUT"
cat $H/module.modulemap
shasum -a 256 $OUT/*/libdarkproof_wallet.a
