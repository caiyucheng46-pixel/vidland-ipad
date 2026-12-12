#!/usr/bin/env python3
"""Generate VidlandApp.xcodeproj/project.pbxproj: ONE target, four zones.

Deterministic IDs keep the file diff-friendly. Run:  python make_project.py
"""
import os

ROOT = os.path.dirname(os.path.abspath(__file__))

_seq = 0
def oid(tag):
    global _seq
    _seq += 1
    base = f"{_seq:06X}"
    t = "".join(f"{ord(c):02X}" for c in tag)[:18].ljust(18, "0")
    return (t + base).upper()

PROJECT = oid("PROJECT")
MAIN_GROUP = oid("MAINGROUP")
PRODUCTS_GROUP = oid("PRODUCTS")
PROJECT_CONFIG_LIST = oid("PROJCFGLIST")
PROJ_DEBUG = oid("PROJDEBUG")
PROJ_RELEASE = oid("PROJRELEASE")

# 源文件：单 target 全部编译
SOURCES = [
    "VidlandApp/VidlandApp.swift",
    "VidlandApp/Models/Terminal.swift",
    "VidlandApp/Services/AppConfig.swift",
    "VidlandApp/Services/OfflineStore.swift",
    "VidlandApp/Services/OfflineVault.swift",
    "VidlandApp/Services/OfflineProtocols.swift",
    "VidlandApp/Services/LocalServer.swift",
    "VidlandApp/Services/SecureMediaVault.swift",
    "VidlandApp/Services/SecureAssetLoader.swift",
    "VidlandApp/Services/MediaCaptureCoordinator.swift",
    "VidlandApp/Services/InspectorVoice.swift",
    "VidlandApp/Services/InspectorRecorder.swift",
    "VidlandApp/Services/IdentityFrameStore.swift",
    "VidlandApp/Services/ExamSheetBridge.swift",
    "VidlandApp/Services/AppLock.swift",
    "VidlandApp/Views/TerminalWebView.swift",
    "VidlandApp/Views/RootView.swift",
    "VidlandApp/Views/AppLockView.swift",
    "VidlandApp/Views/VaultBrowserView.swift",
]
FOLDER_RESOURCES = [
    "VidlandApp/Resources/Web",
    "VidlandApp/Resources/Protocols",
    "VidlandApp/Resources/Keys",
]
ASSETS = "VidlandApp/Resources/Assets.xcassets"
INFOPLIST = "VidlandApp/Info.plist"

PRODUCT_NAME = "VidlandApp"
BUNDLE_ID = "com.vidland.suite"

file_refs = {}
build_files = {}

def register(path):
    if path not in file_refs:
        file_refs[path] = oid("FILE:" + path)
        build_files[path] = oid("BUILD:" + path)

for p in SOURCES + FOLDER_RESOURCES + [ASSETS, INFOPLIST]:
    register(p)
PRODUCT_REF = oid("PRODUCTREF")
file_refs["__PRODUCT__"] = PRODUCT_REF
TARGET = oid("TARGET")
TCFGLIST = oid("TCFGLIST")
CFG = {(n): oid("CFG:" + n) for n in ("Debug", "Release")}
PHASE_SRC = oid("PHASE_SRC")
PHASE_RES = oid("PHASE_RES")
PHASE_FW = oid("PHASE_FW")

def build_file_lines():
    return "\n".join(
        f"\t\t{bid} = {{ isa = PBXBuildFile; fileRef = {file_refs[p]} /* {os.path.basename(p)} */; }};"
        for p, bid in build_files.items())

def file_ref_lines():
    lines = []
    for p, fid in file_refs.items():
        if p == "__PRODUCT__":
            lines.append(f"\t\t{fid} = {{ isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = {PRODUCT_NAME}.app; sourceTree = BUILT_PRODUCTS_DIR; }};")
            continue
        base = os.path.basename(p)
        if p in FOLDER_RESOURCES:
            lines.append(f'\t\t{fid} = {{ isa = PBXFileReference; lastKnownFileType = folder; path = {base}; sourceTree = "<group>"; }};')
        elif p == ASSETS:
            lines.append(f'\t\t{fid} = {{ isa = PBXFileReference; lastKnownFileType = folder.assetcatalog; path = Assets.xcassets; sourceTree = "<group>"; }};')
        elif p.endswith(".swift"):
            lines.append(f'\t\t{fid} = {{ isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = {base}; sourceTree = "<group>"; }};')
        elif p.endswith(".plist"):
            lines.append(f'\t\t{fid} = {{ isa = PBXFileReference; lastKnownFileType = text.plist.xml; path = {base}; sourceTree = "<group>"; }};')
        else:
            lines.append(f'\t\t{fid} = {{ isa = PBXFileReference; path = {base}; sourceTree = "<group>"; }};')
    return "\n".join(lines)

SRC_GROUP = oid("GROUP:SRC")
G_MODELS = oid("GROUP:Models")
G_SERVICES = oid("GROUP:Services")
G_VIEWS = oid("GROUP:Views")
G_RES = oid("GROUP:Resources")

def group_lines():
    lines = []
    lines.append(f"\t\t{MAIN_GROUP} = {{\n\t\t\tisa = PBXGroup;\n\t\t\tchildren = (\n"
                 f"\t\t\t\t{SRC_GROUP} /* VidlandApp */,\n"
                 f"\t\t\t\t{PRODUCTS_GROUP} /* Products */,\n\t\t\t);\n"
                 f"\t\t\tsourceTree = \"<group>\";\n\t\t}};")
    lines.append(f"\t\t{SRC_GROUP} = {{\n\t\t\tisa = PBXGroup;\n\t\t\tchildren = (\n"
                 + "".join(f"\t\t\t\t{file_refs[p]} /* {os.path.basename(p)} */,\n"
                           for p in SOURCES if "/" not in p[len("VidlandApp/"):])
                 + f"\t\t\t\t{G_MODELS} /* Models */,\n"
                 f"\t\t\t\t{G_SERVICES} /* Services */,\n"
                 f"\t\t\t\t{G_VIEWS} /* Views */,\n"
                 f"\t\t\t\t{G_RES} /* Resources */,\n"
                 f"\t\t\t);\n\t\t\tpath = VidlandApp;\n\t\t\tsourceTree = \"<group>\";\n\t\t}};")
    def simple(gid, name, paths):
        lines.append(f"\t\t{gid} = {{\n\t\t\tisa = PBXGroup;\n\t\t\tchildren = (\n"
                     + "".join(f"\t\t\t\t{file_refs[p]} /* {os.path.basename(p)} */,\n" for p in paths)
                     + f"\t\t\t);\n\t\t\tpath = {name};\n\t\t\tsourceTree = \"<group>\";\n\t\t}};")
    simple(G_MODELS, "Models", [p for p in SOURCES if "/Models/" in p])
    simple(G_SERVICES, "Services", [p for p in SOURCES if "/Services/" in p])
    simple(G_VIEWS, "Views", [p for p in SOURCES if "/Views/" in p])
    simple(G_RES, "Resources", [ASSETS] + FOLDER_RESOURCES)
    lines.append(f"\t\t{PRODUCTS_GROUP} = {{\n\t\t\tisa = PBXGroup;\n\t\t\tchildren = (\n"
                 f"\t\t\t\t{PRODUCT_REF} /* {PRODUCT_NAME}.app */,\n"
                 f"\t\t\t);\n\t\t\tname = Products;\n\t\t\tsourceTree = \"<group>\";\n\t\t}};")
    return "\n".join(lines)

def target_lines():
    lines = []
    lines.append(f"\t\t{TARGET} = {{\n\t\t\tisa = PBXNativeTarget;\n"
                 f"\t\t\tbuildConfigurationList = {TCFGLIST};\n\t\t\tbuildPhases = (\n"
                 f"\t\t\t\t{PHASE_SRC} /* Sources */,\n"
                 f"\t\t\t\t{PHASE_FW} /* Frameworks */,\n"
                 f"\t\t\t\t{PHASE_RES} /* Resources */,\n\t\t\t);\n"
                 f"\t\t\tbuildRules = ();\n\t\t\tdependencies = ();\n"
                 f"\t\t\tname = {PRODUCT_NAME};\n\t\t\tproductName = {PRODUCT_NAME};\n"
                 f"\t\t\tproductReference = {PRODUCT_REF};\n"
                 f"\t\t\tproductType = \"com.apple.product-type.application\";\n\t\t}};")
    lines.append(f"\t\t{PHASE_SRC} = {{\n\t\t\tisa = PBXSourcesBuildPhase;\n"
                 "\t\t\tbuildActionMask = 2147483647;\n\t\t\tfiles = (\n"
                 + "".join(f"\t\t\t\t{build_files[p]} /* {os.path.basename(p)} in Sources */,\n" for p in SOURCES)
                 + "\t\t\t);\n\t\t\trunOnlyForDeploymentPostprocessing = 0;\n\t\t};")
    res = FOLDER_RESOURCES + [ASSETS]
    lines.append(f"\t\t{PHASE_RES} = {{\n\t\t\tisa = PBXResourcesBuildPhase;\n"
                 "\t\t\tbuildActionMask = 2147483647;\n\t\t\tfiles = (\n"
                 + "".join(f"\t\t\t\t{build_files[p]} /* {os.path.basename(p)} in Resources */,\n" for p in res)
                 + "\t\t\t);\n\t\t\trunOnlyForDeploymentPostprocessing = 0;\n\t\t};")
    lines.append(f"\t\t{PHASE_FW} = {{\n\t\t\tisa = PBXFrameworksBuildPhase;\n"
                 "\t\t\tbuildActionMask = 2147483647;\n\t\t\tfiles = ();\n"
                 "\t\t\trunOnlyForDeploymentPostprocessing = 0;\n\t\t};")
    return "\n".join(lines)

def config_lines():
    lines = []
    lines.append(f"\t\t{TCFGLIST} = {{\n\t\t\tisa = XCConfigurationList;\n"
                 f"\t\t\tbuildConfigurations = (\n\t\t\t\t{CFG['Debug']} /* Debug */,\n"
                 f"\t\t\t\t{CFG['Release']} /* Release */,\n\t\t\t);\n"
                 "\t\t\tdefaultConfigurationIsVisible = 0;\n"
                 "\t\t\tdefaultConfigurationName = Release;\n\t\t};")
    for name, dbg in (("Debug", True), ("Release", False)):
        lines.append(f"\t\t{CFG[name]} = {{\n\t\t\tisa = XCBuildConfiguration;\n\t\t\tbuildSettings = {{\n"
                     "\t\t\t\tASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;\n"
                     "\t\t\t\tASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME = AccentColor;\n"
                     "\t\t\t\tCODE_SIGN_STYLE = Automatic;\n"
                     "\t\t\t\tCURRENT_PROJECT_VERSION = 1;\n"
                     f"\t\t\t\tINFOPLIST_FILE = {INFOPLIST};\n"
                     "\t\t\t\tLD_RUNPATH_SEARCH_PATHS = (\"$(inherited)\", \"@executable_path/Frameworks\");\n"
                     f"\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = {BUNDLE_ID};\n"
                     f"\t\t\t\tPRODUCT_NAME = {PRODUCT_NAME};\n"
                     "\t\t\t\tSWIFT_VERSION = 5.0;\n"
                     "\t\t\t\tIPHONEOS_DEPLOYMENT_TARGET = 16.0;\n"
                     "\t\t\t\tTARGETED_DEVICE_FAMILY = 2;\n"
                     "\t\t\t\tSDKROOT = iphoneos;\n"
                     "\t\t\t\tDEVELOPMENT_TEAM = \"\";\n"
                     "\t\t\t\tENABLE_BITCODE = NO;\n"
                     f"\t\t\t}};\n\t\t\tname = {name};\n\t\t}};")
    for cid, name, dbg in ((PROJ_DEBUG, "Debug", True), (PROJ_RELEASE, "Release", False)):
        lines.append(f"\t\t{cid} = {{\n\t\t\tisa = XCBuildConfiguration;\n\t\t\tbuildSettings = {{\n"
                     "\t\t\t\tALWAYS_SEARCH_USER_PATHS = NO;\n"
                     "\t\t\t\tCLANG_ENABLE_MODULES = YES;\n"
                     "\t\t\t\tCLANG_ENABLE_OBJC_ARC = YES;\n"
                     "\t\t\t\tCOPY_PHASE_STRIP = NO;\n"
                     f"\t\t\t\tENABLE_TESTABILITY = {'YES' if dbg else 'NO'};\n"
                     f"\t\t\t\tGCC_OPTIMIZATION_LEVEL = {'0' if dbg else 's'};\n"
                     "\t\t\t\tGCC_PRECOMPILE_PREFIX_HEADER = YES;\n"
                     "\t\t\t\tIPHONEOS_DEPLOYMENT_TARGET = 16.0;\n"
                     f"\t\t\t\tONLY_ACTIVE_ARCH = {'YES' if dbg else 'NO'};\n"
                     "\t\t\t\tSDKROOT = iphoneos;\n"
                     f"\t\t\t\tSWIFT_ACTIVE_COMPILATION_CONDITIONS = {'DEBUG' if dbg else '\"\"'};\n"
                     f"\t\t\t\tSWIFT_OPTIMIZATION_LEVEL = {'\"-Onone\"' if dbg else '\"-O\"'};\n"
                     f"\t\t\t}};\n\t\t\tname = {name};\n\t\t}};")
    return "\n".join(lines)

header = "// !$*UTF8*$!\n{\n\tarchiveVersion = 1;\n\tclasses = {\n\t};\n\tobjectVersion = 56;\n\tobjects = {\n\n"
project_obj = (f"\t\t{PROJECT} = {{\n\t\t\tisa = PBXProject;\n\t\t\tattributes = {{\n"
               f"\t\t\t\tBuildIndependentTargetsInParallel = 1;\n\t\t\t\tLastUpgradeCheck = 1600;\n"
               f"\t\t\t\tTargetAttributes = {{\n\t\t\t\t\t{TARGET} = {{\n"
               "\t\t\t\t\t\tCreatedOnToolsVersion = 16.0;\n\t\t\t\t\t};\n\t\t\t\t};\n\t\t\t};\n"
               f"\t\t\tbuildConfigurationList = {PROJECT_CONFIG_LIST};\n"
               "\t\t\tcompatibilityVersion = \"Xcode 14.0\";\n"
               "\t\t\tdevelopmentRegion = en;\n\t\t\thasScannedForEncodings = 0;\n"
               "\t\t\tknownRegions = (en, \"zh-Hans\", Base);\n"
               f"\t\t\tmainGroup = {MAIN_GROUP};\n\t\t\tproductRefGroup = {PRODUCTS_GROUP};\n"
               f"\t\t\tprojectDirPath = \"\";\n\t\t\tprojectRoot = \"\";\n\t\t\ttargets = (\n\t\t\t\t{TARGET} /* {PRODUCT_NAME} */,\n\t\t\t);\n\t\t}};\n")
proj_cfg = (f"\t\t{PROJECT_CONFIG_LIST} = {{\n\t\t\tisa = XCConfigurationList;\n"
            f"\t\t\tbuildConfigurations = (\n\t\t\t\t{PROJ_DEBUG} /* Debug */,\n"
            f"\t\t\t\t{PROJ_RELEASE} /* Release */,\n\t\t\t);\n"
            "\t\t\tdefaultConfigurationIsVisible = 0;\n"
            "\t\t\tdefaultConfigurationName = Release;\n\t\t};\n")
footer = f"\t}};\n\trootObject = {PROJECT} /* Project object */;\n}}\n"

content = (header + project_obj + "\n" + build_file_lines() + "\n" + file_ref_lines() + "\n" +
           group_lines() + "\n" + target_lines() + "\n" + proj_cfg + "\n" + config_lines() + footer)

out = os.path.join(ROOT, "VidlandApp.xcodeproj", "project.pbxproj")
with open(out, "w", encoding="utf-8") as f:
    f.write(content)
print("wrote", out, len(content), "chars")

defined = set(__import__("re").findall(r"^\t\t([0-9A-F]{24}) =", content, __import__("re").M))
referenced = set(__import__("re").findall(r"\b([0-9A-F]{24})\b", content))
print("objects", len(defined), "refs", len(referenced), "undefined", referenced - defined if referenced - defined else "none")
print("braces", content.count("{"), content.count("}"), "parens", content.count("("), content.count(")"))
