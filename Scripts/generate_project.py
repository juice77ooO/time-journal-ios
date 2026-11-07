#!/usr/bin/env python3
"""Generate the standalone Xcode project without third-party build tools."""
from pathlib import Path
import hashlib

root = Path(__file__).resolve().parents[1]
project = root / "TimeJournal.xcodeproj"
project.mkdir(exist_ok=True)

def uid(name: str) -> str:
    return hashlib.sha1(name.encode()).hexdigest()[:24].upper()

swift_files = sorted((root / "App").rglob("*.swift")) + sorted((root / "Core/Sources/TimeJournalCore").rglob("*.swift"))
uitest_files = sorted((root / "UITests").rglob("*.swift"))
assets = root / "App/Assets.xcassets"
files = swift_files + uitest_files + [assets]

lines = [
    "// !$*UTF8*$!", "{", "\tarchiveVersion = 1;", "\tclasses = {};", "\tobjectVersion = 60;", "\tobjects = {",
]

def block(identifier: str, name: str, body: list[str]) -> None:
    lines.append(f"\t\t{identifier} /* {name} */ = {{")
    lines.extend("\t\t\t" + entry for entry in body)
    lines.append("\t\t};")

for path in files:
    rel = path.relative_to(root).as_posix()
    name = path.name
    is_assets = path == assets
    block(uid("file:" + rel), name, [
        "isa = PBXFileReference;",
        f"lastKnownFileType = {'folder.assetcatalog' if is_assets else 'sourcecode.swift'};",
        f'path = "{rel}";',
        'sourceTree = "<group>";',
    ])
    block(uid("build:" + rel), name, [
        "isa = PBXBuildFile;",
        f"fileRef = {uid('file:' + rel)} /* {name} */;",
    ])

block(uid("product"), "TimeJournal.app", [
    "isa = PBXFileReference;", "explicitFileType = wrapper.application;",
    "includeInIndex = 0;", 'path = "TimeJournal.app";', "sourceTree = BUILT_PRODUCTS_DIR;",
])
block(uid("ui-product"), "TimeJournalUITests.xctest", [
    "isa = PBXFileReference;", "explicitFileType = wrapper.cfbundle;",
    "includeInIndex = 0;", 'path = "TimeJournalUITests.xctest";', "sourceTree = BUILT_PRODUCTS_DIR;",
])
block(uid("main-group"), "Main Group", [
    "isa = PBXGroup;",
    "children = (" + " ".join(f"{uid('file:' + path.relative_to(root).as_posix())} /* {path.name} */," for path in files) +
    f" {uid('products-group')} /* Products */,);",
    'sourceTree = "<group>";',
])
block(uid("products-group"), "Products", [
    "isa = PBXGroup;", f"children = ({uid('product')} /* TimeJournal.app */, {uid('ui-product')} /* TimeJournalUITests.xctest */,);",
    "name = Products;", 'sourceTree = "<group>";',
])
block(uid("sources-phase"), "Sources", [
    "isa = PBXSourcesBuildPhase;", "buildActionMask = 2147483647;",
    "files = (" + " ".join(f"{uid('build:' + path.relative_to(root).as_posix())} /* {path.name} in Sources */," for path in swift_files) + ");",
    "runOnlyForDeploymentPostprocessing = 0;",
])
block(uid("ui-sources-phase"), "UI Test Sources", [
    "isa = PBXSourcesBuildPhase;", "buildActionMask = 2147483647;",
    "files = (" + " ".join(f"{uid('build:' + path.relative_to(root).as_posix())} /* {path.name} in Sources */," for path in uitest_files) + ");",
    "runOnlyForDeploymentPostprocessing = 0;",
])
block(uid("resources-phase"), "Resources", [
    "isa = PBXResourcesBuildPhase;", "buildActionMask = 2147483647;",
    f"files = ({uid('build:App/Assets.xcassets')} /* Assets.xcassets in Resources */,);",
    "runOnlyForDeploymentPostprocessing = 0;",
])
block(uid("frameworks-phase"), "Frameworks", [
    "isa = PBXFrameworksBuildPhase;", "buildActionMask = 2147483647;",
    "files = ();", "runOnlyForDeploymentPostprocessing = 0;",
])
block(uid("ui-frameworks-phase"), "UI Test Frameworks", [
    "isa = PBXFrameworksBuildPhase;", "buildActionMask = 2147483647;",
    "files = ();", "runOnlyForDeploymentPostprocessing = 0;",
])
block(uid("target"), "TimeJournal", [
    "isa = PBXNativeTarget;",
    f"buildConfigurationList = {uid('target-config-list')} /* Build configuration list for PBXNativeTarget \"TimeJournal\" */;",
    f"buildPhases = ({uid('sources-phase')} /* Sources */, {uid('frameworks-phase')} /* Frameworks */, {uid('resources-phase')} /* Resources */,);",
    "buildRules = ();", "dependencies = ();", 'name = "TimeJournal";',
    f"productReference = {uid('product')} /* TimeJournal.app */;",
    "productType = \"com.apple.product-type.application\";",
])
block(uid("ui-container-proxy"), "UI Test Target Proxy", [
    "isa = PBXContainerItemProxy;",
    f"containerPortal = {uid('project')} /* Project object */;",
    "proxyType = 1;",
    f"remoteGlobalIDString = {uid('target')};",
    'remoteInfo = "TimeJournal";',
])
block(uid("ui-dependency"), "UI Test Target Dependency", [
    "isa = PBXTargetDependency;",
    f"target = {uid('target')} /* TimeJournal */;",
    f"targetProxy = {uid('ui-container-proxy')} /* UI Test Target Proxy */;",
])
block(uid("ui-target"), "TimeJournalUITests", [
    "isa = PBXNativeTarget;",
    f"buildConfigurationList = {uid('ui-target-config-list')} /* UI Test configuration list */;",
    f"buildPhases = ({uid('ui-sources-phase')} /* UI Test Sources */, {uid('ui-frameworks-phase')} /* UI Test Frameworks */,);",
    "buildRules = ();",
    f"dependencies = ({uid('ui-dependency')} /* UI Test Target Dependency */,);",
    'name = "TimeJournalUITests";',
    f"productReference = {uid('ui-product')} /* TimeJournalUITests.xctest */;",
    'productType = "com.apple.product-type.bundle.ui-testing";',
])
block(uid("project"), "Project object", [
    "isa = PBXProject;",
    'attributes = { BuildIndependentTargetsInParallel = YES; LastUpgradeCheck = 2630; TargetAttributes = {' +
    f" {uid('target')} = {{ CreatedOnToolsVersion = 26.3; ProvisioningStyle = Automatic; }};" +
    f" {uid('ui-target')} = {{ CreatedOnToolsVersion = 26.3; }};" + " }; };",
    f"buildConfigurationList = {uid('project-config-list')} /* Build configuration list for PBXProject \"TimeJournal\" */;",
    'compatibilityVersion = "Xcode 15.0";',
    "developmentRegion = zh-Hans;", "hasScannedForEncodings = 0;",
    "knownRegions = (zh-Hans, en, Base,);",
    f"mainGroup = {uid('main-group')};",
    f"productRefGroup = {uid('products-group')} /* Products */;",
    'projectDirPath = "";', 'projectRoot = "";',
    f"targets = ({uid('target')} /* TimeJournal */, {uid('ui-target')} /* TimeJournalUITests */,);",
])

def configuration(name: str, kind: str) -> None:
    ident = uid(kind + "-" + name)
    common = ["isa = XCBuildConfiguration;", "buildSettings = {"]
    if kind == "target":
        settings = [
            'ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS = YES;',
            'ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;',
            'CODE_SIGN_STYLE = Automatic;',
            'CURRENT_PROJECT_VERSION = 1;',
            'GENERATE_INFOPLIST_FILE = YES;',
            'INFOPLIST_KEY_CFBundleDisplayName = "工时手记";',
            'INFOPLIST_KEY_UILaunchScreen_Generation = YES;',
            'INFOPLIST_KEY_UIApplicationSceneManifest_Generation = YES;',
            'INFOPLIST_KEY_UIApplicationSupportsIndirectInputEvents = YES;',
            'INFOPLIST_KEY_UISupportedInterfaceOrientations = "UIInterfaceOrientationPortrait UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight";',
            'INFOPLIST_KEY_UISupportedInterfaceOrientations_iPad = "UIInterfaceOrientationPortrait UIInterfaceOrientationPortraitUpsideDown UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight";',
            'IPHONEOS_DEPLOYMENT_TARGET = 17.0;',
            'MARKETING_VERSION = 1.0;',
            'PRODUCT_BUNDLE_IDENTIFIER = "com.evanna.timejournal2";',
            'PRODUCT_NAME = "$(TARGET_NAME)";',
            'SUPPORTED_PLATFORMS = "iphoneos iphonesimulator";',
            'SWIFT_VERSION = 6.0;',
            'TARGETED_DEVICE_FAMILY = "1,2";',
        ]
    elif kind == "ui-target":
        settings = [
            'CODE_SIGN_STYLE = Automatic;',
            'GENERATE_INFOPLIST_FILE = YES;',
            'IPHONEOS_DEPLOYMENT_TARGET = 17.0;',
            'PRODUCT_BUNDLE_IDENTIFIER = "com.evanna.timejournal2.uitests";',
            'PRODUCT_NAME = "$(TARGET_NAME)";',
            'SUPPORTED_PLATFORMS = "iphoneos iphonesimulator";',
            'SWIFT_VERSION = 6.0;',
            'TARGETED_DEVICE_FAMILY = 1;',
            'TEST_TARGET_NAME = TimeJournal;',
        ]
    else:
        settings = [
            'CLANG_ENABLE_MODULES = YES;',
            'SDKROOT = iphoneos;',
            'SWIFT_VERSION = 6.0;',
        ]
    block(ident, name, common + ["  " + setting for setting in settings] + ["};", f"name = {name};"])

for variant in ("Debug", "Release"):
    for kind in ("project", "target", "ui-target"):
        configuration(variant, kind)
for kind in ("project", "target", "ui-target"):
    block(uid(kind + "-config-list"), f"{kind} configuration list", [
        "isa = XCConfigurationList;",
        "buildConfigurations = (" + ", ".join(f"{uid(kind + '-' + variant)} /* {variant} */" for variant in ("Debug", "Release")) + ",);",
        "defaultConfigurationIsVisible = 0;", "defaultConfigurationName = Release;",
    ])

lines.extend([
    "\t};", f"\trootObject = {uid('project')} /* Project object */;", "}",
])
(project / "project.pbxproj").write_text("\n".join(lines) + "\n")
scheme = project / "xcshareddata/xcschemes/TimeJournal.xcscheme"
scheme.parent.mkdir(parents=True, exist_ok=True)
app_ref = f'<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{uid("target")}" BuildableName="TimeJournal.app" BlueprintName="TimeJournal" ReferencedContainer="container:TimeJournal.xcodeproj"/>'
test_ref = f'<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{uid("ui-target")}" BuildableName="TimeJournalUITests.xctest" BlueprintName="TimeJournalUITests" ReferencedContainer="container:TimeJournal.xcodeproj"/>'
scheme.write_text(f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="2630" version="1.7">
  <BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES">
    <BuildActionEntries><BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">{app_ref}</BuildActionEntry></BuildActionEntries>
  </BuildAction>
  <TestAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.GDB" shouldUseLaunchSchemeArgsEnv="YES">
    <Testables><TestableReference skipped="NO">{test_ref}</TestableReference></Testables>
  </TestAction>
  <LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.GDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES" debugServiceExtension="internal" allowLocationSimulation="YES">
    <BuildableProductRunnable runnableDebuggingMode="0">{app_ref}</BuildableProductRunnable>
  </LaunchAction>
  <ProfileAction buildConfiguration="Release" shouldUseLaunchSchemeArgsEnv="YES"><BuildableProductRunnable runnableDebuggingMode="0">{app_ref}</BuildableProductRunnable></ProfileAction>
  <AnalyzeAction buildConfiguration="Debug"/>
  <ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/>
</Scheme>
''')
print(f"Generated {project} with {len(swift_files)} app sources and {len(uitest_files)} UI tests")
