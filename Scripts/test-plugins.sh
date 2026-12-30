#!/bin/bash
# Runs the SwiftPM plugins on a scratch package that depends on this one, on a copy of this package
# and on an Xcode project that depends on the copy, and checks what they do.
# It needs Xcode and the same dependencies as `swift build` (the network or the cache), and takes about three minutes.
# The path of this repository must not contain `"` or `\`.
# Article: Continuous-Integration.md「SwiftPMプラグインを使う」「Xcodeのビルドで検査する」、Visual-Studio-Code.md「SwiftPMプラグインで動かす」
set -u

root="$(cd "$(dirname "$0")/.." && pwd -P)" || exit 1
work="$(mktemp -d)" || exit 1
trap 'rm -rf "$work"' EXIT
failures=0

pkg="$work/consumer"
mkdir -p "$pkg/Sources/App/Excluded" "$pkg/Sources/App/Nested" "$pkg/docs" || exit 1
touch "$pkg/Sources/App/Nested/n.swift" || exit 1
cat >"$pkg/Package.swift" <<PACKAGE
// swift-tools-version: 6.0
import PackageDescription
let package = Package(
    name: "App",
    dependencies: [.package(path: "$root")],
    targets: [
        .executableTarget(name: "App", exclude: ["Excluded", "Nested"]), .target(name: "Nested", path: "Sources/App/Nested"),
        .target(name: "Lib"), .target(name: "Plain"),
    ]
)
PACKAGE
echo 'print(1)' >"$pkg/Sources/App/main.swift"
mkdir -p "$pkg/Sources/Lib" "$pkg/Sources/Plain" || exit 1
touch "$pkg/Sources/Lib/Lib.swift" "$pkg/Sources/Plain/Plain.swift" || exit 1
printf '| a   | b   |\n| --- | --- |\n| 1   | 2   |\n' >"$pkg/docs/good.md"
printf '| a | b |\n|-|-|\n| 1 | 2 |\n' >"$pkg/docs/messy.md"

# expect <name> <exit code> <text the output must contain, or empty; "!text" if it must not> <command...>
expect() {
    local name="$1" code="$2" text="$3" output status
    shift 3
    # Not in the package, so that the plugin has to find its folder; and no input, in case SwiftPM asks.
    output="$(cd "$work" && "$@" 2>&1 </dev/null)"
    status=$?
    if [ "$status" -ne "$code" ]; then
        echo "FAIL $name: exit $status, expected $code"
        echo "$output" | sed 's/^/    /'
        failures=$((failures + 1))
    elif [ "${text#!}" != "$text" ] && grep -qF -- "${text#!}" <<<"$output"; then
        echo "FAIL $name: the output has '${text#!}'"
        echo "$output" | sed 's/^/    /'
        failures=$((failures + 1))
    elif [ -n "$text" ] && [ "${text#!}" = "$text" ] && ! grep -qF -- "$text" <<<"$output"; then
        echo "FAIL $name: the output lacks '$text'"
        echo "$output" | sed 's/^/    /'
        failures=$((failures + 1))
    else
        echo "ok   $name"
    fi
}

swift_package() { swift package --package-path "$pkg" "$@"; }

# expect_json <name> <exit code> <command...>: the standard output alone must be JSON.
expect_json() {
    local name="$1" code="$2" status
    shift 2
    (cd "$work" && "$@" >"$work/stdout" 2>"$work/stderr" </dev/null)
    status=$?
    # plutil also accepts some text that is not JSON, such as a single word, so the first character is checked too.
    if [ "$status" -eq "$code" ] && [ "$(head -c 1 "$work/stdout")" = "[" ] &&
        plutil -convert xml1 -o /dev/null - <"$work/stdout" >/dev/null 2>&1; then
        echo "ok   $name"
    else
        echo "FAIL $name: exit $status, expected $code and only JSON on the standard output"
        sed 's/^/    /' "$work/stdout" "$work/stderr"
        failures=$((failures + 1))
    fi
}

# expect_file <name> <file> <file with the expected content>
expect_file() {
    if cmp -s "$2" "$3"; then
        echo "ok   $1"
    else
        echo "FAIL $1: $2 differs from $3"
        failures=$((failures + 1))
    fi
}

mv "$pkg/docs" "$work/docs" || exit 1
expect "a package without Markdown is reported" 1 "No file matches this pattern." swift_package docc-table-check
mv "$work/docs" "$pkg/docs" && mkdir "$pkg/node_modules" && cp "$pkg/docs/messy.md" "$pkg/node_modules/n.md" || exit 1
expect "check takes node_modules" 1 "node_modules/n.md:1:" swift_package docc-table-check
rm -r "$pkg/node_modules" || exit 1
expect "check finds the messy file" 1 "docs/messy.md" swift_package docc-table-check
expect "check does not repeat the finding" 1 "!exited with" swift_package docc-table-check
expect "check passes without it" 0 "" swift_package docc-table-check --exclude docs/messy.md
expect "check needs no write permission" 0 "" swift_package docc-table-check docs/good.md
expect "check takes a file" 1 "docs/messy.md" swift_package docc-table-check docs/messy.md
expect "a missing option value reaches the tool" 1 "Missing value" swift_package docc-table-check --exclude
expect "a usage error is reported with its code" 1 "exited with 64" swift_package docc-table-check --exclude
expect "a failure is reported with its code" 1 "exited with 2." swift_package docc-table-check docs/none.md
expect "a path after -- is a path" 0 "" swift_package docc-table-check -- docs/good.md
expect "format asks for the permission" 1 "allow-writing-to-package-directory" swift_package docc-table-format
expect_json "check writes only JSON to the standard output" 1 swift_package docc-table-check --output-format json
# The targets. `docs/messy.md` is outside them, and must stay as it is in all of these.
cp "$pkg/docs/messy.md" "$work/messy.md" || exit 1
mkdir "$pkg/Sources/Lib/Lib.docc" || exit 1
cp "$work/messy.md" "$pkg/Sources/App/app.md" || exit 1
cp "$work/messy.md" "$pkg/Sources/Lib/Lib.docc/lib.md" || exit 1
cp "$work/messy.md" "$pkg/Sources/App/Excluded/e.md" || exit 1
expect "--target takes excluded files" 1 "Excluded/e.md:1:" swift_package docc-table-check --target App
rm "$pkg/Sources/App/Excluded/e.md" || exit 1
cp "$work/messy.md" "$pkg/Sources/App/Nested/n.md" || exit 1
expect "--target takes the files of a target inside" 1 "Sources/App/Nested/n.md:1:" swift_package docc-table-check --target App
expect "--target gives relative paths" 1 "!/Sources/App/Nested/n.md:1:" swift_package docc-table-check --target App
rm "$pkg/Sources/App/Nested/n.md" || exit 1
expect "check takes the files of a target" 1 "Sources/App/app.md" swift_package docc-table-check --target App
expect "check leaves the other targets" 1 "!lib.md" swift_package docc-table-check --target App
expect "check leaves the files outside the targets" 1 "!docs/messy.md" swift_package docc-table-check --target App
expect "check takes a catalog of a target" 1 "Lib.docc/lib.md" swift_package docc-table-check --target=Lib
expect "check takes several targets" 1 "Sources/App/app.md:1:" swift_package docc-table-check --target App --target Lib
expect "check takes the later target too" 1 "Lib.docc/lib.md" swift_package docc-table-check --target App --target Lib
expect "a target without Markdown is left out among others" 1 "!no .md file" \
    swift_package docc-table-check --target Plain --target App
expect "a target without Markdown alone is reported" 1 "no .md file" swift_package docc-table-check --target Plain
expect "files are checked along with a target" 1 "docs/messy.md" \
    swift_package docc-table-check --target App docs/messy.md
expect "the target is checked along with files" 1 "Sources/App/app.md:1:" \
    swift_package docc-table-check --target App docs/messy.md
expect "an unknown target is reported" 1 "no target named 'None'" \
    swift_package docc-table-check --target App --target None
expect "a target of a dependency is unknown" 1 "no target named 'DocCTableFormat'" \
    swift_package docc-table-check --target DocCTableFormat
expect "format with an unknown target fails" 1 "no target named 'None'" \
    swift_package --allow-writing-to-package-directory docc-table-format --target App --target None
expect_file "format with an unknown target rewrites nothing" "$pkg/Sources/App/app.md" "$work/messy.md"
expect "a missing target name is reported" 1 "Missing value for '--target'" swift_package docc-table-check --target
expect "a missing option value does not take a target" 1 "Missing value" \
    swift_package docc-table-check --target App --exclude
expect "--target after -- is a file" 1 "exited with 2." swift_package docc-table-check -- --target
expect "format rewrites only the targets" 0 "" \
    swift_package --allow-writing-to-package-directory docc-table-format --target App --target Lib
expect "the targets are formatted" 0 "" swift_package docc-table-check --target App --target Lib
expect_file "format with --target leaves the other files" "$pkg/docs/messy.md" "$work/messy.md"
# Only what the tool would take counts as a Markdown file of a target.
mkdir "$pkg/Sources/Plain/folder.md" || exit 1
ln -s nowhere "$pkg/Sources/Plain/broken.md" || exit 1
cp "$work/messy.md" "$pkg/Sources/Plain/.hidden.md" || exit 1
expect "a target with only names like Markdown is left out" 0 "" \
    swift_package docc-table-check --target Plain --target App
chmod 000 "$pkg/Sources/Lib/Lib.docc" || exit 1
expect "a target with a folder that cannot be read is not left out" 1 "exited with 2." \
    swift_package docc-table-check --target Lib --target App
chmod 755 "$pkg/Sources/Lib/Lib.docc" || exit 1
cp "$work/messy.md" "$pkg/Sources/Lib/Lib.docc/lib.md" || exit 1
mv "$pkg/Sources/Lib" "$pkg/RealLib" || exit 1
ln -s ../RealLib "$pkg/Sources/Lib" || exit 1
expect "check takes a target folder that is a link" 1 "Lib.docc/lib.md" \
    swift_package docc-table-check --target Lib --target App
rm "$pkg/Sources/Lib" && mv "$pkg/RealLib" "$pkg/Sources/Lib" || exit 1
rm -r "$pkg/Sources/App/app.md" "$pkg/Sources/Lib/Lib.docc" "$pkg/Sources/Plain/folder.md" \
    "$pkg/Sources/Plain/broken.md" "$pkg/Sources/Plain/.hidden.md" || exit 1

# Copies of the messy file: one to name, and one in a folder that the pattern of the plugins skips.
mkdir "$pkg/.hidden" || exit 1
cp "$pkg/docs/messy.md" "$pkg/docs/named.md" || exit 1
cp "$pkg/docs/messy.md" "$pkg/.hidden/messy.md" || exit 1
expect "format --write takes a file" 0 "" swift_package --allow-writing-to-package-directory docc-table-format --write docs/named.md
expect "format --write rewrites the named file" 0 "" swift_package docc-table-check docs/named.md
expect_file "format --write leaves the other files" "$pkg/docs/messy.md" "$work/messy.md"
expect "format rewrites" 0 "" swift_package --allow-writing-to-package-directory docc-table-format
expect "check passes after format" 0 "" swift_package docc-table-check
expect_file "format leaves the folders that start with a dot" "$pkg/.hidden/messy.md" "$work/messy.md"
cp "$work/messy.md" "$pkg/--write" || exit 1
expect "format rewrites a file named like an option" 0 "" swift_package --allow-writing-to-package-directory docc-table-format -- --write
expect "the file named like an option is formatted" 0 "" swift_package docc-table-check -- --write
echo '{"style": "tight"}' >"$pkg/.docc-table-format.json"
expect "the settings file of the package is used" 1 "docs/good.md" swift_package docc-table-check
echo '{}' >"$work/other.json"
expect "--config wins over the settings file" 0 "" swift_package docc-table-check --config "$work/other.json"

# The build tool plugin, on the same package, so that its dependencies are resolved only once.
cat >"$pkg/Package.swift" <<PACKAGE
// swift-tools-version: 6.0
import PackageDescription
let package = Package(
    name: "App",
    platforms: [.macOS(.v15)],
    dependencies: [.package(path: "$root")],
    targets: [
        .executableTarget(
            name: "App",
            exclude: [".hidden", "Excluded", "Nested"],
            plugins: [.plugin(name: "DocCTableCheckBuildPlugin", package: "$(basename "$root")")])
    ]
)
PACKAGE
rm "$pkg/.docc-table-format.json" || exit 1
catalog="$pkg/Sources/App/Docs.docc"
mkdir -p "$catalog" "$pkg/Sources/App/.hidden" || exit 1
swift_build() { swift build --package-path "$pkg"; }

expect "a build succeeds without Markdown files in the target" 0 "!.md:" swift_build
cp "$work/messy.md" "$pkg/Sources/App/.hidden/messy.md" || exit 1
expect "a build leaves hidden folders and other folders" 0 "!messy.md:" swift_build
cp "$work/messy.md" "$pkg/docs/outer.md" && cp "$work/messy.md" "$pkg/Sources/App/Excluded/e.md" || exit 1
expect "a build leaves files outside the target" 0 "!outer.md:" swift_build
expect "a build takes excluded files" 0 "Excluded/e.md:1:" swift_build
rm "$pkg/docs/outer.md" "$pkg/Sources/App/Excluded/e.md" || exit 1
cp "$work/messy.md" "$catalog/page.md" || exit 1
expect "a build finds a file added later, and a warning does not fail it" 0 "Docs.docc/page.md:1: warning:" swift_build
expect "the next build reports it again" 0 "Docs.docc/page.md:1: warning:" swift_build
printf '| a   | b   |\n| --- | --- |\n| ^   | 2   |\n' >"$catalog/page.md"
expect "an error fails the build" 1 "Docs.docc/page.md:3: error:" swift_build
cp "$pkg/docs/good.md" "$catalog/page.md" || exit 1
expect "a build passes a formatted file" 0 "!page.md:" swift_build
echo '{"style": "tight"}' >"$pkg/.docc-table-format.json"
expect "a build uses the settings file of the package" 0 "page.md:1: warning:" swift_build
rm "$pkg/.docc-table-format.json" || exit 1
mkdir "$catalog/folder.md" || exit 1
ln -s nowhere "$catalog/broken-link.md" || exit 1
rm "$catalog/page.md" "$pkg/Sources/App/.hidden/messy.md" || exit 1
expect "a build passes a folder and a broken link named like Markdown files" 0 "!.md file" swift_build
rm -r "$catalog/folder.md" "$catalog/broken-link.md" || exit 1
mkdir "$catalog/p: error: q" || exit 1
cp "$work/messy.md" "$catalog/p: error: q/page.md" || exit 1
expect "a path that looks like an error does not fail the build" 0 "page.md:1: warning:" swift_build
rm -r "$catalog/p: error: q" || exit 1
cp "$work/messy.md" "$catalog/page.md" || exit 1
echo '{"style": "wrong"}' >"$pkg/.docc-table-format.json"
expect "a wrong settings file fails the build" 1 "style" swift_build
rm "$pkg/.docc-table-format.json" || exit 1
# Xcode's build system differs from that of `swift build`, such as in the paths it gives to the plugin.
xcode_build() {
    (cd "$pkg" && xcodebuild -scheme App -destination 'platform=macOS' -derivedDataPath "$work/derived" \
        -skipPackagePluginValidation build)
}
cp "$work/messy.md" "$catalog/page.md" || exit 1
expect "Xcode's build checks the files" 0 "Docs.docc/page.md:1: warning:" xcode_build

swift_package clean || exit 1
expect "a build after cleaning checks again" 0 "Docs.docc/page.md:1: warning:" swift_build
mv "$pkg/Sources/App" "$pkg/RealApp" || exit 1
ln -s ../RealApp "$pkg/Sources/App" || exit 1
expect "a build checks a target folder that is a link" 0 "Docs.docc/page.md:1: warning:" swift_build

# In this package itself, SwiftPM looks for the tool in another way than in a package that depends on it.
# A copy is used, so that nothing in the repository is rewritten.
own="$work/own"
mkdir -p "$own/docs" || exit 1
cp -R "$root/Package.swift" "$root/Sources" "$root/Plugins" "$root/Tests" "$own/" || exit 1
if [ -f "$root/Package.resolved" ]; then cp "$root/Package.resolved" "$own/" || exit 1; fi
cp "$work/messy.md" "$own/docs/messy.md" || exit 1
own_package() { swift package --package-path "$own" "$@"; }

# `Tests` has fixtures that are broken on purpose.
expect "check runs in this package" 1 "docs/messy.md" own_package docc-table-check --exclude Tests
expect "format runs in this package" 0 "" own_package --allow-writing-to-package-directory docc-table-format --exclude Tests
expect "check passes after format in this package" 0 "" own_package docc-table-check --exclude Tests

# An Xcode project, whose targets the build tool plugin reads in another way than those of a package.
# It depends on the copy, so that Xcode writes nothing into the repository.
app="$work/xcode"
mkdir -p "$app/App.xcodeproj" "$app/App/Docs.docc" || exit 1
echo 'print(1)' >"$app/App/main.swift"
cp "$work/messy.md" "$app/App/page.md" || exit 1
cp "$work/messy.md" "$app/App/Docs.docc/lib.md" || exit 1
cat >"$app/App.xcodeproj/project.pbxproj" <<'PROJECT'
// !$*UTF8*$!
{ archiveVersion = 1; classes = {}; objectVersion = 60; objects = {
 A1 = {isa = PBXBuildFile; fileRef = F1;};
 A2 = {isa = PBXBuildFile; fileRef = F2;};
 A3 = {isa = PBXBuildFile; fileRef = F3;};
 F1 = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = main.swift; sourceTree = "<group>";};
 F2 = {isa = PBXFileReference; lastKnownFileType = net.daringfireball.markdown; path = page.md; sourceTree = "<group>";};
 F3 = {isa = PBXFileReference; lastKnownFileType = folder.documentationcatalog; path = Docs.docc; sourceTree = "<group>";};
 F9 = {isa = PBXFileReference; explicitFileType = "compiled.mach-o.executable"; includeInIndex = 0; path = App; sourceTree = BUILT_PRODUCTS_DIR;};
 G0 = {isa = PBXGroup; children = (G1, G2); sourceTree = "<group>";};
 G1 = {isa = PBXGroup; children = (F1, F2, F3); path = App; sourceTree = "<group>";};
 G2 = {isa = PBXGroup; children = (F9); name = Products; sourceTree = "<group>";};
 S1 = {isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = (A1, A2, A3); runOnlyForDeploymentPostprocessing = 0;};
 T1 = {isa = PBXNativeTarget; buildConfigurationList = L1; buildPhases = (S1); buildRules = (); dependencies = (D1); name = App; productName = App; productReference = F9; productType = "com.apple.product-type.tool";};
 D1 = {isa = PBXTargetDependency; productRef = P1;};
 P1 = {isa = XCSwiftPackageProductDependency; package = R1; productName = "plugin:DocCTableCheckBuildPlugin";};
 R1 = {isa = XCLocalSwiftPackageReference; relativePath = ../own;};
 C1 = {isa = XCBuildConfiguration; buildSettings = {PRODUCT_NAME = App; SDKROOT = macosx; MACOSX_DEPLOYMENT_TARGET = 15.0; SWIFT_VERSION = 6.0; CODE_SIGNING_ALLOWED = NO;}; name = Debug;};
 L1 = {isa = XCConfigurationList; buildConfigurations = (C1); defaultConfigurationIsVisible = 0; defaultConfigurationName = Debug;};
 L0 = {isa = XCConfigurationList; buildConfigurations = (C0); defaultConfigurationIsVisible = 0; defaultConfigurationName = Debug;};
 C0 = {isa = XCBuildConfiguration; buildSettings = {}; name = Debug;};
 PR = {isa = PBXProject; buildConfigurationList = L0; compatibilityVersion = "Xcode 15.0"; mainGroup = G0; packageReferences = (R1); productRefGroup = G2; projectDirPath = ""; projectRoot = ""; targets = (T1);};
}; rootObject = PR; }
PROJECT
xcode_project_build() {
    (cd "$app" && xcodebuild -scheme App -destination 'platform=macOS' -derivedDataPath "$work/derived-xcode" \
        -skipPackagePluginValidation build)
}
expect "Xcode's build of a project checks a file of the target" 0 "App/page.md:1: warning:" xcode_project_build
expect "Xcode's build of a project checks a catalog of the target" 0 "App/Docs.docc/lib.md:1: warning:" xcode_project_build

if [ "$failures" -ne 0 ]; then
    echo "$failures failed."
    exit 1
fi
echo "All passed."
