#!/usr/bin/env python3
# Mönster från Misoki: Misoki/Scripts/test_bundle_contents_guard.py @ 2c4107c7
"""Read-only checks that keep Misoki's excluded subsystems out of Tona, and of
the bundle guards in Tona/project.yml.

Tona copies Misoki's playback, purchases, design and release chain, never its
detector and models (FMN10TF, Core ML, ONNX Runtime), hear-through, speech
models, Sentry, pilot recording and upload, Learning, Parent, Admin or
developer mode. These checks fail when one of them, or a way to record, store
or send audio, reaches the code; when microphone samples can reach anything
but RoomLevelTap; when the app asks iOS for more background time than playing
sound; when the committed Info.plist drifts from project.yml; and when the
bundle guards lose a rule.

Run from the repository root:
  python -m unittest discover -s Tona/Scripts -p test_excluded_subsystems.py -v
Standard library only. project.yml is read with PyYAML when it is installed,
else with read_yaml_subset below, so every check runs either way; with PyYAML
one more check confirms that the two read project.yml alike.
"""
import json
import plistlib
import re
import sys
import unittest
from pathlib import Path

try:
    import yaml
except ImportError:  # pragma: no cover - depends on the local Python
    yaml = None

sys.path.insert(0, str(Path(__file__).resolve().parent))
import localization_audit as la  # noqa: E402  (same folder: reads project.yml's sources and masks Swift)

APP = Path(__file__).resolve().parents[1]
PROJECT = APP / "project.yml"
INFO_PLIST = APP / "Resources" / "Info.plist"
LAB = APP / "Resources" / "Soundscapes" / "Lab"
SOUND_LAB = APP / "Resources" / "SoundLab"
GUARD_NAME = "Fail if research files reached the app bundle"

# Types and APIs of the excluded subsystems, and of recording, background
# tasks and networking. None may appear in compiled code, declared or used.
BANNED_NAMES = {"FMN10TF", "FMN10", "MLModel", "HearThroughEngine", "ReverseHearThroughGate", "SentrySDK",
                "ORTSession", "ORTEnv", "AVAudioRecorder", "BGTaskScheduler", "URLSession"}
# Misoki's type families for developer mode, pilot recording and upload,
# Learning, Parent, Admin and the speech models, and Apple's sound and speech
# recognition: Tona recognises no sound of any kind.
EXCLUDED_SUBSYSTEM = re.compile(
    r"\b(Developer(Mode|Access)\w*|\w*DeveloperControls|Pilot\w*|"
    r"Batch(Upload|Experiment|Capture|Transfer|Recording|Standalone|Feature|Session)\w*|TeacherUpload\w*|"
    r"Parent(Flow|Settings|Entry|Slider|HearingDose|Diag)\w*|\w*Learning\w*|Admin\w*|"
    r"Speech(Enhancement|Model|Frame|PassThrough|Playout|OwnVoice|OutputFramer|STFT|SampleRing|StreamResampler|"
    r"AudioTransport)\w*|DeepFilter\w*|GTCRN\w*|Rapidly\w*|"
    r"Hearing(AppDelegate|APIClient|Capture\w*|CredentialStore|PrivacyPreferences)|AudioSampleOutbox|"
    r"SN(ClassifySoundRequest|AudioStreamAnalyzer)|SFSpeech\w*)\b")
# Also `@preconcurrency import CoreML` and `import struct CoreML.MLModel`.
BANNED_IMPORT = re.compile(r"^\s*(?:@\w+\s+)*import\s+(?:(?:struct|class|enum|func|protocol|typealias|var|let)\s+)?"
                           r"(Sentry|CoreML|onnxruntime_objc|OnnxRuntimeBindings|Speech|SoundAnalysis|CreateML)\b",
                           re.M)
BANNED_OBJC_IMPORT = re.compile(r"^\s*(?:#\s*import|#\s*include|@import)\s*[<\"]?\s*"
                                r"(Sentry|CoreML|onnxruntime|Speech\b|SoundAnalysis)", re.M | re.I)
WRITES_AUDIO_FILE = re.compile(r"AVAudioFile\s*\(\s*forWriting")
# A type or function still named after Misoki: every copy is renamed for Tona.
MISOKI_IDENTIFIER = re.compile(r"\b(Misoki\w*|Miso[A-Z]\w*)")
# Microphone samples go only into RoomLevelTap, which TonaAudioEngine installs.
MIC_NAMES = {"AVAudioSinkNode", "inputNode"}
MIC_FILES = {"Core/Audio/RoomLevelTap.swift", "Core/Audio/TonaAudioEngine.swift"}
# Objective-C and C++ may not touch the input at all (read as text, comments included).
OBJC_MIC = re.compile(r"\b(AVAudioSinkNode|AVAudioInputNode|inputNode|installTapOnBus)\b")
OBJC_FOLDERS = ("App", "Core", "DesignSystem", "Utilities", "Features", "Widgets")
# Info.plist keys Misoki needed for features Tona leaves out (pilot upload,
# developer mode, Apple Music browsing, share images).
EXCLUDED_INFO_KEYS = {"BGTaskSchedulerPermittedIdentifiers", "NSAppleMusicUsageDescription",
                      "NSFaceIDUsageDescription", "NSPhotoLibraryUsageDescription",
                      "NSPhotoLibraryAddUsageDescription", "NSSpeechRecognitionUsageDescription"}
# What XcodeGen writes into an application's Info.plist before info.properties.
XCODEGEN_DEFAULTS = {
    "CFBundleDevelopmentRegion": "$(DEVELOPMENT_LANGUAGE)",
    "CFBundleExecutable": "$(EXECUTABLE_NAME)",
    "CFBundleIdentifier": "$(PRODUCT_BUNDLE_IDENTIFIER)",
    "CFBundleInfoDictionaryVersion": "6.0",
    "CFBundleName": "$(PRODUCT_NAME)",
    "CFBundlePackageType": "APPL",
    "CFBundleShortVersionString": "1.0",
    "CFBundleVersion": "1",
}
RESOURCE_EXCLUDES = ['- "Info.plist"', '- "Tona.entitlements"', '- "**/*.md"', '- "**/*.py"', '- "**/*.wav"',
                     '- "**/*.zip"', '- "Soundscapes"', '- "Soundscapes/**"', '- "SoundLab"', '- "SoundLab/**"']
GUARD_PATTERNS = ["*.py|", "*.pyc", "*.md", "*.wav", "*.zip", "*.mp3)"]
# Misoki's model and speech-model build steps: Tona has none.
MODEL_TOOLING = ["build_short_fmn", "verify_speech_models", "remove_static_onnxruntime_framework", "coremlcompiler"]
NEXT_TARGET_KEY = re.compile(r"^ {4}[A-Za-z]", re.M)
# Plain scalars as PyYAML reads them (YAML 1.1: YES and NO are booleans too).
YAML_TRUE = {"true", "True", "TRUE", "yes", "Yes", "YES", "on", "On", "ON"}
YAML_FALSE = {"false", "False", "FALSE", "no", "No", "NO", "off", "Off", "OFF"}
YAML_NULL = {"", "~", "null", "Null", "NULL"}
YAML_KEY = re.compile(r"([A-Za-z_][\w.\-]*):(?=\s|$)")


def swift_code(path: Path) -> str:
    """The file's Swift with comments and string literal text blanked."""
    return la.SwiftFile(path.read_text(encoding="utf-8"), str(path)).mask


def where(path: Path) -> str:
    try:
        return path.resolve().relative_to(APP).as_posix()
    except ValueError:
        return path.as_posix()


def mentions(names: set, files) -> list:
    """`file:line name` for each mention of a name in code (comments and strings do not count)."""
    if not names:
        return []
    pattern = re.compile(r"\b(" + "|".join(sorted(names)) + r")\b")
    found = []
    for path in sorted(files):
        code = swift_code(path)
        for match in pattern.finditer(code):
            line = code.count("\n", 0, match.start()) + 1
            found.append(f"{where(path)}:{line} {match.group(1)}")
    return found


def matches(regex: re.Pattern, files) -> list:
    found = []
    for path in sorted(files):
        code = swift_code(path)
        for match in regex.finditer(code):
            line = code.count("\n", 0, match.start()) + 1
            found.append(f"{where(path)}:{line} {match.group(0).strip()}")
    return found


def objc_files() -> list:
    """The Objective-C and C++ files the app compiles, and the bridging header."""
    files = [path for folder in OBJC_FOLDERS if (APP / folder).is_dir()
             for path in sorted((APP / folder).rglob("*")) if path.suffix in (".h", ".m", ".mm")]
    bridging = APP / "Tona-Bridging-Header.h"
    return files + ([bridging] if bridging.is_file() else [])


def text_matches(regex: re.Pattern, files) -> list:
    """`file:line match` in the raw text (for Objective-C, which is not masked)."""
    found = []
    for path in files:
        text = path.read_text(encoding="utf-8")
        for match in regex.finditer(text):
            line = text.count("\n", 0, match.start()) + 1
            found.append(f"{where(path)}:{line} {match.group(0).strip()}")
    return found


def load_project(text: str):
    """project.yml as data: PyYAML when it is installed, else read_yaml_subset."""
    return yaml.safe_load(text) if yaml is not None else read_yaml_subset(text)


def read_yaml_subset(text: str):
    """Reads the YAML that project.yml uses with the standard library only:
    block mappings and sequences, flow lists of scalars, plain and quoted
    scalars (resolved as PyYAML does) and literal blocks (`|`). Anything else
    raises ValueError, so a new construct fails loudly instead of being
    misread; test_subset_reader_reads_project_like_pyyaml compares the two."""
    lines = text.splitlines()

    def indent(i):
        return len(lines[i]) - len(lines[i].lstrip(" "))

    def skip(i):
        while i < len(lines) and (not lines[i].strip() or lines[i].lstrip().startswith("#")):
            i += 1
        return i

    def is_item(i):
        stripped = lines[i].strip()
        return stripped == "-" or stripped.startswith("- ")

    def fail(i, why):
        raise ValueError(f"project.yml line {i + 1}: {why}: {lines[i].strip()}")

    def scalar(raw, i):
        raw = raw.strip()
        if raw[:1] in ("'", '"'):
            end = raw.find(raw[0], 1)
            if end < 0 or raw[end + 1:].strip()[:1] not in ("", "#") or "\\" in raw[1:end]:
                fail(i, "unsupported quoted scalar")
            return raw[1:end]
        raw = re.split(r"\s#", raw, 1)[0].strip()
        if raw.startswith("["):
            if not raw.endswith("]"):
                fail(i, "unsupported flow list")
            inner = raw[1:-1].strip()
            return [scalar(item, i) for item in inner.split(",")] if inner else []
        if raw[:1] in ("{", "&", "*", "!", "|", ">", "%", "@", "`", "?") or ": " in raw or raw.endswith(":"):
            fail(i, "unsupported scalar")
        if raw in YAML_TRUE:
            return True
        if raw in YAML_FALSE:
            return False
        if raw in YAML_NULL:
            return None
        if re.fullmatch(r"[-+]?(0|[1-9][0-9]*)", raw):
            return int(raw)
        if re.fullmatch(r"[-+]?([0-9]+\.[0-9]*|\.[0-9]+)([eE][-+][0-9]+)?", raw):
            return float(raw)
        if re.fullmatch(r"[-+.]?[0-9][0-9_:.xXoObBeE+-]*", raw):
            fail(i, "quote this number-like value")
        return raw

    def literal(i, level):
        """The literal block (`|`) after the key on line i: its lines, dedented, ending in one newline."""
        j, body = i + 1, []
        while j < len(lines) and (not lines[j].strip() or indent(j) > level):
            body.append(lines[j])
            j += 1
        while body and not body[-1].strip():
            body.pop()
        if not body:
            return "", j
        cut = next(len(line) - len(line.lstrip(" ")) for line in body if line.strip())
        for k, line in enumerate(body):
            if line.strip() and len(line) - len(line.lstrip(" ")) < cut:
                fail(i + 1 + k, "literal block line less indented than its first line")
        return "\n".join(line[cut:] for line in body) + "\n", j

    def value(rest, i, level):
        """What follows `key:` or `-` on line i: a scalar, a literal block or the block below it."""
        rest = rest.strip()
        if rest == "|":
            return literal(i, level)
        if rest and not rest.startswith("#"):
            return scalar(rest, i), i + 1
        j = skip(i + 1)
        if j < len(lines) and indent(j) > level:
            return node(j)
        return None, i + 1

    def node(i):
        return sequence(i, indent(i)) if is_item(i) else mapping(i, indent(i))

    def mapping(i, level):
        result = {}
        while i < len(lines) and indent(i) == level and not is_item(i):
            match = YAML_KEY.match(lines[i], level)
            if not match:
                fail(i, "unsupported mapping line")
            key = match.group(1)
            if key in result:
                fail(i, "duplicate key")
            result[key], i = value(lines[i][match.end():], i, level)
            i = skip(i)
        return result, i

    def sequence(i, level):
        result = []
        while i < len(lines) and indent(i) == level and is_item(i):
            rest = lines[i].strip()[1:]
            if YAML_KEY.match(rest.strip()):
                # "- key: value" opens a mapping whose keys line up after the dash.
                column = level + 1 + len(rest) - len(rest.lstrip(" "))
                lines[i] = " " * column + rest.strip()
                item, i = mapping(i, column)
            else:
                item, i = value(rest, i, level)
            result.append(item)
            i = skip(i)
        return result, i

    i = skip(0)
    if i == len(lines):
        return None
    data, i = node(i)
    if i < len(lines):
        fail(i, "unexpected indentation")
    return data


def project_code(text: str) -> str:
    """project.yml without its comment lines, so a comment cannot satisfy or break a check."""
    return "\n".join(line for line in text.splitlines() if not line.lstrip().startswith("#"))


def resources_block(text: str) -> str:
    return text[text.index("      - path: Resources\n"): text.index("      - path: Resources/Soundscapes\n")]


def guard_block(text: str) -> str:
    start = text.index(f"- name: {GUARD_NAME}")
    end = NEXT_TARGET_KEY.search(text, start)
    return text[start: end.start() if end else len(text)]


def app_files() -> list:
    return la.app_swift_files()


def compiled_test_files() -> list:
    return la.swift_files([["Tona/project.yml", "TonaTests"]])


class ExcludedCodeTests(unittest.TestCase):
    """Nothing the app or TonaTests compiles may use an excluded subsystem."""

    @classmethod
    def setUpClass(cls):
        cls.app = app_files()
        cls.tests = compiled_test_files()

    def test_sources_are_found(self):
        self.assertTrue(self.app, "no compiled app sources found through Tona/project.yml")

    def test_no_excluded_type_or_api_is_named(self):
        self.assertEqual([], mentions(BANNED_NAMES, self.app + self.tests))
        self.assertEqual([], matches(EXCLUDED_SUBSYSTEM, self.app + self.tests))

    def test_no_excluded_framework_is_imported(self):
        self.assertEqual([], matches(BANNED_IMPORT, self.app + self.tests))
        self.assertEqual([], text_matches(BANNED_OBJC_IMPORT, objc_files()))

    def test_patterns_catch_the_known_forms(self):
        for line in ("import CoreML", "@preconcurrency import CoreML", "import struct CoreML.MLModel",
                     "@_implementationOnly import Speech", "import SoundAnalysis", "import Sentry"):
            self.assertRegex(line, BANNED_IMPORT)
        for line in ("import SwiftUI", "@testable import Tona", "import AVFoundation"):
            self.assertNotRegex(line, BANNED_IMPORT)
        for name in ("DeveloperMode", "DeveloperAccess", "PilotAccess", "BatchUploadScheduler", "BatchUploadNetwork",
                     "TeacherUploadClient", "ParentFlow", "ParentSettingsStore", "HearingLearningController",
                     "SpeechEnhancementController", "SpeechModelStore", "DeepFilterSpeechModel", "GTCRNSpeechModel",
                     "SFSpeechRecognizer", "SNClassifySoundRequest"):
            self.assertRegex(name, EXCLUDED_SUBSYSTEM)
        self.assertRegex("#import <Speech/Speech.h>", BANNED_OBJC_IMPORT)
        self.assertRegex("[engine.inputNode installTapOnBus:0 bufferSize:256 format:nil block:block];", OBJC_MIC)

    def test_no_audio_file_is_written(self):
        self.assertEqual([], matches(WRITES_AUDIO_FILE, self.app))

    def test_microphone_samples_reach_only_the_room_level_tap(self):
        others = [path for path in self.app if where(path) not in MIC_FILES]
        self.assertEqual([], mentions(MIC_NAMES, others),
                         "only Core/Audio/RoomLevelTap.swift and Core/Audio/TonaAudioEngine.swift may touch the "
                         "microphone input")
        self.assertEqual([], text_matches(OBJC_MIC, objc_files()),
                         "Objective-C and C++ may not touch the microphone input")

    def test_no_misoki_identifier_is_left(self):
        self.assertEqual([], matches(MISOKI_IDENTIFIER, self.app + self.tests),
                         "rename copied Misoki types and functions for Tona")

    def test_no_code_requests_on_demand_resources(self):
        self.assertEqual([], mentions({"NSBundleResourceRequest"}, self.app + self.tests))


class ProjectTests(unittest.TestCase):
    """Background modes, packages and the committed Info.plist."""

    @classmethod
    def setUpClass(cls):
        cls.text = PROJECT.read_text(encoding="utf-8")
        cls.code = project_code(cls.text)
        with open(INFO_PLIST, "rb") as fh:
            cls.plist = plistlib.load(fh)

    def test_background_mode_is_audio_only(self):
        self.assertIn("UIBackgroundModes: [audio]\n", self.code)
        self.assertNotIn("processing", self.code)
        self.assertNotIn("BGTaskSchedulerPermittedIdentifiers", self.text)

    def test_no_packages(self):
        self.assertIsNone(re.search(r"^packages:", self.code, re.M))
        self.assertNotIn("package:", self.code)
        self.assertNotIn("include:", self.code)

    def test_no_model_tooling(self):
        for name in MODEL_TOOLING:
            self.assertNotIn(name, self.text)

    def test_every_source_path_exists(self):
        # XcodeGen stops on a source path that does not exist.
        for target in ("Tona", "TonaTests"):
            sources = la.target_sources(PROJECT, target)
            self.assertTrue(sources, target)
            for path, _ in sources:
                self.assertTrue((APP / path).exists(), f"{target}: {path} does not exist")

    def test_info_plist_is_audio_only(self):
        self.assertEqual(["audio"], self.plist.get("UIBackgroundModes"))
        self.assertEqual(set(), EXCLUDED_INFO_KEYS & set(self.plist))
        self.assertIn("NSMicrophoneUsageDescription", self.plist)

    def test_info_plist_matches_project(self):
        # XcodeGen regenerates Resources/Info.plist from info.properties; the
        # committed copy must be what it writes, because the checks read it.
        spec = load_project(self.text)
        info = spec["targets"]["Tona"]["info"]
        self.assertEqual("Resources/Info.plist", info["path"])
        expected = dict(XCODEGEN_DEFAULTS)
        expected.update(info["properties"])
        self.assertEqual(expected, self.plist)

    @unittest.skipIf(yaml is None, "PyYAML is not installed; read_yaml_subset ran the other checks")
    def test_subset_reader_reads_project_like_pyyaml(self):
        self.assertEqual(yaml.safe_load(self.text), read_yaml_subset(self.text))


class BundleGuardTests(unittest.TestCase):
    """The Resources excludes, the folder references and the post-build guard."""

    @classmethod
    def setUpClass(cls):
        cls.text = PROJECT.read_text(encoding="utf-8")

    def test_resources_exclude_research_file_types(self):
        block = resources_block(self.text)
        for line in RESOURCE_EXCLUDES:
            self.assertIn(line, block)

    def test_post_build_guard_lists_every_forbidden_pattern(self):
        block = guard_block(self.text)
        for pattern in GUARD_PATTERNS:
            self.assertIn(pattern, block)
        self.assertIn('"$TARGET_BUILD_DIR/$WRAPPER_NAME"', block)
        self.assertIn("bundle-contents-checked.stamp", block)
        self.assertIn("exit 1", block)
        # XcodeGen expands ${NAME} from the environment, so the script avoids it.
        self.assertNotIn("${", block)

    def test_sound_lab_mp3s_ship_in_the_sound_lab_folder(self):
        # Resources/SoundLab is a folder reference like Soundscapes, copied whole
        # into the bundle's SoundLab, and the catalogue stays in Soundscapes/Lab.
        for gone in ("resourceTags", "ENABLE_ON_DEMAND_RESOURCES", "EMBED_ASSET_PACKS_IN_PRODUCT_BUNDLE"):
            self.assertNotIn(gone, self.text)
        self.assertIn("      - path: Resources/Soundscapes\n        type: folder\n", self.text)
        self.assertIn("      - path: Resources/SoundLab\n        type: folder\n", self.text)
        lab = json.loads((LAB / "lab.json").read_text(encoding="utf-8"))
        ids = sorted(sound["id"] for sound in lab["sounds"])
        self.assertTrue(ids)
        self.assertEqual(ids, sorted(p.stem for p in SOUND_LAB.glob("*.mp3")))
        elsewhere = sorted(p.relative_to(APP).as_posix() for p in (APP / "Resources").rglob("*.mp3")
                           if p.parent != SOUND_LAB)
        self.assertEqual([], elsewhere)
        swift = (APP / "Core" / "Audio" / "LabMaskSounds.swift").read_text(encoding="utf-8")
        self.assertIn('static let directory = "Soundscapes/Lab"', swift)
        self.assertIn('static let filesDirectory = "SoundLab"', swift)
        self.assertIn('withExtension: "mp3"', swift)

    def test_yaml_structure(self):
        spec = load_project(self.text)
        self.assertEqual("Tona", spec["name"])
        self.assertNotIn("packages", spec)
        self.assertNotIn("include", spec)
        base = spec["settings"]["base"]
        self.assertEqual("5.10", base["SWIFT_VERSION"])
        self.assertEqual("minimal", base["SWIFT_STRICT_CONCURRENCY"])
        app = spec["targets"]["Tona"]
        self.assertEqual("application", app["type"])
        self.assertEqual("com.enovira.tona", app["settings"]["base"]["PRODUCT_BUNDLE_IDENTIFIER"])
        for dependency in app.get("dependencies", []):
            self.assertNotIn("package", dependency)
        guard = next(s for s in app["postBuildScripts"] if s["name"] == GUARD_NAME)
        self.assertEqual("/bin/sh", guard["shell"])
        self.assertFalse(guard["basedOnDependencyAnalysis"])
        self.assertEqual(["$TARGET_BUILD_DIR/$EXECUTABLE_PATH"], guard["inputFiles"])
        self.assertEqual(["$DERIVED_FILE_DIR/bundle-contents-checked.stamp"], guard["outputFiles"])
        for source in app["sources"]:
            self.assertIsInstance(source, dict, "write every source in block form (- path: X)")
            if source.get("type") == "folder" or not (APP / source["path"]).is_dir():
                continue
            self.assertIn("**/*.md", source.get("excludes", []), source["path"])
        resources = next(s for s in app["sources"] if s["path"] == "Resources")
        for glob in ("**/*.py", "**/*.wav", "**/*.zip", "Soundscapes", "Soundscapes/**", "SoundLab", "SoundLab/**"):
            self.assertIn(glob, resources["excludes"])
        for path in ("Resources/Soundscapes", "Resources/SoundLab"):
            folder = next(s for s in app["sources"] if s["path"] == path)
            self.assertEqual("folder", folder["type"], path)
        for target in spec["targets"].values():
            for source in target.get("sources", []):
                if isinstance(source, dict):
                    self.assertNotIn("resourceTags", source)
        tests = spec["targets"]["TonaTests"]
        self.assertEqual("bundle.unit-test", tests["type"])
        self.assertIn({"target": "Tona"}, tests["dependencies"])
        self.assertIn("/Tona.app/", tests["settings"]["base"]["TEST_HOST"])


if __name__ == "__main__":
    unittest.main()
