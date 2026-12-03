#!/usr/bin/env python3
"""
Generates and validates a deterministic, Xcode 15/16+ compatible Universal `.xcodeproj`
(`DailyReading.xcodeproj/project.pbxproj` + shared `DailyReading.xcscheme`) targeting
macOS 14.0+, iOS 17.0+, and iPadOS 17.0+, linking local package `Packages/DailyReadingCore`.
"""

import hashlib
import pathlib
import re

ROOT = pathlib.Path("/home/antigravity/DailyReading")


def oid(tag: str) -> str:
    return hashlib.sha1(f"DailyReading::{tag}".encode("utf-8")).hexdigest()[:24].upper()


def collect_swift_files(rel_dir: str) -> list[pathlib.Path]:
    base = ROOT / rel_dir
    return sorted(p.relative_to(ROOT) for p in base.rglob("*.swift"))


def generate() -> None:
    app_swift = collect_swift_files("App")
    unit_test_swift = collect_swift_files("Tests/DailyReadingTests")
    ui_test_swift = collect_swift_files("Tests/DailyReadingUITests")

    assert len(app_swift) >= 14, f"Expected >=14 App swift files, found {len(app_swift)}"
    assert len(unit_test_swift) >= 1
    assert len(ui_test_swift) >= 1

    proj_id = oid("Project")
    main_group_id = oid("MainGroup")
    products_group_id = oid("ProductsGroup")
    app_group_id = oid("AppGroup")
    tests_group_id = oid("TestsGroup")
    uitests_group_id = oid("UITestsGroup")

    app_target_id = oid("Target::DailyReading")
    test_target_id = oid("Target::DailyReadingTests")
    uitest_target_id = oid("Target::DailyReadingUITests")

    app_product_id = oid("Product::DailyReading.app")
    test_product_id = oid("Product::DailyReadingTests.xctest")
    uitest_product_id = oid("Product::DailyReadingUITests.xctest")

    local_pkg_ref_id = oid("LocalPkg::DailyReadingCore")
    pkg_prod_app_id = oid("PkgProd::DailyReadingCore::App")
    pkg_prod_test_id = oid("PkgProd::DailyReadingCore::Tests")

    assets_file_id = oid("File::Assets.xcassets")
    assets_build_id = oid("BuildFile::Assets.xcassets")
    entitlements_file_id = oid("File::DailyReading.entitlements")
    ck_entitlements_file_id = oid("File::DailyReading.CloudKit.entitlements")

    lines: list[str] = [
        "// !$*UTF8*$!",
        "{",
        "\tarchiveVersion = 1;",
        "\tclasses = {",
        "\t};",
        "\tobjectVersion = 56;",
        "\tobjects = {",
    ]

    # 1. PBXBuildFile
    lines.append("\n/* Begin PBXBuildFile section */")
    app_build_ids = []
    for p in app_swift:
        fid = oid(f"File::{p.as_posix()}")
        bid = oid(f"Build::{p.as_posix()}")
        app_build_ids.append(bid)
        lines.append(f"\t\t{bid} /* {p.name} in Sources */ = {{isa = PBXBuildFile; fileRef = {fid} /* {p.name} */; }};")

    lines.append(f"\t\t{assets_build_id} /* Assets.xcassets in Resources */ = {{isa = PBXBuildFile; fileRef = {assets_file_id} /* Assets.xcassets */; }};")
    pkg_build_app_id = oid("BuildPkg::DailyReadingCore::App")
    lines.append(f"\t\t{pkg_build_app_id} /* DailyReadingCore in Frameworks */ = {{isa = PBXBuildFile; productRef = {pkg_prod_app_id} /* DailyReadingCore */; }};")

    test_build_ids = []
    for p in unit_test_swift:
        fid = oid(f"File::{p.as_posix()}")
        bid = oid(f"Build::{p.as_posix()}")
        test_build_ids.append(bid)
        lines.append(f"\t\t{bid} /* {p.name} in Sources */ = {{isa = PBXBuildFile; fileRef = {fid} /* {p.name} */; }};")
    pkg_build_test_id = oid("BuildPkg::DailyReadingCore::Tests")
    lines.append(f"\t\t{pkg_build_test_id} /* DailyReadingCore in Frameworks */ = {{isa = PBXBuildFile; productRef = {pkg_prod_test_id} /* DailyReadingCore */; }};")

    uitest_build_ids = []
    for p in ui_test_swift:
        fid = oid(f"File::{p.as_posix()}")
        bid = oid(f"Build::{p.as_posix()}")
        uitest_build_ids.append(bid)
        lines.append(f"\t\t{bid} /* {p.name} in Sources */ = {{isa = PBXBuildFile; fileRef = {fid} /* {p.name} */; }};")
    lines.append("/* End PBXBuildFile section */")

    # 2. PBXContainerItemProxy & PBXTargetDependency
    proxy_test_id = oid("Proxy::Tests->App")
    dep_test_id = oid("Dep::Tests->App")
    proxy_uitest_id = oid("Proxy::UITests->App")
    dep_uitest_id = oid("Dep::UITests->App")

    lines.extend([
        "\n/* Begin PBXContainerItemProxy section */",
        f"\t\t{proxy_test_id} /* PBXContainerItemProxy */ = {{",
        "\t\t\tisa = PBXContainerItemProxy;",
        f"\t\t\tcontainerPortal = {proj_id} /* Project object */;",
        "\t\t\tproxyType = 1;",
        f"\t\t\tremoteGlobalIDString = {app_target_id};",
        "\t\t\tremoteInfo = DailyReading;",
        "\t\t};",
        f"\t\t{proxy_uitest_id} /* PBXContainerItemProxy */ = {{",
        "\t\t\tisa = PBXContainerItemProxy;",
        f"\t\t\tcontainerPortal = {proj_id} /* Project object */;",
        "\t\t\tproxyType = 1;",
        f"\t\t\tremoteGlobalIDString = {app_target_id};",
        "\t\t\tremoteInfo = DailyReading;",
        "\t\t};",
        "/* End PBXContainerItemProxy section */",
    ])

    # 3. PBXFileReference
    lines.append("\n/* Begin PBXFileReference section */")
    lines.append(f"\t\t{app_product_id} /* DailyReading.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = DailyReading.app; sourceTree = BUILT_PRODUCTS_DIR; }};")
    lines.append(f"\t\t{test_product_id} /* DailyReadingTests.xctest */ = {{isa = PBXFileReference; explicitFileType = wrapper.cfbundle; includeInIndex = 0; path = DailyReadingTests.xctest; sourceTree = BUILT_PRODUCTS_DIR; }};")
    lines.append(f"\t\t{uitest_product_id} /* DailyReadingUITests.xctest */ = {{isa = PBXFileReference; explicitFileType = wrapper.cfbundle; includeInIndex = 0; path = DailyReadingUITests.xctest; sourceTree = BUILT_PRODUCTS_DIR; }};")

    for p in app_swift + unit_test_swift + ui_test_swift:
        fid = oid(f"File::{p.as_posix()}")
        lines.append(f"\t\t{fid} /* {p.name} */ = {{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; name = \"{p.name}\"; path = \"{p.as_posix()}\"; sourceTree = \"<group>\"; }};")

    lines.append(f"\t\t{assets_file_id} /* Assets.xcassets */ = {{isa = PBXFileReference; lastKnownFileType = folder.assetcatalog; name = Assets.xcassets; path = App/Resources/Assets.xcassets; sourceTree = \"<group>\"; }};")
    lines.append(f"\t\t{entitlements_file_id} /* DailyReading.entitlements */ = {{isa = PBXFileReference; lastKnownFileType = text.plist.entitlements; name = DailyReading.entitlements; path = App/Resources/DailyReading.entitlements; sourceTree = \"<group>\"; }};")
    lines.append(f"\t\t{ck_entitlements_file_id} /* DailyReading.CloudKit.entitlements */ = {{isa = PBXFileReference; lastKnownFileType = text.plist.entitlements; name = DailyReading.CloudKit.entitlements; path = App/Resources/DailyReading.CloudKit.entitlements; sourceTree = \"<group>\"; }};")
    lines.append("/* End PBXFileReference section */")

    # 4. PBXFrameworksBuildPhase
    fw_app_id = oid("Frameworks::App")
    fw_test_id = oid("Frameworks::Tests")
    fw_uitest_id = oid("Frameworks::UITests")
    lines.extend([
        "\n/* Begin PBXFrameworksBuildPhase section */",
        f"\t\t{fw_app_id} /* Frameworks */ = {{",
        "\t\t\tisa = PBXFrameworksBuildPhase;",
        "\t\t\tbuildActionMask = 2147483647;",
        "\t\t\tfiles = (",
        f"\t\t\t\t{pkg_build_app_id} /* DailyReadingCore in Frameworks */, ",
        "\t\t\t);",
        "\t\t\trunOnlyForDeploymentPostprocessing = 0;",
        "\t\t};",
        f"\t\t{fw_test_id} /* Frameworks */ = {{",
        "\t\t\tisa = PBXFrameworksBuildPhase;",
        "\t\t\tbuildActionMask = 2147483647;",
        "\t\t\tfiles = (",
        f"\t\t\t\t{pkg_build_test_id} /* DailyReadingCore in Frameworks */, ",
        "\t\t\t);",
        "\t\t\trunOnlyForDeploymentPostprocessing = 0;",
        "\t\t};",
        f"\t\t{fw_uitest_id} /* Frameworks */ = {{",
        "\t\t\tisa = PBXFrameworksBuildPhase;",
        "\t\t\tbuildActionMask = 2147483647;",
        "\t\t\tfiles = (",
        "\t\t\t);",
        "\t\t\trunOnlyForDeploymentPostprocessing = 0;",
        "\t\t};",
        "/* End PBXFrameworksBuildPhase section */",
    ])

    # 5. PBXGroup
    app_children = ",\n".join(
        [f"\t\t\t\t{oid(f'File::{p.as_posix()}')} /* {p.name} */" for p in app_swift]
        + [
            f"\t\t\t\t{assets_file_id} /* Assets.xcassets */",
            f"\t\t\t\t{entitlements_file_id} /* DailyReading.entitlements */",
            f"\t\t\t\t{ck_entitlements_file_id} /* DailyReading.CloudKit.entitlements */",
        ]
    )
    test_children = ",\n".join([f"\t\t\t\t{oid(f'File::{p.as_posix()}')} /* {p.name} */" for p in unit_test_swift])
    uitest_children = ",\n".join([f"\t\t\t\t{oid(f'File::{p.as_posix()}')} /* {p.name} */" for p in ui_test_swift])

    lines.extend([
        "\n/* Begin PBXGroup section */",
        f"\t\t{main_group_id} = {{",
        "\t\t\tisa = PBXGroup;",
        "\t\t\tchildren = (",
        f"\t\t\t\t{app_group_id} /* App */,",
        f"\t\t\t\t{tests_group_id} /* DailyReadingTests */,",
        f"\t\t\t\t{uitests_group_id} /* DailyReadingUITests */,",
        f"\t\t\t\t{products_group_id} /* Products */,",
        "\t\t\t);",
        "\t\t\tsourceTree = \"<group>\";",
        "\t\t};",
        f"\t\t{products_group_id} /* Products */ = {{",
        "\t\t\tisa = PBXGroup;",
        "\t\t\tchildren = (",
        f"\t\t\t\t{app_product_id} /* DailyReading.app */,",
        f"\t\t\t\t{test_product_id} /* DailyReadingTests.xctest */,",
        f"\t\t\t\t{uitest_product_id} /* DailyReadingUITests.xctest */,",
        "\t\t\t);",
        "\t\t\tname = Products;",
        "\t\t\tsourceTree = \"<group>\";",
        "\t\t};",
        f"\t\t{app_group_id} /* App */ = {{",
        "\t\t\tisa = PBXGroup;",
        "\t\t\tchildren = (",
        app_children + ",",
        "\t\t\t);",
        "\t\t\tname = App;",
        "\t\t\tsourceTree = \"<group>\";",
        "\t\t};",
        f"\t\t{tests_group_id} /* DailyReadingTests */ = {{",
        "\t\t\tisa = PBXGroup;",
        "\t\t\tchildren = (",
        test_children + ",",
        "\t\t\t);",
        "\t\t\tname = DailyReadingTests;",
        "\t\t\tsourceTree = \"<group>\";",
        "\t\t};",
        f"\t\t{uitests_group_id} /* DailyReadingUITests */ = {{",
        "\t\t\tisa = PBXGroup;",
        "\t\t\tchildren = (",
        uitest_children + ",",
        "\t\t\t);",
        "\t\t\tname = DailyReadingUITests;",
        "\t\t\tsourceTree = \"<group>\";",
        "\t\t};",
        "/* End PBXGroup section */",
    ])

    # 6. PBXNativeTarget
    res_app_id = oid("Resources::App")
    res_test_id = oid("Resources::Tests")
    res_uitest_id = oid("Resources::UITests")
    src_app_id = oid("Sources::App")
    src_test_id = oid("Sources::Tests")
    src_uitest_id = oid("Sources::UITests")

    cfg_list_proj_id = oid("CfgList::Project")
    cfg_list_app_id = oid("CfgList::App")
    cfg_list_test_id = oid("CfgList::Tests")
    cfg_list_uitest_id = oid("CfgList::UITests")

    lines.extend([
        "\n/* Begin PBXNativeTarget section */",
        f"\t\t{app_target_id} /* DailyReading */ = {{",
        "\t\t\tisa = PBXNativeTarget;",
        f"\t\t\tbuildConfigurationList = {cfg_list_app_id} /* Build configuration list for PBXNativeTarget \"DailyReading\" */;",
        "\t\t\tbuildPhases = (",
        f"\t\t\t\t{src_app_id} /* Sources */,",
        f"\t\t\t\t{fw_app_id} /* Frameworks */,",
        f"\t\t\t\t{res_app_id} /* Resources */,",
        "\t\t\t);",
        "\t\t\tbuildRules = (",
        "\t\t\t);",
        "\t\t\tdependencies = (",
        "\t\t\t);",
        "\t\t\tname = DailyReading;",
        "\t\t\tpackageProductDependencies = (",
        f"\t\t\t\t{pkg_prod_app_id} /* DailyReadingCore */,",
        "\t\t\t);",
        "\t\t\tproductName = DailyReading;",
        f"\t\t\tproductReference = {app_product_id} /* DailyReading.app */;",
        "\t\t\tproductType = \"com.apple.product-type.application\";",
        "\t\t};",
        f"\t\t{test_target_id} /* DailyReadingTests */ = {{",
        "\t\t\tisa = PBXNativeTarget;",
        f"\t\t\tbuildConfigurationList = {cfg_list_test_id} /* Build configuration list for PBXNativeTarget \"DailyReadingTests\" */;",
        "\t\t\tbuildPhases = (",
        f"\t\t\t\t{src_test_id} /* Sources */,",
        f"\t\t\t\t{fw_test_id} /* Frameworks */,",
        f"\t\t\t\t{res_test_id} /* Resources */,",
        "\t\t\t);",
        "\t\t\tbuildRules = (",
        "\t\t\t);",
        "\t\t\tdependencies = (",
        f"\t\t\t\t{dep_test_id} /* PBXTargetDependency */,",
        "\t\t\t);",
        "\t\t\tname = DailyReadingTests;",
        "\t\t\tpackageProductDependencies = (",
        f"\t\t\t\t{pkg_prod_test_id} /* DailyReadingCore */,",
        "\t\t\t);",
        "\t\t\tproductName = DailyReadingTests;",
        f"\t\t\tproductReference = {test_product_id} /* DailyReadingTests.xctest */;",
        "\t\t\tproductType = \"com.apple.product-type.bundle.unit-test\";",
        "\t\t};",
        f"\t\t{uitest_target_id} /* DailyReadingUITests */ = {{",
        "\t\t\tisa = PBXNativeTarget;",
        f"\t\t\tbuildConfigurationList = {cfg_list_uitest_id} /* Build configuration list for PBXNativeTarget \"DailyReadingUITests\" */;",
        "\t\t\tbuildPhases = (",
        f"\t\t\t\t{src_uitest_id} /* Sources */,",
        f"\t\t\t\t{fw_uitest_id} /* Frameworks */,",
        f"\t\t\t\t{res_uitest_id} /* Resources */,",
        "\t\t\t);",
        "\t\t\tbuildRules = (",
        "\t\t\t);",
        "\t\t\tdependencies = (",
        f"\t\t\t\t{dep_uitest_id} /* PBXTargetDependency */,",
        "\t\t\t);",
        "\t\t\tname = DailyReadingUITests;",
        "\t\t\tproductName = DailyReadingUITests;",
        f"\t\t\tproductReference = {uitest_product_id} /* DailyReadingUITests.xctest */;",
        "\t\t\tproductType = \"com.apple.product-type.bundle.ui-testing\";",
        "\t\t};",
        "/* End PBXNativeTarget section */",
    ])

    # 7. PBXProject
    lines.extend([
        "\n/* Begin PBXProject section */",
        f"\t\t{proj_id} /* Project object */ = {{",
        "\t\t\tisa = PBXProject;",
        "\t\t\tattributes = {",
        "\t\t\t\tBuildIndependentTargetsInParallel = 1;",
        "\t\t\t\tLastSwiftUpdateCheck = 1600;",
        "\t\t\t\tLastUpgradeCheck = 1600;",
        "\t\t\t\tTargetAttributes = {",
        f"\t\t\t\t\t{app_target_id} = {{CreatedOnToolsVersion = 15.0; }};",
        f"\t\t\t\t\t{test_target_id} = {{CreatedOnToolsVersion = 15.0; TestTargetID = {app_target_id}; }};",
        f"\t\t\t\t\t{uitest_target_id} = {{CreatedOnToolsVersion = 15.0; TestTargetID = {app_target_id}; }};",
        "\t\t\t\t};",
        "\t\t\t};",
        f"\t\t\tbuildConfigurationList = {cfg_list_proj_id} /* Build configuration list for PBXProject \"DailyReading\" */;",
        "\t\t\tcompatibilityVersion = \"Xcode 14.0\";",
        "\t\t\tdevelopmentRegion = en;",
        "\t\t\thasScannedForEncodings = 0;",
        "\t\t\tknownRegions = (",
        "\t\t\t\ten,",
        "\t\t\t\tBase,",
        "\t\t\t);",
        f"\t\t\tmainGroup = {main_group_id};",
        "\t\t\tpackageReferences = (",
        f"\t\t\t\t{local_pkg_ref_id} /* XCLocalSwiftPackageReference \"Packages/DailyReadingCore\" */,",
        "\t\t\t);",
        f"\t\t\tproductRefGroup = {products_group_id} /* Products */;",
        "\t\t\tprojectDirPath = \"\";",
        "\t\t\tprojectRoot = \"\";",
        "\t\t\ttargets = (",
        f"\t\t\t\t{app_target_id} /* DailyReading */,",
        f"\t\t\t\t{test_target_id} /* DailyReadingTests */,",
        f"\t\t\t\t{uitest_target_id} /* DailyReadingUITests */,",
        "\t\t\t);",
        "\t\t};",
        "/* End PBXProject section */",
    ])

    # 8. PBXResourcesBuildPhase
    lines.extend([
        "\n/* Begin PBXResourcesBuildPhase section */",
        f"\t\t{res_app_id} /* Resources */ = {{",
        "\t\t\tisa = PBXResourcesBuildPhase;",
        "\t\t\tbuildActionMask = 2147483647;",
        "\t\t\tfiles = (",
        f"\t\t\t\t{assets_build_id} /* Assets.xcassets in Resources */,",
        "\t\t\t);",
        "\t\t\trunOnlyForDeploymentPostprocessing = 0;",
        "\t\t};",
        f"\t\t{res_test_id} /* Resources */ = {{",
        "\t\t\tisa = PBXResourcesBuildPhase;",
        "\t\t\tbuildActionMask = 2147483647;",
        "\t\t\tfiles = (",
        "\t\t\t);",
        "\t\t\trunOnlyForDeploymentPostprocessing = 0;",
        "\t\t};",
        f"\t\t{res_uitest_id} /* Resources */ = {{",
        "\t\t\tisa = PBXResourcesBuildPhase;",
        "\t\t\tbuildActionMask = 2147483647;",
        "\t\t\tfiles = (",
        "\t\t\t);",
        "\t\t\trunOnlyForDeploymentPostprocessing = 0;",
        "\t\t};",
        "/* End PBXResourcesBuildPhase section */",
    ])

    # 9. PBXSourcesBuildPhase
    app_src_entries = ",\n".join([f"\t\t\t\t{bid}" for bid in app_build_ids])
    test_src_entries = ",\n".join([f"\t\t\t\t{bid}" for bid in test_build_ids])
    uitest_src_entries = ",\n".join([f"\t\t\t\t{bid}" for bid in uitest_build_ids])

    lines.extend([
        "\n/* Begin PBXSourcesBuildPhase section */",
        f"\t\t{src_app_id} /* Sources */ = {{",
        "\t\t\tisa = PBXSourcesBuildPhase;",
        "\t\t\tbuildActionMask = 2147483647;",
        "\t\t\tfiles = (",
        app_src_entries + ",",
        "\t\t\t);",
        "\t\t\trunOnlyForDeploymentPostprocessing = 0;",
        "\t\t};",
        f"\t\t{src_test_id} /* Sources */ = {{",
        "\t\t\tisa = PBXSourcesBuildPhase;",
        "\t\t\tbuildActionMask = 2147483647;",
        "\t\t\tfiles = (",
        test_src_entries + ",",
        "\t\t\t);",
        "\t\t\trunOnlyForDeploymentPostprocessing = 0;",
        "\t\t};",
        f"\t\t{src_uitest_id} /* Sources */ = {{",
        "\t\t\tisa = PBXSourcesBuildPhase;",
        "\t\t\tbuildActionMask = 2147483647;",
        "\t\t\tfiles = (",
        uitest_src_entries + ",",
        "\t\t\t);",
        "\t\t\trunOnlyForDeploymentPostprocessing = 0;",
        "\t\t};",
        "/* End PBXSourcesBuildPhase section */",
    ])

    # 10. PBXTargetDependency
    lines.extend([
        "\n/* Begin PBXTargetDependency section */",
        f"\t\t{dep_test_id} /* PBXTargetDependency */ = {{",
        "\t\t\tisa = PBXTargetDependency;",
        f"\t\t\ttarget = {app_target_id} /* DailyReading */;",
        f"\t\t\ttargetProxy = {proxy_test_id} /* PBXContainerItemProxy */;",
        "\t\t};",
        f"\t\t{dep_uitest_id} /* PBXTargetDependency */ = {{",
        "\t\t\tisa = PBXTargetDependency;",
        f"\t\t\ttarget = {app_target_id} /* DailyReading */;",
        f"\t\t\ttargetProxy = {proxy_uitest_id} /* PBXContainerItemProxy */;",
        "\t\t};",
        "/* End PBXTargetDependency section */",
    ])

    # 11. XCBuildConfiguration & XCConfigurationList
    proj_dbg_id = oid("Cfg::Project::Debug")
    proj_rel_id = oid("Cfg::Project::Release")
    app_dbg_id = oid("Cfg::App::Debug")
    app_rel_id = oid("Cfg::App::Release")
    test_dbg_id = oid("Cfg::Tests::Debug")
    test_rel_id = oid("Cfg::Tests::Release")
    uitest_dbg_id = oid("Cfg::UITests::Debug")
    uitest_rel_id = oid("Cfg::UITests::Release")

    def proj_cfg(cid: str, name: str, is_debug: bool) -> str:
        opt = "0" if is_debug else "s"
        comp_mode = "singlefile" if is_debug else "wholemodule"
        extra = '\n\t\t\t\tONLY_ACTIVE_ARCH = YES;\n\t\t\t\tSWIFT_ACTIVE_COMPILATION_CONDITIONS = "DEBUG $(inherited)";\n\t\t\t\tENABLE_TESTABILITY = YES;' if is_debug else '\n\t\t\t\tONLY_ACTIVE_ARCH = NO;'
        return f"""\t\t{cid} /* {name} */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
\t\t\t\tALWAYS_SEARCH_USER_PATHS = NO;
\t\t\t\tARCHS = "$(ARCHS_STANDARD)";
\t\t\t\tCLANG_ENABLE_MODULES = YES;
\t\t\t\tCLANG_ENABLE_OBJC_ARC = YES;
\t\t\t\tCODE_SIGN_STYLE = Automatic;
\t\t\t\tCURRENT_PROJECT_VERSION = 1;
\t\t\t\tENABLE_USER_SCRIPT_SANDBOXING = YES;
\t\t\t\tGCC_OPTIMIZATION_LEVEL = {opt};
\t\t\t\tIPHONEOS_DEPLOYMENT_TARGET = 17.0;
\t\t\t\tMACOSX_DEPLOYMENT_TARGET = 14.0;
\t\t\t\tMARKETING_VERSION = 1.0.0;
\t\t\t\tSWIFT_COMPILATION_MODE = {comp_mode};
\t\t\t\tSWIFT_VERSION = 5.0;{extra}
\t\t\t}};
\t\t\tname = {name};
\t\t}};"""

    def app_cfg(cid: str, name: str) -> str:
        return f"""\t\t{cid} /* {name} */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
\t\t\t\tASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;
\t\t\t\tASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME = AccentColor;
\t\t\t\tCODE_SIGN_ENTITLEMENTS = App/Resources/DailyReading.entitlements;
\t\t\t\tCODE_SIGN_IDENTITY = "-";
\t\t\t\tCODE_SIGN_STYLE = Automatic;
\t\t\t\tENABLE_PREVIEWS = YES;
\t\t\t\tGENERATE_INFOPLIST_FILE = YES;
\t\t\t\tINFOPLIST_KEY_CFBundleDisplayName = "Daily Reading";
\t\t\t\tINFOPLIST_KEY_LSApplicationCategoryType = "public.app-category.education";
\t\t\t\tINFOPLIST_KEY_UILaunchScreen_Generation = YES;
\t\t\t\tINFOPLIST_KEY_UISupportedInterfaceOrientations_iPad = "UIInterfaceOrientationPortrait UIInterfaceOrientationPortraitUpsideDown UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight";
\t\t\t\tINFOPLIST_KEY_UISupportedInterfaceOrientations_iPhone = "UIInterfaceOrientationPortrait UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight";
\t\t\t\tIPHONEOS_DEPLOYMENT_TARGET = 17.0;
\t\t\t\tLD_RUNPATH_SEARCH_PATHS = "@executable_path/Frameworks";
\t\t\t\t"LD_RUNPATH_SEARCH_PATHS[sdk=macosx*]" = "@executable_path/../Frameworks";
\t\t\t\tMACOSX_DEPLOYMENT_TARGET = 14.0;
\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = com.dailyreading.app;
\t\t\t\tPRODUCT_NAME = "$(TARGET_NAME)";
\t\t\t\tREGISTER_APP_GROUPS = YES;
\t\t\t\tSDKROOT = auto;
\t\t\t\tSUPPORTED_PLATFORMS = "iphoneos iphonesimulator macosx";
\t\t\t\tSWIFT_EMIT_LOC_STRINGS = YES;
\t\t\t\tTARGETED_DEVICE_FAMILY = "1,2";
\t\t\t}};
\t\t\tname = {name};
\t\t}};"""

    def test_cfg(cid: str, name: str) -> str:
        return f"""\t\t{cid} /* {name} */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
\t\t\t\tBUNDLE_LOADER = "$(TEST_HOST)";
\t\t\t\tCODE_SIGN_STYLE = Automatic;
\t\t\t\tGENERATE_INFOPLIST_FILE = YES;
\t\t\t\tIPHONEOS_DEPLOYMENT_TARGET = 17.0;
\t\t\t\tMACOSX_DEPLOYMENT_TARGET = 14.0;
\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = com.dailyreading.app.tests;
\t\t\t\tPRODUCT_NAME = "$(TARGET_NAME)";
\t\t\t\tSDKROOT = auto;
\t\t\t\tSUPPORTED_PLATFORMS = "iphoneos iphonesimulator macosx";
\t\t\t\tTARGETED_DEVICE_FAMILY = "1,2";
\t\t\t\tTEST_HOST = "$(BUILT_PRODUCTS_DIR)/DailyReading.app/$(BUNDLE_EXECUTABLE_FOLDER_PATH)/DailyReading";
\t\t\t}};
\t\t\tname = {name};
\t\t}};"""

    def uitest_cfg(cid: str, name: str) -> str:
        return f"""\t\t{cid} /* {name} */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
\t\t\t\tCODE_SIGN_STYLE = Automatic;
\t\t\t\tGENERATE_INFOPLIST_FILE = YES;
\t\t\t\tIPHONEOS_DEPLOYMENT_TARGET = 17.0;
\t\t\t\tMACOSX_DEPLOYMENT_TARGET = 14.0;
\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = com.dailyreading.app.uitests;
\t\t\t\tPRODUCT_NAME = "$(TARGET_NAME)";
\t\t\t\tSDKROOT = auto;
\t\t\t\tSUPPORTED_PLATFORMS = "iphoneos iphonesimulator macosx";
\t\t\t\tTARGETED_DEVICE_FAMILY = "1,2";
\t\t\t\tTEST_TARGET_NAME = DailyReading;
\t\t\t}};
\t\t\tname = {name};
\t\t}};"""

    lines.extend([
        "\n/* Begin XCBuildConfiguration section */",
        proj_cfg(proj_dbg_id, "Debug", True),
        proj_cfg(proj_rel_id, "Release", False),
        app_cfg(app_dbg_id, "Debug"),
        app_cfg(app_rel_id, "Release"),
        test_cfg(test_dbg_id, "Debug"),
        test_cfg(test_rel_id, "Release"),
        uitest_cfg(uitest_dbg_id, "Debug"),
        uitest_cfg(uitest_rel_id, "Release"),
        "/* End XCBuildConfiguration section */",
    ])

    def cfg_list(clid: str, comment: str, dbg: str, rel: str) -> str:
        return f"""\t\t{clid} /* {comment} */ = {{
\t\t\tisa = XCConfigurationList;
\t\t\tbuildConfigurations = (
\t\t\t\t{dbg} /* Debug */,
\t\t\t\t{rel} /* Release */,
\t\t\t);
\t\t\tdefaultConfigurationIsVisible = 0;
\t\t\tdefaultConfigurationName = Release;
\t\t}};"""

    lines.extend([
        "\n/* Begin XCConfigurationList section */",
        cfg_list(cfg_list_proj_id, "Build configuration list for PBXProject \"DailyReading\"", proj_dbg_id, proj_rel_id),
        cfg_list(cfg_list_app_id, "Build configuration list for PBXNativeTarget \"DailyReading\"", app_dbg_id, app_rel_id),
        cfg_list(cfg_list_test_id, "Build configuration list for PBXNativeTarget \"DailyReadingTests\"", test_dbg_id, test_rel_id),
        cfg_list(cfg_list_uitest_id, "Build configuration list for PBXNativeTarget \"DailyReadingUITests\"", uitest_dbg_id, uitest_rel_id),
        "/* End XCConfigurationList section */",
    ])

    # 12. XCLocalSwiftPackageReference & XCSwiftPackageProductDependency
    lines.extend([
        "\n/* Begin XCLocalSwiftPackageReference section */",
        f"\t\t{local_pkg_ref_id} /* XCLocalSwiftPackageReference \"Packages/DailyReadingCore\" */ = {{",
        "\t\t\tisa = XCLocalSwiftPackageReference;",
        "\t\t\trelativePath = Packages/DailyReadingCore;",
        "\t\t};",
        "/* End XCLocalSwiftPackageReference section */",
        "\n/* Begin XCSwiftPackageProductDependency section */",
        f"\t\t{pkg_prod_app_id} /* DailyReadingCore */ = {{",
        "\t\t\tisa = XCSwiftPackageProductDependency;",
        f"\t\t\tpackage = {local_pkg_ref_id} /* XCLocalSwiftPackageReference \"Packages/DailyReadingCore\" */;",
        "\t\t\tproductName = DailyReadingCore;",
        "\t\t};",
        f"\t\t{pkg_prod_test_id} /* DailyReadingCore */ = {{",
        "\t\t\tisa = XCSwiftPackageProductDependency;",
        f"\t\t\tpackage = {local_pkg_ref_id} /* XCLocalSwiftPackageReference \"Packages/DailyReadingCore\" */;",
        "\t\t\tproductName = DailyReadingCore;",
        "\t\t};",
        "/* End XCSwiftPackageProductDependency section */",
        "\t};",
        f"\trootObject = {proj_id} /* Project object */;",
        "}",
    ])

    pbx_text = "\n".join(lines) + "\n"

    # Strict pbxproj structural validation
    assert pbx_text.count("{") == pbx_text.count("}"), "Unbalanced curly braces in project.pbxproj!"
    assert pbx_text.count("(") == pbx_text.count(")"), "Unbalanced parentheses in project.pbxproj!"
    defined_ids = set(re.findall(r"^\t\t([0-9A-F]{24})\b", pbx_text, flags=re.MULTILINE))
    referenced_ids = set(re.findall(r"\b([0-9A-F]{24})\b", pbx_text))
    dangling = referenced_ids - defined_ids
    assert not dangling, f"Dangling object IDs in project.pbxproj: {dangling}"

    xcodeproj_dir = ROOT / "DailyReading.xcodeproj"
    xcodeproj_dir.mkdir(parents=True, exist_ok=True)
    (xcodeproj_dir / "project.pbxproj").write_text(pbx_text, encoding="utf-8")

    ws_dir = xcodeproj_dir / "project.xcworkspace"
    ws_dir.mkdir(parents=True, exist_ok=True)
    (ws_dir / "contents.xcworkspacedata").write_text(
        '<?xml version="1.0" encoding="UTF-8"?>\n'
        '<Workspace version = "1.0">\n'
        '   <FileRef location = "self:">\n'
        '   </FileRef>\n'
        '</Workspace>\n',
        encoding="utf-8",
    )

    scheme_dir = xcodeproj_dir / "xcshareddata" / "xcschemes"
    scheme_dir.mkdir(parents=True, exist_ok=True)
    (scheme_dir / "DailyReading.xcscheme").write_text(
        f"""<?xml version="1.0" encoding="UTF-8"?>
<Scheme
   LastUpgradeVersion = "1600"
   version = "1.7">
   <BuildAction
      parallelizeBuildables = "YES"
      buildImplicitDependencies = "YES">
      <BuildActionEntries>
         <BuildActionEntry
            buildForTesting = "YES"
            buildForRunning = "YES"
            buildForProfiling = "YES"
            buildForArchiving = "YES"
            buildForAnalyzing = "YES">
            <BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "{app_target_id}"
               BuildableName = "DailyReading.app"
               BlueprintName = "DailyReading"
               ReferencedContainer = "container:DailyReading.xcodeproj">
            </BuildableReference>
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <TestAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      shouldUseLaunchSchemeArgsEnv = "YES">
      <Testables>
         <TestableReference
            skipped = "NO"
            parallelizable = "YES">
            <BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "{test_target_id}"
               BuildableName = "DailyReadingTests.xctest"
               BlueprintName = "DailyReadingTests"
               ReferencedContainer = "container:DailyReading.xcodeproj">
            </BuildableReference>
         </TestableReference>
         <TestableReference
            skipped = "NO">
            <BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "{uitest_target_id}"
               BuildableName = "DailyReadingUITests.xctest"
               BlueprintName = "DailyReadingUITests"
               ReferencedContainer = "container:DailyReading.xcodeproj">
            </BuildableReference>
         </TestableReference>
      </Testables>
   </TestAction>
   <LaunchAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      launchStyle = "0"
      useCustomWorkingDirectory = "NO"
      ignoresPersistentStateOnLaunch = "NO"
      debugDocumentVersioning = "YES"
      debugServiceExtension = "internal"
      allowLocationSimulation = "YES">
      <BuildableProductRunnable
         runnableDebuggingMode = "0">
         <BuildableReference
            BuildableIdentifier = "primary"
            BlueprintIdentifier = "{app_target_id}"
            BuildableName = "DailyReading.app"
            BlueprintName = "DailyReading"
            ReferencedContainer = "container:DailyReading.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </LaunchAction>
   <ArchiveAction
      buildConfiguration = "Release"
      revealArchiveInOrganizer = "YES">
   </ArchiveAction>
</Scheme>
""",
        encoding="utf-8",
    )

    print(
        f"Generated & validated DailyReading.xcodeproj: "
        f"{len(defined_ids)} objects, 0 dangling refs, "
        f"{len(app_swift)} app Swift files, {len(unit_test_swift)} unit test files, {len(ui_test_swift)} UI test files."
    )


if __name__ == "__main__":
    generate()
