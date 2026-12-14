#!/bin/bash
set -euo pipefail

staging=false
if [[ ${1:-} == --prepare-staging ]]; then
    staging=true
    shift
fi
if [[ $# != 2 || ! -f "$1/Package.swift" ]]; then
    echo "Usage: $0 <reepay-ios checkout> <candidate ReepayCheckoutSheet.xcframework>" >&2
    echo "       $0 --prepare-staging <reepay-ios checkout> <SDK source checkout>" >&2
    exit 2
fi
package_dir=$(cd "$1" && pwd)
demo_dir=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
configuration=Release
scheme=ReepayCheckoutExample
if [[ "$staging" == true ]]; then
    [[ -x "$2/build.sh" && -d "$2/ReepayCheckoutSheet.xcodeproj" ]] || exit 2
    mkdir "$work/sdk"
    git -C "$2" archive HEAD | tar -xf - -C "$work/sdk"
    CODE_SIGNING_ALLOWED=NO "$work/sdk/build.sh" ReleaseStaging
    candidate="$work/sdk/build/ReepayCheckoutSheet.xcframework"
    configuration=ReleaseStaging
    scheme=ReepayCheckoutExample-STAGING
else
    candidate=$(cd "$2" && pwd)
fi
test -f "$candidate/Info.plist"

# Keep the release pin in the merchant example while compiling its sources against the candidate.
mkdir -p "$work/reepay-ios/ReepayCheckoutSheet"
cp "$package_dir/Package.swift" "$work/reepay-ios/"
staged_candidate="$work/reepay-ios/ReepayCheckoutSheet/ReepayCheckoutSheet.xcframework"
ditto "$candidate" "$staged_candidate"
ditto "$demo_dir/ReepayCheckoutExample" "$work/demo"
project="$work/demo/ReepayCheckoutExample.xcodeproj"
plutil -convert xml1 "$project/project.pbxproj"
python3 - "$project/project.pbxproj" "$staging" <<'PY'
import plistlib
import sys
from pathlib import Path

path = Path(sys.argv[1])
project = plistlib.loads(path.read_bytes())
packages = [
    obj for obj in project["objects"].values()
    if obj.get("repositoryURL") == "https://github.com/reepay/reepay-ios.git"
]
if len(packages) != 1:
    sys.exit("Expected one official Reepay package reference in the demo")
packages[0].clear()
packages[0].update(isa="XCLocalSwiftPackageReference", relativePath="../reepay-ios")
if sys.argv[2] == "true":
    for obj in project["objects"].values():
        if obj["isa"] == "XCBuildConfiguration":
            settings = obj["buildSettings"]
            conditions = settings.get("SWIFT_ACTIVE_COMPILATION_CONDITIONS", "$(inherited)")
            settings["SWIFT_ACTIVE_COMPILATION_CONDITIONS"] = conditions + " CHECKOUT_STAGING"
path.write_bytes(plistlib.dumps(project))
PY
for platform in "iOS" "iOS Simulator"; do
    xcodebuild -project "$project" -scheme "$scheme" -configuration "$configuration" \
        -destination "generic/platform=$platform" -derivedDataPath "$work/derived" \
        CODE_SIGNING_ALLOWED=NO build
done

python3 - "$staged_candidate" "$work/derived/Build/Products" "$configuration" <<'PYTHON'
import plistlib
import re
import subprocess
import sys
from pathlib import Path

def binary_uuids(binary):
    output = subprocess.check_output(["xcrun", "dwarfdump", "--uuid", str(binary)], text=True)
    uuids = set(re.findall(r"^UUID: ([-0-9a-fA-F]+) \(([^)]+)\)", output, re.MULTILINE))
    if not uuids:
        sys.exit(f"No Mach-O UUIDs found in {binary}")
    return uuids

candidate, products = map(Path, sys.argv[1:3])
libraries = plistlib.loads((candidate / "Info.plist").read_bytes())["AvailableLibraries"]
for product, variant in [("iphoneos", None), ("iphonesimulator", "simulator")]:
    matches = [lib for lib in libraries if lib["SupportedPlatform"] == "ios"
               and lib.get("SupportedPlatformVariant") == variant]
    if len(matches) != 1:
        sys.exit(f"Expected one {product} library in the candidate")
    lib = matches[0]
    source = candidate / lib["LibraryIdentifier"] / lib["LibraryPath"] / "ReepayCheckoutSheet"
    embedded = products / f"{sys.argv[3]}-{product}/ReepayCheckoutExample.app/Frameworks/ReepayCheckoutSheet.framework/ReepayCheckoutSheet"
    if not binary_uuids(embedded).issubset(binary_uuids(source)):
        sys.exit(f"The demo embedded a different {product} binary")
    print(f"Verified the demo embeds the candidate for {product}")
PYTHON

if [[ "$staging" == true ]]; then
    trap - EXIT
    echo "Staging project: $project"
    echo "Remove the temporary staging directory after testing: $work"
fi
