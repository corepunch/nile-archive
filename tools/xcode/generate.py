#!/usr/bin/env python3
"""Generate the native Xcode project of a game: games/<game>/<game>.xcodeproj.

    tools/xcode/generate.py nile-archive --unsigned     # nile-archive-macos, nile-archive-ipad
    tools/xcode/generate.py relic-rush --unsigned       # relic-rush-macos, relic-rush-iphone
    tools/xcode/generate.py --check            # fail if a committed project is stale (make test)

After orion-ui's tools/xcode/generate.py: the project file is written directly
with deterministic identifiers (a hash of what each object is), together with
the Generated/ Info.plists and entitlements and the shared schemes, and the
result is committed beside the game so Xcode and Xcode Cloud find it without
any tool. Each project has a macOS target and an iOS one, iPad for Nile Archive and
iPhone for Relic Rush; both compile the engine
and platform through temporary unity units in the build directory. The game's lua/ and data/ folders are
bundled as folder references and found through axShareDirectory.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import plistlib
import re
import sys
import tempfile
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[2]
IOS_MINIMUM = '16.0'
UNITY_SOURCES = ['u_engine', 'u_script', 'u_lua', 'u_platform', 'u_launcher']
# Shown in the project navigator, by name; a path only where the file is outside engine/src.
ENGINE_SOURCES = ['core', 'render', 'gfx', 'font', 'ui', 'save', 'city', 'audio', 'haptic', 'haptic_platform', 'gamecenter', 'gamecenter_platform', 'story', 'sprite', 'nav', 'script_modules', 'script', 'api_lua', 'lua_lib', 'launcher']
ENGINE_SOURCE_DIRS = {'haptic_platform': 'engine/src/platform', 'gamecenter_platform': 'engine/src/platform', 'api_lua': 'engine/generated'}

GAMES = {
    # home: the shorter name under the icon on the home screen, when name is too long for it.
    'christmas-market': dict(name='Christmas at Bellmere', home='Bellmere', bundle='com.corepunch.christmasmarket', ios_bundle='com.corepunch.christmasmarket.free', device='iphone', orientations=('Portrait', 'PortraitUpsideDown')),
    # Preserve the published bundle identity so Emergency updates installed copies.
    'emergency': dict(name='Emergency', bundle='com.corepunch.volcano', device='ipad', orientations=('LandscapeLeft', 'LandscapeRight')),
    # device: the iOS target - 'ipad' (device family 2) or 'iphone' (family 1)
    'nile-archive': dict(name='Nile Archive', bundle='com.corepunch.nilearchive', device='ipad', orientations=('LandscapeLeft', 'LandscapeRight')),
    'relic-rush': dict(name='Relic Rush', bundle='com.corepunch.relicrush', device='iphone', orientations=('Portrait', 'PortraitUpsideDown')),
}


def write(path, content):
    path.parent.mkdir(parents=True, exist_ok=True)
    if not path.exists() or path.read_text() != content:
        path.write_text(content)


def encode(value):
    if isinstance(value, dict):
        return '{' + ''.join(f'{encode(k)} = {encode(v)};\n' for k, v in value.items()) + '}'
    if isinstance(value, list):
        return '(' + ''.join(f'{encode(v)},\n' for v in value) + ')'
    if isinstance(value, int):
        return str(value)
    return json.dumps(str(value))


def decode(text):
    """Read generated projects and Xcode's commented OpenStep representation."""
    pos = text.index('{')

    def skip():
        nonlocal pos
        while pos < len(text):
            if text[pos].isspace(): pos += 1
            elif text.startswith('/*', pos): pos = text.index('*/', pos + 2) + 2
            elif text.startswith('//', pos): pos = text.find('\n', pos) if '\n' in text[pos:] else len(text)
            else: break

    def value():
        nonlocal pos
        skip()
        c = text[pos]
        if c == '{':
            pos += 1
            out = {}
            while True:
                skip()
                if text[pos] == '}':
                    pos += 1
                    return out
                k = value()
                skip()
                assert text[pos] == '='
                pos += 1
                out[k] = value()
                skip()
                assert text[pos] == ';'
                pos += 1
        if c == '(':
            pos += 1
            out = []
            while True:
                skip()
                if text[pos] == ')':
                    pos += 1
                    return out
                out.append(value())
                skip()
                assert text[pos] == ','
                pos += 1
        if c == '"':
            end = pos + 1
            while text[end] != '"':
                end += 2 if text[end] == '\\' else 1
            s = json.loads(text[pos:end + 1])
            pos = end + 1
            return s
        m = re.match(r'[^\s=;(),{}]+', text[pos:])
        if not m: raise ValueError('Invalid OpenStep token at ' + str(pos))
        token = m.group(); pos += m.end()
        return int(token) if re.fullmatch(r'-?\d+', token) else token

    return value()


def read_project(path):
    if not path.is_file():
        return {}
    try:
        return decode(path.read_text())['objects']
    except (AssertionError, ValueError, KeyError, IndexError):
        return {}   # not written by this generator: start afresh


class Project:
    def __init__(self, existing):
        self.objects = {}
        self.existing = existing

    def add(self, key, isa, **fields):
        uid = hashlib.sha256(key.encode()).hexdigest()[:24].upper()
        if uid in self.objects:
            raise ValueError(f'Duplicate project object: {key}')
        self.objects[uid] = dict(isa=isa, **fields)
        return uid

    def configurations(self, key, settings):
        configs = []
        for name in ('Debug', 'Release'):
            values = dict(settings, GCC_OPTIMIZATION_LEVEL='0' if name == 'Debug' else 's',
                          DEBUG_INFORMATION_FORMAT='dwarf' if name == 'Debug' else 'dwarf-with-dsym',
                          ONLY_ACTIVE_ARCH='YES' if name == 'Debug' else 'NO')
            uid = self.add(f'{key}/{name}', 'XCBuildConfiguration', name=name, buildSettings=values)
            for field, value in self.existing.get(uid, {}).get('buildSettings', {}).items():
                if field.startswith(('CODE_SIGN', 'DEVELOPMENT_TEAM', 'PROVISIONING_PROFILE', 'PRODUCT_BUNDLE_IDENTIFIER')):
                    values[field] = value
            configs.append(uid)
        return self.add(f'{key}/configurations', 'XCConfigurationList', buildConfigurations=configs,
                        defaultConfigurationIsVisible=0, defaultConfigurationName='Debug')


def languages(home):
    """The game's languages, its source first (data/common/l10n/languages.txt)."""
    path = home / 'data/common/l10n/languages.txt'
    tags = [line.split('#', 1)[0].strip() for line in path.read_text(encoding='utf-8').splitlines()] if path.exists() else []
    return [tag for tag in tags if tag] or ['en']


def scheme(path, project_name, game, name, target):
    root = ET.Element('Scheme', LastUpgradeVersion='1600', version='1.3')
    action = ET.SubElement(root, 'BuildAction', parallelizeBuildables='YES', buildImplicitDependencies='YES')
    entries = ET.SubElement(action, 'BuildActionEntries')
    entry = ET.SubElement(entries, 'BuildActionEntry', **{f'buildFor{k}': 'YES' for k in
                          ('Testing', 'Running', 'Profiling', 'Archiving', 'Analyzing')})
    reference = dict(BuildableIdentifier='primary', BlueprintIdentifier=target,
                     BuildableName=game + '.app', BlueprintName=name, ReferencedContainer=f'container:{project_name}')
    ET.SubElement(entry, 'BuildableReference', **reference)
    for tag, config in (('LaunchAction', 'Debug'), ('ProfileAction', 'Release')):
        action = ET.SubElement(root, tag, buildConfiguration=config, useCustomWorkingDirectory='NO')
        if tag == 'LaunchAction':
            action.set('selectedDebuggerIdentifier', 'Xcode.DebuggerFoundation.Debugger.LLDB')
            action.set('selectedLauncherIdentifier', 'Xcode.IDEFoundation.Launcher.LLDB')
        runnable = ET.SubElement(action, 'BuildableProductRunnable', runnableDebuggingMode='0')
        ET.SubElement(runnable, 'BuildableReference', **reference)
    ET.SubElement(root, 'AnalyzeAction', buildConfiguration='Debug')
    ET.SubElement(root, 'ArchiveAction', buildConfiguration='Release', revealArchiveInOrganizer='YES')
    ET.indent(root)
    write(path, '<?xml version="1.0" encoding="UTF-8"?>\n' + ET.tostring(root, encoding='unicode') + '\n')


def generate(game, output, unsigned=True, bundle_id=None, team=None, settings_from=None, home=None):
    """home: the folder the project is meant to live in (paths are relative to it); default games/<game>."""
    meta = GAMES[game]
    ios_bundle_id = bundle_id or meta.get('ios_bundle', meta['bundle'])
    bundle_id = bundle_id or meta['bundle']
    output = output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    bundle = output / (game + '.xcodeproj')
    existing = read_project((settings_from or bundle) / 'project.pbxproj')
    project = Project(existing if unsigned else {})
    home = (home or ROOT / 'games' / game).resolve()
    rel = lambda p: os.path.relpath(ROOT / p, home)   # paths in the project are relative to the game folder
    engine_root = '$(SRCROOT)/' + rel('.')

    common = {
        'ENGINE_ROOT': engine_root,
        'SDKROOT': 'macosx', 'GCC_C_LANGUAGE_STANDARD': 'c11', 'CLANG_ENABLE_OBJC_ARC': 'NO',
        'ENABLE_USER_SCRIPT_SANDBOXING': 'NO', 'ALWAYS_SEARCH_USER_PATHS': 'NO',
        'GCC_WARN_INHIBIT_ALL_WARNINGS': 'NO', 'GCC_WARN_ABOUT_RETURN_TYPE': 'YES',
        'HEADER_SEARCH_PATHS': ['$(ENGINE_ROOT)/engine', '$(ENGINE_ROOT)/engine/src'],
        'GCC_PREPROCESSOR_DEFINITIONS': ['$(inherited)', 'GAME_IN_BUNDLE=1', f'GAME_DIR=\\"games/{game}\\"'],
        'OTHER_CFLAGS': ['$(inherited)', '-Wall', '-Wextra', '-Wno-unused-parameter', '-Wno-missing-field-initializers',
                         '-Wno-deprecated-declarations'],
        'PRODUCT_NAME': game, 'PRODUCT_BUNDLE_IDENTIFIER': bundle_id,
        'MARKETING_VERSION': '1.0', 'CURRENT_PROJECT_VERSION': '1',
        'ENABLE_HARDENED_RUNTIME': 'NO',
    }
    root_configs = project.configurations('project', common)

    # --- files and groups ---
    sources = {}
    for name in UNITY_SOURCES:
        sources[name] = project.add('engine/' + name, 'PBXFileReference', path=name + '.c',
                                    name=name + '.c', sourceTree='DERIVED_FILE_DIR',
                                    lastKnownFileType='sourcecode.c.objc' if name == 'u_platform' else 'sourcecode.c.c')
    for name in ENGINE_SOURCES:
        sources[name] = project.add('engine/' + name, 'PBXFileReference', path=rel(f"{ENGINE_SOURCE_DIRS.get(name, 'engine/src')}/{name}.c"),
                                    name=name + '.c', sourceTree='SOURCE_ROOT', lastKnownFileType='sourcecode.c.objc' if name == 'u_platform' else 'sourcecode.c.c')
    header = project.add('engine/src/engine.h', 'PBXFileReference', path=rel('engine/src/engine.h'), name='engine.h',
                         sourceTree='SOURCE_ROOT', lastKnownFileType='sourcecode.c.h')
    api = project.add('engine/api.xml', 'PBXFileReference', path=rel('engine/api.xml'), name='api.xml',
                      sourceTree='SOURCE_ROOT', lastKnownFileType='text.xml')
    lua_folder = project.add('game/lua', 'PBXFileReference', path='lua', sourceTree='<group>', lastKnownFileType='folder')
    data_folder = project.add('game/data', 'PBXFileReference', path='data', sourceTree='<group>', lastKnownFileType='folder')
    # The engine's Lua, copied as one folder to engine/lua.
    engine_lua = [project.add('engine/lua', 'PBXFileReference', path=rel('engine/lua'), name='lua',
                              sourceTree='SOURCE_ROOT', lastKnownFileType='folder')]
    # The default skin's atlases and background, copied as one folder to engine/data/board,
    # and the engine's catalogues and script fonts to engine/data/common.
    engine_data = [project.add('engine/data/' + part, 'PBXFileReference', path=rel('engine/data/' + part), name=part,
                               sourceTree='SOURCE_ROOT', lastKnownFileType='folder') for part in ('board', 'common')]
    # The languages the game offers: iOS lists them for the per-app language
    # setting and the App Store shows them; the engine reads the same file.
    tags = languages(home)
    assets = None
    if (home / 'Assets.xcassets').is_dir():
        assets = project.add('game/assets', 'PBXFileReference', path='Assets.xcassets',
                             sourceTree='<group>', lastKnownFileType='folder.assetcatalog')
    browse = [
        project.add('group/game', 'PBXGroup', name='Game', children=[lua_folder, data_folder] + ([assets] if assets else []), sourceTree='<group>'),
        project.add('group/engine', 'PBXGroup', name='Engine',
                    children=[header, api] + engine_lua + engine_data + [sources[n] for n in ENGINE_SOURCES], sourceTree='<group>'),
    ]

    store_source = None
    if game == 'christmas-market':
        store_source = project.add('game/store', 'PBXFileReference', path='store/BellmereStore.swift',
                                   sourceTree='<group>', lastKnownFileType='sourcecode.swift')
        browse.append(store_source)

    browse.append(project.add('group/unity', 'PBXGroup', name='Build unity sources',
                              children=[sources[n] for n in UNITY_SOURCES], sourceTree='<group>'))

    # --- targets ---
    targets, products = [], []
    for platform in ('macos', meta['device']):
        name = f'{game}-{platform}'
        ipad = platform != 'macos'   # the iOS target, iPad or iPhone
        settings = dict(INFOPLIST_FILE=f'$(PROJECT_FILE_PATH)/Generated/{"ios" if ipad else "macos"}-Info.plist',
                        OTHER_LDFLAGS=['$(inherited)', '-lm'],
                        LD_RUNPATH_SEARCH_PATHS=['$(inherited)', '@executable_path/Frameworks' if ipad else '@executable_path/../Frameworks'])
        if assets:
            settings['ASSETCATALOG_COMPILER_APPICON_NAME'] = 'AppIcon'
        if ipad:
            settings.update(CODE_SIGN_STYLE='Automatic', SDKROOT='iphoneos', SUPPORTED_PLATFORMS='iphoneos iphonesimulator',
                            IPHONEOS_DEPLOYMENT_TARGET=IOS_MINIMUM, TARGETED_DEVICE_FAMILY=meta.get('families', '1' if platform == 'iphone' else '2'),
                            SUPPORTS_MACCATALYST='NO',
                            CODE_SIGN_ENTITLEMENTS='$(PROJECT_FILE_PATH)/Generated/ios.entitlements')
            write(bundle / 'Generated/ios.entitlements', plistlib.dumps({'com.apple.developer.game-center': True}).decode())
        else:
            settings.update(SUPPORTED_PLATFORMS='macosx', MACOSX_DEPLOYMENT_TARGET='12.0',
                            CODE_SIGN_STYLE='Automatic', CODE_SIGN_IDENTITY='-',
                            ENABLE_APP_SANDBOX='YES',
                            CODE_SIGN_ENTITLEMENTS='$(PROJECT_FILE_PATH)/Generated/macos.entitlements')
            write(bundle / 'Generated/macos.entitlements', plistlib.dumps({'com.apple.security.app-sandbox': True}).decode())
        if ipad and store_source:
            settings.update(SWIFT_VERSION='5.0', MARKETING_VERSION='1.0.0', CURRENT_PROJECT_VERSION='1',
                            PRODUCT_BUNDLE_IDENTIFIER=ios_bundle_id,
                            GCC_PREPROCESSOR_DEFINITIONS=['$(inherited)', 'BELLMERE_STORE=1'])
        if team:
            settings['DEVELOPMENT_TEAM'] = team
        configs = project.configurations(name, settings)

        info = dict(CFBundleExecutable='$(EXECUTABLE_NAME)', CFBundleIdentifier='$(PRODUCT_BUNDLE_IDENTIFIER)',
                    CFBundleName=meta.get('home', meta['name']), CFBundleDisplayName=meta.get('home', meta['name']), CFBundlePackageType='APPL',
                    CFBundleInfoDictionaryVersion='6.0', CFBundleShortVersionString='$(MARKETING_VERSION)',
                    CFBundleVersion='$(CURRENT_PROJECT_VERSION)', CFBundleDevelopmentRegion=tags[0],
                    CFBundleLocalizations=tags,
                    LSApplicationCategoryType='public.app-category.games', ITSAppUsesNonExemptEncryption=False)
        if ipad:
            info.update(LSRequiresIPhoneOS=True, UIRequiresFullScreen=True, UIStatusBarHidden=True,
                        UIViewControllerBasedStatusBarAppearance=False, UILaunchScreen={},
                        UISupportedInterfaceOrientations=['UIInterfaceOrientation' + o for o in meta['orientations']],
                        UIRequiredDeviceCapabilities=['arm64'],
                        UIApplicationSceneManifest=dict(UIApplicationSupportsMultipleScenes=False,
                            UISceneConfigurations={'UIWindowSceneSessionRoleApplication': [dict(
                                UISceneConfigurationName='Game', UISceneDelegateClassName='AXSceneDelegate')]}))
        else:
            info.update(NSHighResolutionCapable=True, NSPrincipalClass='NSApplication')
        write(bundle / 'Generated'  / (('ios' if ipad else 'macos') + '-Info.plist'), plistlib.dumps(info).decode())

        unity_names = UNITY_SOURCES
        unity_phase = project.add(name + '/unity', 'PBXShellScriptBuildPhase', name='Generate unity sources',
                                  buildActionMask=2147483647, files=[],
                                  inputPaths=['$(ENGINE_ROOT)/tools/unity.sh'],
                                  outputPaths=['$(DERIVED_FILE_DIR)/' + n + '.c' for n in unity_names],
                                  shellPath='/bin/sh', runOnlyForDeploymentPostprocessing=0,
                                  shellScript='set -eu\nmkdir -p "$DERIVED_FILE_DIR"\n' + ''.join(
                                      f'sh "$ENGINE_ROOT/tools/unity.sh" {n[2:]} > "$DERIVED_FILE_DIR/{n}.c"\n'
                                      for n in unity_names))
        build_files = []
        for filename in UNITY_SOURCES:
            fields = {'fileRef': sources[filename]}
            if filename == 'u_lua':
                fields['settings'] = {'COMPILER_FLAGS': '-Wno-unused-function'}
            build_files.append(project.add(f'{name}/{filename}.c', 'PBXBuildFile', **fields))
        if ipad and store_source:
            build_files.append(project.add(f'{name}/store', 'PBXBuildFile', fileRef=store_source))
        compile_phase = project.add(name + '/sources', 'PBXSourcesBuildPhase', buildActionMask=2147483647,
                                    files=build_files, runOnlyForDeploymentPostprocessing=0)
        frameworks = (['UIKit', 'Foundation', 'CoreGraphics', 'QuartzCore', 'OpenGLES', 'Security', 'UniformTypeIdentifiers', 'AudioToolbox', 'CoreHaptics', 'GameKit', 'StoreKit']
                      if ipad else ['AppKit', 'OpenGL', 'IOSurface', 'Security', 'AudioToolbox'])
        settings['OTHER_LDFLAGS'] += [flag for framework in frameworks for flag in ('-framework', framework)]
        link_phase = project.add(name + '/frameworks', 'PBXFrameworksBuildPhase', buildActionMask=2147483647,
                                 files=[], runOnlyForDeploymentPostprocessing=0)
        resource_files = [project.add(f'{name}/{folder}', 'PBXBuildFile', fileRef=ref) for folder, ref in (('lua', lua_folder), ('data', data_folder))]

        if assets:
            resource_files.append(project.add(f'{name}/assets', 'PBXBuildFile', fileRef=assets))
        resources_phase = project.add(name + '/resources', 'PBXResourcesBuildPhase', buildActionMask=2147483647,
                                      files=resource_files, runOnlyForDeploymentPostprocessing=0)
        engine_phase = project.add(name + '/engine', 'PBXCopyFilesBuildPhase', buildActionMask=2147483647, dstPath='engine',
                                   dstSubfolderSpec=7, name='Engine resources', runOnlyForDeploymentPostprocessing=0,
                                   files=[project.add(f'{name}/engine/{i}', 'PBXBuildFile', fileRef=ref) for i, ref in enumerate(engine_lua)])
        data_phase = project.add(name + '/engine-data', 'PBXCopyFilesBuildPhase', buildActionMask=2147483647, dstPath='engine/data',
                                 dstSubfolderSpec=7, name='Engine data', runOnlyForDeploymentPostprocessing=0,
                                 files=[project.add(f'{name}/engine-data/{i}', 'PBXBuildFile', fileRef=ref) for i, ref in enumerate(engine_data)])
        product = project.add(name + '/product', 'PBXFileReference', path=game + '.app', sourceTree='BUILT_PRODUCTS_DIR',
                              explicitFileType='wrapper.application')
        products.append(product)
        target = project.add(name, 'PBXNativeTarget', name=name, productName=game, productReference=product,
                             productType='com.apple.product-type.application', buildConfigurationList=configs,
                             buildPhases=[unity_phase, compile_phase, link_phase, resources_phase, engine_phase, data_phase], buildRules=[],
                             dependencies=[])
        targets.append(target)
        scheme_path = bundle / 'xcshareddata/xcschemes' / (name + '.xcscheme')
        if not scheme_path.exists():
            scheme(scheme_path, bundle.name, game, name, target)

    products_group = project.add('group/products', 'PBXGroup', name='Products', children=products, sourceTree='<group>')
    main_group = project.add('group/main', 'PBXGroup', children=browse + [products_group], sourceTree='<group>')
    root = project.add('project', 'PBXProject', buildConfigurationList=root_configs, compatibilityVersion='Xcode 14.0',
                       developmentRegion=tags[0], knownRegions=tags + ['Base'], mainGroup=main_group,
                       productRefGroup=products_group, projectDirPath='', projectRoot='',
                       targets=targets)
    if existing.get(root, {}).get('attributes'):
        project.objects[root]['attributes'] = existing[root]['attributes']
    write(bundle / 'project.pbxproj', '// !$*UTF8*$!\n' + encode(dict(
        archiveVersion=1, classes={}, objectVersion=56, objects=project.objects, rootObject=root)) + '\n')
    return bundle


def project_matches(actual, expected, field=''):
    """Verify generated structure while allowing Xcode's extra references/settings.

    Xcode may unquote numeric settings, reorder groups/resources, and add
    framework products. None changes the expected source or resource contract.
    """
    if isinstance(expected, dict):
        return isinstance(actual, dict) and all(
            k in actual and project_matches(actual[k], v, k) for k, v in expected.items())
    if isinstance(expected, list):
        if not isinstance(actual, list): return False
        if field == 'children':
            return all(v in actual for v in expected)
        return len(actual) == len(expected) and all(project_matches(a, b) for a, b in zip(actual, expected))
    return str(actual) == str(expected)


def check():
    """Regenerate every game's project in a temporary folder and compare with the committed one."""
    stale = []
    for game in GAMES:
        committed = ROOT / 'games' / game / (game + '.xcodeproj')
        with tempfile.TemporaryDirectory() as tmp:
            out = Path(tmp) / 'games' / game   # same depth, so relative paths come out the same
            out.mkdir(parents=True)
            fresh = generate(game, out, settings_from=committed, home=committed.parent)
            for path in sorted(fresh.rglob('*')):
                if path.is_file() and path.name != '.DS_Store':
                    other = committed / path.relative_to(fresh)
                    same = other.is_file() and other.read_text() == path.read_text()
                    if other.is_file() and path.name == 'project.pbxproj':
                        same = project_matches(decode(other.read_text()), decode(path.read_text()))
                    if not same:
                        stale.append(str(other.relative_to(ROOT)))
    if stale:
        sys.exit('out of date (run tools/xcode/generate.py <game> --unsigned): ' + ', '.join(stale))


def main():
    parser = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    parser.add_argument('game', nargs='?', choices=sorted(GAMES))
    parser.add_argument('--output', type=Path, help='Project parent directory (default: games/<game>)')
    parser.add_argument('--settings-from', type=Path, help='Preserve signing settings from an existing .xcodeproj')
    parser.add_argument('--bundle-id')
    parser.add_argument('--team', default=os.environ.get('TEAM'))
    parser.add_argument('--unsigned', action='store_true', help='Automatic signing without a team; configure it in Xcode later')
    parser.add_argument('--check', action='store_true', help='Fail if the committed projects differ from a fresh generation')
    args = parser.parse_args()
    if args.check:
        check()
        return
    if not args.game:
        parser.error('name a game or pass --check')
    print(generate(args.game, args.output or ROOT / 'games' / args.game, unsigned=args.unsigned or not args.team,
                   bundle_id=args.bundle_id, team=args.team, settings_from=args.settings_from))


if __name__ == '__main__':
    main()
