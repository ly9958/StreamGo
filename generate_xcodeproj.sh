#!/usr/bin/env zsh
# ============================================================
#  StreamGo Xcode Project Generator
#  Creates a valid .xcodeproj from the source directory.
#
#  This script generates the project.pbxproj file needed
#  to build the app with xcodebuild.
# ============================================================

set -euo pipefail

PROJECT_NAME="StreamGo"
BUNDLE_ID="com.streamgo.player"
DEPLOYMENT_TARGET="14.0"
SWIFT_VERSION="5.0"
PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
XCODEPROJ="${PROJECT_DIR}/${PROJECT_NAME}.xcodeproj"

echo "Generating Xcode project: ${XCODEPROJ}"

# Collect all Swift source files
SWIFT_FILES=()
while IFS= read -r file; do
    SWIFT_FILES+=("$file")
done < <(find "${PROJECT_DIR}/${PROJECT_NAME}" -name "*.swift" -type f | sort)

if [[ ${#SWIFT_FILES[@]} -eq 0 ]]; then
    echo "ERROR: No Swift source files found in ${PROJECT_DIR}/${PROJECT_NAME}/"
    exit 1
fi

echo "Found ${#SWIFT_FILES[@]} Swift source files"

# Generate UUIDs
uuid() {
    uuidgen | tr '[:lower:]' '[:upper:]' | tr -d '-'
}

# Fixed UUIDs for well-known references
PROJECT_OBJ_ID="A00000000000000000000001"
MAIN_GROUP_ID="A00000000000000000000002"
SOURCES_GROUP_ID="A00000000000000000000003"
RESOURCES_GROUP_ID="A00000000000000000000004"
APPDIR_GROUP_ID="A00000000000000000000005"
PRODUCTS_GROUP_ID="A00000000000000000000006"
BUILD_CONFIG_LIST_ID="A00000000000000000000007"
DEBUG_CONFIG_ID="A00000000000000000000008"
RELEASE_CONFIG_ID="A00000000000000000000009"
TARGET_OBJ_ID="A0000000000000000000000A"
PRODUCT_REF_ID="A0000000000000000000000B"
TARGET_BUILD_CONFIG_LIST_ID="A0000000000000000000000C"
TARGET_DEBUG_CONFIG_ID="A0000000000000000000000D"
TARGET_RELEASE_CONFIG_ID="A0000000000000000000000E"
SOURCES_PHASE_ID="A0000000000000000000000F"
RESOURCES_PHASE_ID="A00000000000000000000010"
FRAMEWORKS_PHASE_ID="A00000000000000000000011"
INFOPLIST_REF_ID="A00000000000000000000012"
ASSETS_REF_ID="A00000000000000000000013"
ASSETS_BUILD_ID="B00000000000000000000002"

# Generate file reference IDs
declare -A FILE_REF_IDS
declare -A BUILD_FILE_IDS
counter=0
for f in "${SWIFT_FILES[@]}"; do
    fid=$(printf "F%025d" "$counter")
    FILE_REF_IDS["$f"]="$fid"
    BUILD_FILE_IDS["$f"]=$(printf "B%025d" "$counter")
    ((counter++))
done

# Info.plist reference
INFOPLIST_FILE="${PROJECT_DIR}/${PROJECT_NAME}/Resources/Info.plist"

# Structure groups
APP_GROUP_ID=$(printf "G%025d" 0)
MODELS_GROUP_ID=$(printf "G%025d" 1)
VIEWS_GROUP_ID=$(printf "G%025d" 2)
SERVICES_GROUP_ID=$(printf "G%025d" 3)

# Create project.pbxproj
PBXPROJ="${XCODEPROJ}/project.pbxproj"
mkdir -p "${XCODEPROJ}"
mkdir -p "${XCODEPROJ}/project.xcworkspace"

# ── Write contents.xcworkspacedata ──────────────────────
cat > "${XCODEPROJ}/project.xcworkspace/contents.xcworkspacedata" << 'WORKSPACEEOF'
<?xml version="1.0" encoding="UTF-8"?>
<Workspace version="1.0">
   <FileRef location="self:">
   </FileRef>
</Workspace>
WORKSPACEEOF

# ── Begin project.pbxproj ──────────────────────────────
exec 3>"$PBXPROJ"

write() { echo "$1" >&3; }

write "// !\$*UTF8*\$!"
write "{"
write "	archiveVersion = 1;"
write "	classes = {"
write "	};"
write "	objectVersion = 56;"
write "	objects = {"

# ── Files section ──────────────────────────────────────
write ""
write "/* Begin PBXBuildFile section */"

for f in "${SWIFT_FILES[@]}"; do
    bid="${BUILD_FILE_IDS[$f]}"
    fid="${FILE_REF_IDS[$f]}"
    write "		${bid} /* $(basename "$f") in Sources */ = {isa = PBXBuildFile; fileRef = ${fid} /* $(basename "$f") */; };"
done

# Info.plist build file
write "		B000000000000000000000001 /* Info.plist in Resources */ = {isa = PBXBuildFile; fileRef = ${INFOPLIST_REF_ID} /* Info.plist */; };"
write "		${ASSETS_BUILD_ID} /* Assets.xcassets in Resources */ = {isa = PBXBuildFile; fileRef = ${ASSETS_REF_ID} /* Assets.xcassets */; };"

write "/* End PBXBuildFile section */"
write ""

# ── File References section ────────────────────────────
write "/* Begin PBXFileReference section */"

for f in "${SWIFT_FILES[@]}"; do
    fid="${FILE_REF_IDS[$f]}"
    filename=$(basename "$f")
    write "		${fid} /* ${filename} */ = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = ${filename}; sourceTree = \"<group>\"; };"
done

# Info.plist file reference
write "		${INFOPLIST_REF_ID} /* Info.plist */ = {isa = PBXFileReference; lastKnownFileType = text.plist.xml; path = Info.plist; sourceTree = \"<group>\"; };"
write "		${ASSETS_REF_ID} /* Assets.xcassets */ = {isa = PBXFileReference; lastKnownFileType = folder.assetcatalog; path = Assets.xcassets; sourceTree = \"<group>\"; };"
write "		${PRODUCT_REF_ID} /* ${PROJECT_NAME}.app */ = {isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = ${PROJECT_NAME}.app; sourceTree = BUILT_PRODUCTS_DIR; };"

write "/* End PBXFileReference section */"
write ""

# ── Groups section ─────────────────────────────────────
write "/* Begin PBXGroup section */"

# Root group
write "		${MAIN_GROUP_ID} = {"
write "			isa = PBXGroup;"
write "			children = ("
write "				${APPDIR_GROUP_ID} /* ${PROJECT_NAME} */,"
write "				${PRODUCTS_GROUP_ID} /* Products */,"
write "			);"
write "			sourceTree = \"<group>\";"
write "		};"

# App source group
write "		${APPDIR_GROUP_ID} = {"
write "			isa = PBXGroup;"
write "			children = ("

# Subgroups: App, Models, Views, Services, Resources
write "				${APP_GROUP_ID} /* App */,"
write "				${MODELS_GROUP_ID} /* Models */,"
write "				${VIEWS_GROUP_ID} /* Views */,"
write "				${SERVICES_GROUP_ID} /* Services */,"
write "				${RESOURCES_GROUP_ID} /* Resources */,"
write "			);"
write "			path = ${PROJECT_NAME};"
write "			sourceTree = \"<group>\";"
write "		};"

# Subgroups with their files
for group_info in \
    "${APP_GROUP_ID}|App|${PROJECT_DIR}/${PROJECT_NAME}/App" \
    "${MODELS_GROUP_ID}|Models|${PROJECT_DIR}/${PROJECT_NAME}/Models" \
    "${VIEWS_GROUP_ID}|Views|${PROJECT_DIR}/${PROJECT_NAME}/Views" \
    "${SERVICES_GROUP_ID}|Services|${PROJECT_DIR}/${PROJECT_NAME}/Services"; do

    IFS='|' read -r group_id group_name group_path <<< "$group_info"
    write "		${group_id} = {"
    write "			isa = PBXGroup;"
    write "			children = ("

    for f in "${SWIFT_FILES[@]}"; do
        f_dir=$(dirname "$f")
        if [[ "$f_dir" == "$group_path" ]]; then
            fid="${FILE_REF_IDS[$f]}"
            write "				${fid} /* $(basename "$f") */,"
        fi
    done

    write "			);"
    write "			path = ${group_name};"
    write "			sourceTree = \"<group>\";"
    write "		};"
done

# Resources group
write "		${RESOURCES_GROUP_ID} = {"
write "			isa = PBXGroup;"
write "			children = ("
write "				${INFOPLIST_REF_ID} /* Info.plist */,"
write "				${ASSETS_REF_ID} /* Assets.xcassets */,"
write "			);"
write "			path = Resources;"
write "			sourceTree = \"<group>\";"
write "		};"

# Products group
write "		${PRODUCTS_GROUP_ID} = {"
write "			isa = PBXGroup;"
write "			children = ("
write "				${PRODUCT_REF_ID} /* ${PROJECT_NAME}.app */,"
write "			);"
write "			name = Products;"
write "			sourceTree = \"<group>\";"
write "		};"

write "/* End PBXGroup section */"
write ""

# ── Native Target ──────────────────────────────────────
write "/* Begin PBXNativeTarget section */"
write "		${TARGET_OBJ_ID} /* ${PROJECT_NAME} */ = {"
write "			isa = PBXNativeTarget;"
write "			buildConfigurationList = ${TARGET_BUILD_CONFIG_LIST_ID} /* Build configuration list for PBXNativeTarget \"${PROJECT_NAME}\" */;"
write "			buildPhases = ("
write "				${SOURCES_PHASE_ID} /* Sources */,"
write "				${FRAMEWORKS_PHASE_ID} /* Frameworks */,"
write "				${RESOURCES_PHASE_ID} /* Resources */,"
write "			);"
write "			buildRules = ("
write "			);"
write "			dependencies = ("
write "			);"
write "			name = ${PROJECT_NAME};"
write "			productName = ${PROJECT_NAME};"
write "			productReference = ${PRODUCT_REF_ID} /* ${PROJECT_NAME}.app */;"
write "			productType = \"com.apple.product-type.application\";"
write "		};"
write "/* End PBXNativeTarget section */"
write ""

# ── Project Object ─────────────────────────────────────
write "/* Begin PBXProject section */"
write "		${PROJECT_OBJ_ID} /* Project object */ = {"
write "			isa = PBXProject;"
write "			attributes = {"
write "				BuildIndependentTargetsInParallel = 1;"
write "				LastSwiftUpdateCheck = 1500;"
write "				LastUpgradeCheck = 1500;"
write "				TargetAttributes = {"
write "					${TARGET_OBJ_ID} = {"
write "						CreatedOnToolsVersion = 15.0;"
write "					};"
write "				};"
write "			};"
write "			buildConfigurationList = ${BUILD_CONFIG_LIST_ID} /* Build configuration list for PBXProject */;"
write "			compatibilityVersion = \"Xcode 14.0\";"
write "			developmentRegion = \"zh-Hans\";"
write "			hasScannedForEncodings = 0;"
write "			knownRegions = ("
write "				en,"
write "				Base,"
write "				\"zh-Hans\","
write "			);"
write "			mainGroup = ${MAIN_GROUP_ID};"
write "			productRefGroup = ${PRODUCTS_GROUP_ID} /* Products */;"
write "			projectDirPath = \"\";"
write "			projectRoot = \"\";"
write "			targets = ("
write "				${TARGET_OBJ_ID} /* ${PROJECT_NAME} */,"
write "			);"
write "		};"
write "/* End PBXProject section */"
write ""

# ── Build Phases ───────────────────────────────────────
# Sources phase
write "/* Begin PBXSourcesBuildPhase section */"
write "		${SOURCES_PHASE_ID} /* Sources */ = {"
write "			isa = PBXSourcesBuildPhase;"
write "			buildActionMask = 2147483647;"
write "			files = ("
for f in "${SWIFT_FILES[@]}"; do
    bid="${BUILD_FILE_IDS[$f]}"
    write "				${bid} /* $(basename "$f") in Sources */,"
done
write "			);"
write "			runOnlyForDeploymentPostprocessing = 0;"
write "		};"
write "/* End PBXSourcesBuildPhase section */"
write ""

# Frameworks phase
write "/* Begin PBXFrameworksBuildPhase section */"
write "		${FRAMEWORKS_PHASE_ID} /* Frameworks */ = {"
write "			isa = PBXFrameworksBuildPhase;"
write "			buildActionMask = 2147483647;"
write "			files = ("
write "			);"
write "			runOnlyForDeploymentPostprocessing = 0;"
write "		};"
write "/* End PBXFrameworksBuildPhase section */"
write ""

# Resources phase
write "/* Begin PBXResourcesBuildPhase section */"
write "		${RESOURCES_PHASE_ID} /* Resources */ = {"
write "			isa = PBXResourcesBuildPhase;"
write "			buildActionMask = 2147483647;"
write "			files = ("
write "				B000000000000000000000001 /* Info.plist in Resources */,"
write "				${ASSETS_BUILD_ID} /* Assets.xcassets in Resources */,"
write "			);"
write "			runOnlyForDeploymentPostprocessing = 0;"
write "		};"
write "/* End PBXResourcesBuildPhase section */"
write ""

# ── Build Configurations ───────────────────────────────
write "/* Begin XCBuildConfiguration section */"

# Project Debug
write "		${DEBUG_CONFIG_ID} /* Debug */ = {"
write "			isa = XCBuildConfiguration;"
write "			buildSettings = {"
write "				ALWAYS_SEARCH_USER_PATHS = NO;"
write "				CLANG_ANALYZER_NONNULL = YES;"
write "				CLANG_CXX_LANGUAGE_STANDARD = \"gnu++20\";"
write "				CLANG_ENABLE_MODULES = YES;"
write "				CLANG_ENABLE_OBJC_ARC = YES;"
write "				COPY_PHASE_STRIP = NO;"
write "				DEBUG_INFORMATION_FORMAT = dwarf;"
write "				ENABLE_STRICT_OBJC_MSGSEND = YES;"
write "				ENABLE_TESTABILITY = YES;"
write "				GCC_DYNAMIC_NO_PIC = NO;"
write "				GCC_OPTIMIZATION_LEVEL = 0;"
write "				GCC_PREPROCESSOR_DEFINITIONS = ("
write "					\"DEBUG=1\","
write "					\"\$(inherited)\","
write "				);"
write "				IPHONEOS_DEPLOYMENT_TARGET = ${DEPLOYMENT_TARGET};"
write "				MTL_ENABLE_DEBUG_INFO = INCLUDE_SOURCE;"
write "				ONLY_ACTIVE_ARCH = YES;"
write "				SDKROOT = iphoneos;"
write "				SWIFT_ACTIVE_COMPILATION_CONDITIONS = DEBUG;"
write "				SWIFT_OPTIMIZATION_LEVEL = \"-Onone\";"
write "			};"
write "			name = Debug;"
write "		};"

# Project Release
write "		${RELEASE_CONFIG_ID} /* Release */ = {"
write "			isa = XCBuildConfiguration;"
write "			buildSettings = {"
write "				ALWAYS_SEARCH_USER_PATHS = NO;"
write "				CLANG_ANALYZER_NONNULL = YES;"
write "				CLANG_CXX_LANGUAGE_STANDARD = \"gnu++20\";"
write "				CLANG_ENABLE_MODULES = YES;"
write "				CLANG_ENABLE_OBJC_ARC = YES;"
write "				COPY_PHASE_STRIP = NO;"
write "				DEBUG_INFORMATION_FORMAT = \"dwarf-with-dsym\";"
write "				ENABLE_NS_ASSERTIONS = NO;"
write "				ENABLE_STRICT_OBJC_MSGSEND = YES;"
write "				GCC_OPTIMIZATION_LEVEL = s;"
write "				IPHONEOS_DEPLOYMENT_TARGET = ${DEPLOYMENT_TARGET};"
write "				MTL_ENABLE_DEBUG_INFO = NO;"
write "				SDKROOT = iphoneos;"
write "				SWIFT_COMPILATION_MODE = wholemodule;"
write "				SWIFT_OPTIMIZATION_LEVEL = \"-O\";"
write "				VALIDATE_PRODUCT = YES;"
write "			};"
write "			name = Release;"
write "		};"

# Target Debug
write "		${TARGET_DEBUG_CONFIG_ID} /* Debug */ = {"
write "			isa = XCBuildConfiguration;"
write "			buildSettings = {"
write "				ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;"
write "				CODE_SIGN_IDENTITY = \"\";"
write "				CODE_SIGN_STYLE = Manual;"
write "				CODE_SIGNING_REQUIRED = NO;"
write "				CODE_SIGNING_ALLOWED = NO;"
write "				PRODUCT_BUNDLE_IDENTIFIER = ${BUNDLE_ID};"
write "				PRODUCT_NAME = \"\$(TARGET_NAME)\";"
write "				PROVISIONING_PROFILE_SPECIFIER = \"\";"
write "				INFOPLIST_FILE = \"${PROJECT_NAME}/Resources/Info.plist\";"
write "				INFOPLIST_KEY_CFBundleDisplayName = ${PROJECT_NAME};"
write "				INFOPLIST_KEY_UIApplicationSceneManifest_Generation = YES;"
write "				INFOPLIST_KEY_UIApplicationSupportsIndirectInputEvents = YES;"
write "				INFOPLIST_KEY_UILaunchStoryboardName = LaunchScreen;"
write "				INFOPLIST_KEY_UISupportedInterfaceOrientations = UIInterfaceOrientationPortrait;"
write "				INFOPLIST_KEY_UISupportedInterfaceOrientations_iPad = \"UIInterfaceOrientationPortrait UIInterfaceOrientationPortraitUpsideDown UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight\";"
write "				LD_RUNPATH_SEARCH_PATHS = ("
write "					\"\$(inherited)\","
write "					\"@executable_path/Frameworks\","
write "				);"
write "				SWIFT_EMIT_LOC_STRINGS = YES;"
write "				SWIFT_VERSION = ${SWIFT_VERSION};"
write "				TARGETED_DEVICE_FAMILY = \"1,2\";"
write "				OTHER_LDFLAGS = ("
write "					\"\$(inherited)\","
write "					\"-framework\", \"AVFoundation\","
write "					\"-framework\", \"AVKit\","
write "					\"-framework\", \"MediaPlayer\","
write "					\"-framework\", \"JavaScriptCore\","
write "					\"-framework\", \"Network\","
write "					\"-framework\", \"Combine\","
write "					\"-framework\", \"BackgroundTasks\","
write "					\"-framework\", \"UniformTypeIdentifiers\","
write "				);"
write "			};"
write "			name = Debug;"
write "		};"

# Target Release
write "		${TARGET_RELEASE_CONFIG_ID} /* Release */ = {"
write "			isa = XCBuildConfiguration;"
write "			buildSettings = {"
write "				ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;"
write "				CODE_SIGN_IDENTITY = \"\";"
write "				CODE_SIGN_STYLE = Manual;"
write "				CODE_SIGNING_REQUIRED = NO;"
write "				CODE_SIGNING_ALLOWED = NO;"
write "				PRODUCT_BUNDLE_IDENTIFIER = ${BUNDLE_ID};"
write "				PRODUCT_NAME = \"\$(TARGET_NAME)\";"
write "				PROVISIONING_PROFILE_SPECIFIER = \"\";"
write "				INFOPLIST_FILE = \"${PROJECT_NAME}/Resources/Info.plist\";"
write "				INFOPLIST_KEY_CFBundleDisplayName = ${PROJECT_NAME};"
write "				INFOPLIST_KEY_UIApplicationSceneManifest_Generation = YES;"
write "				INFOPLIST_KEY_UIApplicationSupportsIndirectInputEvents = YES;"
write "				INFOPLIST_KEY_UILaunchStoryboardName = LaunchScreen;"
write "				INFOPLIST_KEY_UISupportedInterfaceOrientations = UIInterfaceOrientationPortrait;"
write "				INFOPLIST_KEY_UISupportedInterfaceOrientations_iPad = \"UIInterfaceOrientationPortrait UIInterfaceOrientationPortraitUpsideDown UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight\";"
write "				LD_RUNPATH_SEARCH_PATHS = ("
write "					\"\$(inherited)\","
write "					\"@executable_path/Frameworks\","
write "				);"
write "				SWIFT_EMIT_LOC_STRINGS = YES;"
write "				SWIFT_VERSION = ${SWIFT_VERSION};"
write "				TARGETED_DEVICE_FAMILY = \"1,2\";"
write "				OTHER_LDFLAGS = ("
write "					\"\$(inherited)\","
write "					\"-framework\", \"AVFoundation\","
write "					\"-framework\", \"AVKit\","
write "					\"-framework\", \"MediaPlayer\","
write "					\"-framework\", \"JavaScriptCore\","
write "					\"-framework\", \"Network\","
write "					\"-framework\", \"Combine\","
write "					\"-framework\", \"BackgroundTasks\","
write "					\"-framework\", \"UniformTypeIdentifiers\","
write "				);"
write "			};"
write "			name = Release;"
write "		};"

write "/* End XCBuildConfiguration section */"
write ""

# ── Build Configuration Lists ──────────────────────────
write "/* Begin XCConfigurationList section */"

write "		${BUILD_CONFIG_LIST_ID} /* Build configuration list for PBXProject */ = {"
write "			isa = XCConfigurationList;"
write "			buildConfigurations = ("
write "				${DEBUG_CONFIG_ID} /* Debug */,"
write "				${RELEASE_CONFIG_ID} /* Release */,"
write "			);"
write "			defaultConfigurationIsVisible = 0;"
write "			defaultConfigurationName = Release;"
write "		};"

write "		${TARGET_BUILD_CONFIG_LIST_ID} /* Build configuration list for PBXNativeTarget */ = {"
write "			isa = XCConfigurationList;"
write "			buildConfigurations = ("
write "				${TARGET_DEBUG_CONFIG_ID} /* Debug */,"
write "				${TARGET_RELEASE_CONFIG_ID} /* Release */,"
write "			);"
write "			defaultConfigurationIsVisible = 0;"
write "			defaultConfigurationName = Release;"
write "		};"

write "/* End XCConfigurationList section */"
write ""

# ── Close objects ──────────────────────────────────────
write "	};"
write "	rootObject = ${PROJECT_OBJ_ID} /* Project object */;"
write "}"

exec 3>&-

# ── Generate xcscheme ─────────────────────────────────
SCHEMES_DIR="${XCODEPROJ}/xcshareddata/xcschemes"
mkdir -p "${SCHEMES_DIR}"

cat > "${SCHEMES_DIR}/${PROJECT_NAME}.xcscheme" << XCSCHEMEEOF
<?xml version="1.0" encoding="UTF-8"?>
<Scheme
   LastUpgradeVersion = "1500"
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
               BlueprintIdentifier = "${TARGET_OBJ_ID}"
               BuildableName = "${PROJECT_NAME}.app"
               BlueprintName = "${PROJECT_NAME}"
               ReferencedContainer = "container:${PROJECT_NAME}.xcodeproj">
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
            BlueprintIdentifier = "${TARGET_OBJ_ID}"
            BuildableName = "${PROJECT_NAME}.app"
            BlueprintName = "${PROJECT_NAME}"
            ReferencedContainer = "container:${PROJECT_NAME}.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </LaunchAction>
   <ProfileAction
      buildConfiguration = "Release"
      shouldUseLaunchSchemeArgsEnv = "YES"
      savedToolIdentifier = ""
      useCustomWorkingDirectory = "NO"
      debugDocumentVersioning = "YES">
      <BuildableProductRunnable
         runnableDebuggingMode = "0">
         <BuildableReference
            BuildableIdentifier = "primary"
            BlueprintIdentifier = "${TARGET_OBJ_ID}"
            BuildableName = "${PROJECT_NAME}.app"
            BlueprintName = "${PROJECT_NAME}"
            ReferencedContainer = "container:${PROJECT_NAME}.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </ProfileAction>
   <AnalyzeAction
      buildConfiguration = "Debug">
   </AnalyzeAction>
   <ArchiveAction
      buildConfiguration = "Release"
      revealArchiveInOrganizer = "YES">
   </ArchiveAction>
</Scheme>
XCSCHEMEEOF

echo ""
echo "Project generated successfully!"
echo ""
echo "  Xcode Project: ${XCODEPROJ}"
echo "  Scheme:        ${PROJECT_NAME}"
echo ""
echo "Next steps:"
echo "  1. Open ${PROJECT_NAME}.xcodeproj in Xcode"
echo "  2. Set up your App Icon in Assets.xcassets"
echo "  3. Run: ./build.sh to build the IPA"
echo ""
