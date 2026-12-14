#!/bin/bash
set -euo pipefail

if [[ $# != 2 || ! -f "$1/Package.swift" || ! -f "$2/Info.plist" ]]; then
    echo "Usage: $0 <reepay-ios checkout> <candidate ReepayCheckoutSheet.xcframework>" >&2
    exit 2
fi
package_dir=$(cd "$1" && pwd)
candidate=$(cd "$2" && pwd)
demo_dir=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# Keep the release pin in the merchant example while compiling its sources against the candidate.
mkdir -p "$work/reepay-ios/ReepayCheckoutSheet"
cp "$package_dir/Package.swift" "$work/reepay-ios/"
staged_candidate="$work/reepay-ios/ReepayCheckoutSheet/ReepayCheckoutSheet.xcframework"
ditto "$candidate" "$staged_candidate"
ditto "$demo_dir/ReepayCheckoutExample" "$work/demo"
project="$work/demo/ReepayCheckoutExample.xcodeproj"
plutil -convert xml1 "$project/project.pbxproj"
python3 - "$project/project.pbxproj" <<'PY'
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
path.write_bytes(plistlib.dumps(project))
PY
for platform in "iOS" "iOS Simulator"; do
    xcodebuild -project "$project" -scheme ReepayCheckoutExample -configuration Release \
        -destination "generic/platform=$platform" -derivedDataPath "$work/derived" \
        CODE_SIGNING_ALLOWED=NO build
done

python3 - "$staged_candidate" "$work/derived/Build/Products" <<'PYTHON'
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

candidate, products = map(Path, sys.argv[1:])
libraries = plistlib.loads((candidate / "Info.plist").read_bytes())["AvailableLibraries"]
for product, variant in [("iphoneos", None), ("iphonesimulator", "simulator")]:
    matches = [lib for lib in libraries if lib["SupportedPlatform"] == "ios"
               and lib.get("SupportedPlatformVariant") == variant]
    if len(matches) != 1:
        sys.exit(f"Expected one {product} library in the candidate")
    lib = matches[0]
    source = candidate / lib["LibraryIdentifier"] / lib["LibraryPath"] / "ReepayCheckoutSheet"
    embedded = products / f"Release-{product}/ReepayCheckoutExample.app/Frameworks/ReepayCheckoutSheet.framework/ReepayCheckoutSheet"
    if not binary_uuids(embedded).issubset(binary_uuids(source)):
        sys.exit(f"The demo embedded a different {product} binary")
    print(f"Verified the demo embeds the candidate for {product}")
PYTHON
