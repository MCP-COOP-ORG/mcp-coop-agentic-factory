#!/usr/bin/env python3
"""Static architecture, Swift 6.4 hygiene, DesignSystem, l10n, and PMD CPD audit engine for MCP COOP."""
import glob
import json
import os
import re
import shutil
import subprocess

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
PKG = os.path.join(ROOT, "Packages/AgenticFactoryKit")
APP_DIR = os.path.join(ROOT, "App")
SOURCES_DIR = os.path.join(PKG, "Sources")
TESTS_DIR = os.path.join(PKG, "Tests")
XCSTRINGS_PATH = os.path.join(
    SOURCES_DIR, "DesignSystem/Localization/Resources/Localizable.xcstrings"
)

ALL_SOURCE_TARGETS = [
    "CommonFoundation",
    "Domain",
    "SystemHarness",
    "PlatformServices",
    "EngineContext",
    "EngineSandbox",
    "EngineRuntime",
    "DesignSystem",
    "PresentationState",
    "FeatureProjects",
    "FeatureOrchestration",
    "FeatureChat",
    "FeatureTerminal",
    "FeatureSourceControl",
    "FeatureDiagnostics",
    "FeatureSettings",
    "AppComposition",
]

ALL_TEST_TARGETS = [
    "CommonFoundationTests",
    "DomainTests",
    "PlatformServicesTests",
    "EngineContextTests",
    "EngineSandboxTests",
    "EngineRuntimeTests",
    "DesignSystemTests",
    "PresentationStateTests",
    "FeaturesTests",
    "AppCompositionTests",
]

FEATURE_TARGETS = {
    "FeatureProjects",
    "FeatureOrchestration",
    "FeatureChat",
    "FeatureTerminal",
    "FeatureSourceControl",
    "FeatureDiagnostics",
    "FeatureSettings",
}

ENGINE_LAYERS = {
    "SystemHarness",
    "PlatformServices",
    "EngineContext",
    "EngineSandbox",
    "EngineRuntime",
}

ENCAPSULATED_SDKS = {"MCP", "Containerization", "SwiftTerm", "STTextView", "Charts"}

ALLOWED_APP_APPLE_FRAMEWORKS = {
    "SwiftUI",
    "AppKit",
    "Foundation",
    "Observation",
    "OSLog",
    "Darwin",
    "UniformTypeIdentifiers",
    "Swift",
}

CONTEXT_NOISE_RE = re.compile(
    r"spec/phase-|\b(?:Phase|Фаза|Slice|Слайс|Раздел)\b", re.IGNORECASE
)
HEADER_TEMPORAL_RE = re.compile(
    r"\b(?:Phase\s*\d|Slice\s*\d|Фаза\s*\d|Слайс\s*\d)\b|spec/", re.IGNORECASE
)
BOILERPLATE_CONTEXT_RE = re.compile(
    r"^Модуль [A-Za-z]+(\s*\([^)]+\))?\s+пакета AgenticFactoryKit\.?$"
)
CYRILLIC_RE = re.compile(r"[А-Яа-яЁё]")
IMPORT_RE = re.compile(
    r"^\s*(?:(public|package|internal|private|fileprivate)\s+)?(?:(@preconcurrency)\s+)?import\s+([A-Za-z0-9_]+)"
)
PUBLIC_DECL_RE = re.compile(
    r"^\s*(?:@[A-Za-z0-9_]+(?:\([^)]*\))?\s+)*(public|open)\s+(?!import\b)"
)
PACKAGE_TYPE_DECL_RE = re.compile(
    r"^\s*(?:@[A-Za-z0-9_()\s]+\s+)*(?:nonisolated\s+)?package\s+(?:final\s+|indirect\s+)?(?:struct|class|actor|enum|protocol)\s+([A-Za-z_][A-Za-z0-9_]*)\b"
)
LEGACY_SWIFTUI_RE = re.compile(
    r"\b(?:ObservableObject|@Published|@StateObject|@ObservedObject|@EnvironmentObject|AnyView|NavigationView|PreviewProvider)\b"
)
LEGACY_MODIFIER_RE = re.compile(
    r"(?:\.foregroundColor\s*\(|\.cornerRadius\s*\(|\.id\s*\(\s*UUID\s*\(\s*\)\s*\))"
)
LEGACY_CONCURRENCY_RE = re.compile(
    r"(?:\bDispatchQueue\.(?:main|global)\b|\bNSLock\b|\bos_unfair_lock\b|\bTask\.sleep\s*\(\s*nanoseconds:)"
)
XCTEST_BAN_RE = re.compile(
    r"(?:\bimport\s+XCTest\b|\bXCTestCase\b|\bXCTAssert\w*\b|\bXCTFail\b|\bXCTUnwrap\b)"
)
RAW_SYMBOL_CALL_RE = re.compile(
    r'(?:Image\(\s*systemName:|Label\([^)]*systemImage:)\s*"[^"]+"'
)
BORDERED_STYLE_RE = re.compile(r"\.buttonStyle\(\s*\.(?:bordered|borderedProminent)\b")
RAW_BW_COLOR_RE = re.compile(r"\bColor\.(?:black|white)\b")
RAW_CUSTOM_COLOR_RE = re.compile(
    r"(?:\bColor\s*\(\s*(?:hex|red|\.sRGB)\b"
    r"|\bNSColor\s*\(\s*(?:red|calibratedRed|srgbRed|deviceRed|white|calibratedWhite|deviceWhite|hue|calibratedHue|colorLiteralRed)\b"
    r"|\#colorLiteral\s*\()"
)

CPD_WHITELIST_PAIR = {
    "Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Runners/AgentCognitiveGraphRunner.swift",
    "Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Runners/AgentReActLoopRunner.swift",
}


def _issue(issues, rel, line_no, tag, detail=""):
    loc = f"{rel}:{line_no}" if line_no else rel
    suffix = f" ({detail})" if detail else ""
    issues.append((rel, line_no or 1, tag, f"[{tag}] {loc}{suffix}"))


def _check_imports(rel, area, target, code_lines, issues):
    if area not in ("App", "Sources"):
        return
    for idx, line in enumerate(code_lines, 1):
        m = IMPORT_RE.match(line)
        if not m:
            continue
        access, preconc, mod = m.group(1), m.group(2), m.group(3)
        if preconc:
            _issue(issues, rel, idx, "FORBIDDEN_PRECONCURRENCY_IMPORT", mod)
        if mod == "Combine":
            _issue(issues, rel, idx, "FORBIDDEN_COMBINE_IMPORT")

        if area == "App" and mod != "AppComposition" and mod not in ALLOWED_APP_APPLE_FRAMEWORKS:
            _issue(issues, rel, idx, "FORBIDDEN_IMPORT_IN_APP", mod)

        if area == "Sources":
            if mod in ENCAPSULATED_SDKS and access != "internal":
                _issue(issues, rel, idx, "MISSING_INTERNAL_IMPORT", f"use 'internal import {mod}'")
            if mod == "MCP" and target != "EngineRuntime":
                _issue(issues, rel, idx, "MCP_OUTSIDE_ENGINE_RUNTIME")
            if mod == "Containerization" and target != "EngineSandbox":
                _issue(issues, rel, idx, "CONTAINERIZATION_OUTSIDE_ENGINE_SANDBOX")
            if mod == "SwiftTerm" and target != "FeatureTerminal":
                _issue(issues, rel, idx, "SWIFTTERM_OUTSIDE_TERMINAL")
            if mod == "STTextView" and target != "FeatureSourceControl":
                _issue(issues, rel, idx, "STTEXTVIEW_OUTSIDE_SOURCE_CONTROL")
            if mod == "Charts" and not rel.startswith(
                "Packages/AgenticFactoryKit/Sources/FeatureOrchestration/Telemetry/"
            ):
                _issue(issues, rel, idx, "CHARTS_OUTSIDE_TELEMETRY")
            if mod == "WebKit" and not rel.startswith(
                "Packages/AgenticFactoryKit/Sources/EngineSandbox/BrowserSandbox/"
            ):
                _issue(issues, rel, idx, "WEBKIT_OUTSIDE_BROWSER_SANDBOX")
            if mod == "AppKit" and (
                rel.startswith("Packages/AgenticFactoryKit/Sources/EngineSandbox/MicroVM/")
                or rel.startswith("Packages/AgenticFactoryKit/Sources/PlatformServices/Keychain/")
            ):
                _issue(issues, rel, idx, "APPKIT_IN_FORBIDDEN_SUBMODULE")

            if target == "CommonFoundation" and mod in (
                {"Domain", "PresentationState", "DesignSystem", "AppComposition", "SwiftUI", "AppKit", "WebKit"}
                | ENGINE_LAYERS
                | FEATURE_TARGETS
            ):
                _issue(issues, rel, idx, f"FORBIDDEN_IMPORT_IN_FOUNDATION:{mod}")
            elif target == "Domain" and mod in (
                {"PresentationState", "DesignSystem", "AppComposition", "SwiftUI", "AppKit", "WebKit"}
                | ENGINE_LAYERS
                | FEATURE_TARGETS
            ):
                _issue(issues, rel, idx, f"FORBIDDEN_IMPORT_IN_DOMAIN:{mod}")
            elif target in (ENGINE_LAYERS - {"EngineRuntime"}) and mod in (
                {"EngineRuntime", "PresentationState", "DesignSystem", "AppComposition", "SwiftUI"}
                | FEATURE_TARGETS
            ):
                _issue(issues, rel, idx, f"FORBIDDEN_IMPORT_IN_ENGINE:{target}:{mod}")
            elif target == "EngineRuntime" and mod in (
                {"PresentationState", "DesignSystem", "AppComposition", "SwiftUI", "AppKit", "WebKit"}
                | FEATURE_TARGETS
            ):
                _issue(issues, rel, idx, f"FORBIDDEN_IMPORT_IN_RUNTIME:{mod}")
            elif target == "PresentationState" and mod in (
                {"SwiftUI", "AppKit", "WebKit", "DesignSystem", "AppComposition"}
                | ENGINE_LAYERS
                | FEATURE_TARGETS
            ):
                _issue(issues, rel, idx, f"FORBIDDEN_IMPORT_IN_STATE:{mod}")
            elif target == "DesignSystem":
                if mod in ({"PresentationState", "AppComposition"} | ENGINE_LAYERS | FEATURE_TARGETS):
                    _issue(issues, rel, idx, f"FORBIDDEN_IMPORT_IN_DS:{mod}")
                if mod == "AppKit" and access in ("package", "public"):
                    _issue(issues, rel, idx, "LEAKED_APPKIT_IN_DS")
            elif target in FEATURE_TARGETS:
                if mod in (ENGINE_LAYERS | {"AppComposition", "MCP"}):
                    _issue(issues, rel, idx, f"FORBIDDEN_IMPORT_IN_FEATURE:{mod}")
                if mod in FEATURE_TARGETS and mod != target:
                    _issue(issues, rel, idx, f"HORIZONTAL_FEATURE_IMPORT:{target}->{mod}")


def _check_redundant_ext_access(rel, raw_lines, issues):
    in_ext = None
    brace_depth = 0
    for idx, ln in enumerate(raw_lines, 1):
        code = re.sub(r"//.*", "", ln)
        m_ext = re.match(r"^\s*(package|public)\s+extension\b", code)
        if in_ext is None and m_ext:
            in_ext = m_ext.group(1)
            brace_depth = code.count("{") - code.count("}")
            continue
        if in_ext is not None:
            if brace_depth == 1 and re.match(
                rf"^\s*{in_ext}\s+(?:static\s+)?(?:func|var|let|subscript)\b", code
            ):
                _issue(issues, rel, idx, f"REDUNDANT_{in_ext.upper()}_IN_EXT")
            brace_depth += code.count("{") - code.count("}")
            if brace_depth <= 0:
                in_ext = None


def _check_aboutme_header(fpath, rel, area, raw_lines, issues):
    if area not in ("App", "Sources", "Tests"):
        return
    if len(raw_lines) < 4 or not (
        raw_lines[0].startswith("// ABOUTME: ")
        and raw_lines[1].startswith("// ROLE: ")
        and raw_lines[2].startswith("// BOUNDARIES: ")
        and raw_lines[3].startswith("// CONTEXT: ")
    ):
        _issue(issues, rel, 1, "MISSING_ABOUTME")
        return

    if area == "Tests":
        if CONTEXT_NOISE_RE.search(raw_lines[3]):
            _issue(issues, rel, 4, "PROCESS_NOISE_IN_CONTEXT", raw_lines[3].strip())
        return

    aboutme_val = raw_lines[0][len("// ABOUTME: ") :].strip()
    role_val = raw_lines[1][len("// ROLE: ") :].strip()
    boundaries_val = raw_lines[2][len("// BOUNDARIES: ") :].strip()
    context_val = raw_lines[3][len("// CONTEXT: ") :].strip()

    expected_path = (
        rel.replace(os.sep, "/")
        if area == "App"
        else os.path.relpath(fpath, SOURCES_DIR).replace(os.sep, "/")
    )
    if aboutme_val != expected_path:
        _issue(
            issues,
            rel,
            1,
            "WRONG_ABOUTME_PATH",
            f"expected '{expected_path}', got '{aboutme_val}'",
        )
    if ".context/" in context_val:
        _issue(issues, rel, 4, "RAW_CONTEXT_PATH_IN_HEADER", context_val)
    for idx, hdr_ln in enumerate(raw_lines[:4], 1):
        if HEADER_TEMPORAL_RE.search(hdr_ln):
            _issue(issues, rel, idx, "TEMPORAL_LABEL_IN_HEADER", hdr_ln.strip())
    if CONTEXT_NOISE_RE.search(raw_lines[3]) and not HEADER_TEMPORAL_RE.search(raw_lines[3]):
        _issue(issues, rel, 4, "PROCESS_NOISE_IN_CONTEXT", raw_lines[3].strip())
    if BOILERPLATE_CONTEXT_RE.match(context_val):
        _issue(issues, rel, 4, "BOILERPLATE_CONTEXT_HEADER", context_val)
    if not CYRILLIC_RE.search(f"{role_val} {boundaries_val} {context_val}"):
        _issue(
            issues,
            rel,
            2,
            "ENGLISH_ONLY_ABOUTME_HEADER",
            "ROLE/BOUNDARIES/CONTEXT must contain Cyrillic text",
        )


def _audit_swift_file(fpath, area, target, issues, near_ceiling):
    rel = os.path.relpath(fpath, ROOT)
    if os.path.basename(fpath).endswith("Module.swift"):
        _issue(issues, rel, 1, "LEFTOVER_PLACEHOLDER")
        return False

    raw_lines = open(fpath, encoding="utf-8").read().splitlines()
    n = len(raw_lines)
    if n > 500:
        _issue(issues, rel, n, "LINE_CEILING >500", f"{n} lines")
    elif n >= 450:
        near_ceiling.append((n, rel))

    if rel == "App/Entry/AppRootView.swift" and n > 60:
        _issue(issues, rel, n, "APP_ROOT_VIEW_CEILING >60", f"{n} lines")

    _check_aboutme_header(fpath, rel, area, raw_lines, issues)

    code_lines = [re.sub(r"//.*", "", ln) for ln in raw_lines]
    _check_imports(rel, area, target, code_lines, issues)

    is_symbol_catalog = rel.startswith(
        "Packages/AgenticFactoryKit/Sources/DesignSystem/Tokens/AppSymbols"
    )

    for idx, ln in enumerate(code_lines, 1):
        if area == "Sources":
            if re.search(r"\bBundle\.main\b", ln):
                _issue(issues, rel, idx, "FORBIDDEN_BUNDLE_MAIN")
            if re.search(r"\b(fatalError|print|NSLog)\s*\(", ln):
                _issue(issues, rel, idx, "FORBIDDEN_DEBUG_CALL")
            if target != "AppComposition" and PUBLIC_DECL_RE.match(ln):
                _issue(issues, rel, idx, "FORBIDDEN_PUBLIC_OUTSIDE_COMPOSITION")
            if target != "DesignSystem" and RAW_CUSTOM_COLOR_RE.search(ln):
                _issue(issues, rel, idx, "RAW_COLOR_OUTSIDE_DS")

        if area in ("App", "Sources"):
            if LEGACY_SWIFTUI_RE.search(ln):
                _issue(issues, rel, idx, "LEGACY_SWIFTUI_API")
            if LEGACY_MODIFIER_RE.search(ln):
                _issue(issues, rel, idx, "LEGACY_SWIFTUI_MODIFIER")
            if LEGACY_CONCURRENCY_RE.search(ln):
                _issue(issues, rel, idx, "LEGACY_CONCURRENCY_PRIMITIVE")
            if area == "Sources" and re.search(r"\bDispatchSemaphore\b", ln):
                _issue(issues, rel, idx, "FORBIDDEN_DISPATCH_SEMAPHORE")
            if area == "Sources" and target in ENGINE_LAYERS and re.search(r"\bMainActor\.run\b", ln):
                _issue(issues, rel, idx, "FORBIDDEN_MAINACTOR_RUN_IN_ENGINE")
            if not is_symbol_catalog:
                if re.search(r"\benum\s+Symbols\b", ln):
                    _issue(issues, rel, idx, "LOCAL_ENUM_SYMBOLS")
                if RAW_SYMBOL_CALL_RE.search(ln):
                    _issue(issues, rel, idx, "RAW_SF_SYMBOL_LITERAL")
            if BORDERED_STYLE_RE.search(ln):
                _issue(issues, rel, idx, "FORBIDDEN_BORDERED_BUTTON_STYLE")
            if (target in FEATURE_TARGETS or target == "AppComposition") and RAW_BW_COLOR_RE.search(ln):
                _issue(issues, rel, idx, "RAW_COLOR_BW_IN_UI")

        if area == "Tests" and XCTEST_BAN_RE.search(ln):
            _issue(issues, rel, idx, "FORBIDDEN_XCTEST_IN_UNIT_TESTS")

    for idx, ln in enumerate(raw_lines, 1):
        if ln.strip().startswith("//") and re.search(r"\b(TODO|FIXME|HACK|XXX)\b", ln):
            _issue(issues, rel, idx, "COMMENT_MARKER")
        if area in ("App", "Sources"):
            if "periphery:ignore" in ln:
                _issue(issues, rel, idx, "FORBIDDEN_PERIPHERY_IGNORE")
            if re.search(
                r"swiftlint:disable[^\n]*\b("
                r"function_parameter_count|cyclomatic_complexity|function_body_length|"
                r"closure_body_length|force_unwrapping|force_try|force_cast|"
                r"no_magic_numbers|empty_count|implicitly_unwrapped_optional|"
                r"nesting|large_tuple|fatal_error_message"
                r")\b",
                ln,
            ):
                _issue(issues, rel, idx, "FORBIDDEN_SWIFTLINT_DISABLE")

    _check_redundant_ext_access(rel, raw_lines, issues)
    return True


def audit_xcstrings():
    """Verify Localizable.xcstrings has 0 empty/temp keys and 100% en+ru parity."""
    issues = []
    rel_xc = os.path.relpath(XCSTRINGS_PATH, ROOT)
    if not os.path.exists(XCSTRINGS_PATH):
        _issue(issues, rel_xc, 1, "MISSING_XCSTRINGS")
        return 0, issues
    data = json.load(open(XCSTRINGS_PATH, encoding="utf-8"))
    strings = data.get("strings", {})
    for key, val in strings.items():
        if not key.strip():
            _issue(issues, rel_xc, 1, "XCSTRINGS_EMPTY_KEY")
            continue
        if key.startswith("smoke.") or key == "placeholder" or key.startswith("placeholder."):
            _issue(issues, rel_xc, 1, "XCSTRINGS_TEMP_KEY", key)
        locs = val.get("localizations", {})
        en_val = locs.get("en", {}).get("stringUnit", {}).get("value", "")
        ru_val = locs.get("ru", {}).get("stringUnit", {}).get("value", "")
        if not en_val:
            _issue(issues, rel_xc, 1, "XCSTRINGS_MISSING_EN", key)
        if not ru_val:
            _issue(issues, rel_xc, 1, "XCSTRINGS_MISSING_RU", key)
    return len(strings), issues


def _find_pmd():
    if os.path.exists("/opt/homebrew/bin/pmd"):
        return "/opt/homebrew/bin/pmd"
    return shutil.which("pmd")


def _parse_cpd_groups(output):
    groups = []
    pattern = re.compile(
        r"Found a (\d+) line \((\d+) tokens\) duplication in the following files:\s*\n"
        r"((?:Starting at line \d+ of .*\n)+)"
    )
    for lines_cnt, tokens_cnt, locs_raw in pattern.findall(output):
        locs = re.findall(r"Starting at line (\d+) of (.+)", locs_raw)
        rel_locs = [(int(ln), os.path.relpath(p.strip(), ROOT)) for ln, p in locs]
        groups.append((int(lines_cnt), int(tokens_cnt), rel_locs))
    return groups


def run_pmd_cpd(cpd_tokens=100):
    """Run Homebrew PMD CPD on App+Sources and Tests separately."""
    pmd_bin = _find_pmd()
    if not pmd_bin:
        return ["PMD CPD: skipped (pmd binary not found)"], []

    issues = []
    summary = []
    scans = [
        ("App+Sources", [APP_DIR, SOURCES_DIR]),
        ("Tests", [TESTS_DIR]),
    ]
    for label, dirs in scans:
        cmd = [
            pmd_bin,
            "cpd",
            "--minimum-tokens",
            str(cpd_tokens),
            "--language",
            "swift",
            "--no-fail-on-violation",
        ]
        for d in dirs:
            cmd.extend(["--dir", d])
        proc = subprocess.run(cmd, capture_output=True, text=True)
        groups = _parse_cpd_groups(proc.stdout)
        summary.append(f"PMD CPD ({label}, >= {cpd_tokens} tok): {len(groups)} clone group(s)")
        for lines_cnt, tokens_cnt, locs in groups:
            loc_paths = {p for _, p in locs}
            whitelisted = label == "App+Sources" and loc_paths == CPD_WHITELIST_PAIR
            tag = " [WHITELISTED]" if whitelisted else ""
            loc_str = " <-> ".join(f"{p}#L{ln}" for ln, p in locs)
            summary.append(f"  - [{lines_cnt}L/{tokens_cnt}tok]{tag} {loc_str}")
            if not whitelisted:
                first_ln, first_rel = locs[0]
                _issue(issues, first_rel, first_ln, f"PMD_CPD_CLONE:{label}:{tokens_cnt}tok", loc_str)
    return summary, issues


def _check_cross_target_package_visibility(issues):
    """Flag top-level 'package' types in Sources/ never referenced outside their declaring target or its package API."""
    target_texts = {}
    target_api_sig_texts = {}
    decls = []
    pkg_sig_re = re.compile(r"^\s*(?:@[A-Za-z0-9_()\s]+\s+)*(?:nonisolated\s+|mutating\s+|override\s+)*(?:package|public)\b")
    for t in ALL_SOURCE_TARGETS:
        tdir = os.path.join(SOURCES_DIR, t)
        chunks = []
        sig_chunks = []
        for f in sorted(glob.glob(os.path.join(tdir, "**/*.swift"), recursive=True)):
            rel = os.path.relpath(f, ROOT)
            lines = [re.sub(r"//.*", "", ln) for ln in open(f, encoding="utf-8").read().splitlines()]
            chunks.append("\n".join(lines))
            i = 0
            ext_depth = 0
            in_pkg_ext = False
            while i < len(lines):
                ln = lines[i]
                if not in_pkg_ext and re.match(r"^\s*(?:@[A-Za-z0-9_()\s]+\s+)*(?:package|public)\s+extension\b", ln):
                    in_pkg_ext = True
                    ext_depth = ln.count("{") - ln.count("}")
                    i += 1
                    continue
                m = PACKAGE_TYPE_DECL_RE.match(ln)
                is_pkg_ext_member = in_pkg_ext and ext_depth == 1 and re.match(
                    r"^\s*(?:@[A-Za-z0-9_()\s]+\s+)*(?:nonisolated\s+|mutating\s+)*(?!private\b|fileprivate\b|internal\b)(?:static\s+)?(?:func|var|let|subscript|case)\b",
                    ln,
                )
                is_enum_case = re.match(r"^\s*case\s+[A-Za-z_][A-Za-z0-9_]*\s*\(", ln)
                if m:
                    decls.append((t, rel, i + 1, m.group(1)))
                    hdr = ln.split(m.group(1), 1)[1]
                    while "{" not in hdr and i + 1 < len(lines):
                        i += 1
                        hdr += " " + lines[i]
                        if in_pkg_ext:
                            ext_depth += lines[i].count("{") - lines[i].count("}")
                    sig_chunks.append(hdr.split("{", 1)[0])
                elif pkg_sig_re.match(ln) or is_pkg_ext_member or is_enum_case:
                    buf = ln
                    paren = ln.count("(") - ln.count(")")
                    if in_pkg_ext:
                        ext_depth += ln.count("{") - ln.count("}")
                    while (paren > 0 or ("func " in buf and "{" not in buf)) and i + 1 < len(lines):
                        i += 1
                        buf += " " + lines[i]
                        paren += lines[i].count("(") - lines[i].count(")")
                        if in_pkg_ext:
                            ext_depth += lines[i].count("{") - lines[i].count("}")
                    sig_chunks.append(buf.split("{", 1)[0])
                    if in_pkg_ext and ext_depth <= 0:
                        in_pkg_ext = False
                    i += 1
                    continue
                if in_pkg_ext:
                    ext_depth += ln.count("{") - ln.count("}")
                    if ext_depth <= 0:
                        in_pkg_ext = False
                i += 1
        target_texts[t] = set(re.findall(r"\b[A-Za-z_][A-Za-z0-9_]*\b", "\n".join(chunks)))
        target_api_sig_texts[t] = set(re.findall(r"\b[A-Za-z_][A-Za-z0-9_]*\b", "\n".join(sig_chunks)))

    external_idents = set()
    ident_re = re.compile(r"\b[A-Za-z_][A-Za-z0-9_]*\b")
    for f in sorted(
        glob.glob(os.path.join(APP_DIR, "**/*.swift"), recursive=True)
        + glob.glob(os.path.join(TESTS_DIR, "**/*.swift"), recursive=True)
    ):
        cleaned = "\n".join(re.sub(r"//.*", "", ln) for ln in open(f, encoding="utf-8").read().splitlines())
        external_idents.update(ident_re.findall(cleaned))

    for decl_target, rel, idx, type_name in decls:
        if type_name in external_idents:
            continue
        if any(type_name in idents for t, idents in target_texts.items() if t != decl_target):
            continue
        if type_name in target_api_sig_texts[decl_target]:
            continue
        _issue(issues, rel, idx, "REDUNDANT_PACKAGE_VISIBILITY", f"{type_name} only used inside {decl_target}")


def run_audit(targets=None, allow_cutover=False, skip_pmd=False, cpd_tokens=100, xcode_format=False):
    """Run full or targeted architectural audit. Returns (exit_code, report_lines)."""
    issues = []
    near_ceiling = []
    checked = 0
    full_mode = not targets

    if full_mode:
        scan_app = True
        src_targets = list(ALL_SOURCE_TARGETS)
        test_targets = list(ALL_TEST_TARGETS)
    else:
        target_set = set(targets)
        scan_app = "App" in target_set
        src_targets = [t for t in targets if os.path.isdir(os.path.join(SOURCES_DIR, t))]
        test_targets = [t for t in targets if os.path.isdir(os.path.join(TESTS_DIR, t))]

    if scan_app and os.path.isdir(APP_DIR):
        for f in sorted(glob.glob(os.path.join(APP_DIR, "**/*.swift"), recursive=True)):
            if _audit_swift_file(f, "App", "App", issues, near_ceiling):
                checked += 1

    for t in src_targets:
        tdir = os.path.join(SOURCES_DIR, t)
        for f in sorted(glob.glob(os.path.join(tdir, "**/*.swift"), recursive=True)):
            if _audit_swift_file(f, "Sources", t, issues, near_ceiling):
                checked += 1

    for t in test_targets:
        tdir = os.path.join(TESTS_DIR, t)
        for f in sorted(glob.glob(os.path.join(tdir, "**/*.swift"), recursive=True)):
            if _audit_swift_file(f, "Tests", t, issues, near_ceiling):
                checked += 1

    if full_mode:
        _check_cross_target_package_visibility(issues)

    xc_count = None
    if full_mode or (targets and "DesignSystem" in targets):
        xc_count, xc_issues = audit_xcstrings()
        issues.extend(xc_issues)

    cpd_summary = []
    if not skip_pmd:
        cpd_summary, cpd_issues = run_pmd_cpd(cpd_tokens=cpd_tokens)
        issues.extend(cpd_issues)

    if xcode_format:
        out = [f"{os.path.join(ROOT, r)}:{ln}: error: {msg}" for r, ln, _, msg in issues]
        return (1 if issues else 0), out

    scope_desc = (
        f"App + {len(src_targets)} Sources + {len(test_targets)} Tests"
        if full_mode
        else ", ".join(targets)
    )
    lines = [f"Audited {checked} Swift files ({scope_desc})."]
    if near_ceiling:
        near_ceiling.sort(reverse=True)
        lines.append(
            f"Near-ceiling files (450..500L): {len(near_ceiling)} "
            f"(top: {', '.join(f'{os.path.basename(p)}={c}L' for c, p in near_ceiling[:5])})"
        )
    if xc_count is not None:
        lines.append(f"Localizable.xcstrings: {xc_count} keys checked (en/ru parity).")
    lines.extend(cpd_summary)
    if issues:
        lines.append(f"FOUND {len(issues)} ISSUES:")
        for _, _, _, msg in issues:
            lines.append(f"  - {msg}")
        return 1, lines
    lines.append("STATIC AUDIT PASSED: 0 issues!")
    return 0, lines
