#!/usr/bin/env python3
"""Static architecture, hygiene, localization, and PMD CPD audit engine for AgenticFactoryKit."""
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

PROTECTED_PREFIXES = (
    "agentic-factory/",
    "agentic-factoryTests/",
    "agentic-factoryUITests/",
    ".context/",
)

CONTEXT_NOISE_RE = re.compile(
    r"spec/phase-|\b(?:Phase|Фаза|Slice|Слайс|Раздел)\b", re.IGNORECASE
)
IMPORT_RE = re.compile(
    r"^\s*(?:(public|package|internal|private|fileprivate)\s+)?(?:(@preconcurrency)\s+)?import\s+([A-Za-z0-9_]+)"
)
PUBLIC_DECL_RE = re.compile(
    r"^\s*(?:@[A-Za-z0-9_]+(?:\([^)]*\))?\s+)*(public|open)\s+(?!import\b)"
)
LEGACY_SWIFTUI_RE = re.compile(
    r"\b(?:ObservableObject|@Published|@StateObject|@ObservedObject|@EnvironmentObject|AnyView)\b"
)
RAW_SYMBOL_CALL_RE = re.compile(
    r'(?:Image\(\s*systemName:|Label\([^)]*systemImage:)\s*"[^"]+"'
)
BORDERED_STYLE_RE = re.compile(r"\.buttonStyle\(\s*\.(?:bordered|borderedProminent)\b")
RAW_BW_COLOR_RE = re.compile(r"\bColor\.(?:black|white)\b")

CPD_WHITELIST_PAIR = {
    "Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Runners/AgentCognitiveGraphRunner.swift",
    "Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Runners/AgentReActLoopRunner.swift",
}


def _check_imports(rel, area, target, text, issues):
    if area != "Sources":
        return
    for line in text.splitlines():
        m = IMPORT_RE.match(line)
        if not m:
            continue
        access, preconc, mod = m.group(1), m.group(2), m.group(3)
        if preconc:
            issues.append(f"[FORBIDDEN_PRECONCURRENCY_IMPORT] {rel}: {mod}")
        if mod == "MCP" and target != "EngineRuntime":
            issues.append(f"[MCP_OUTSIDE_ENGINE_RUNTIME] {rel}")
        if mod == "SwiftTerm" and target != "FeatureTerminal":
            issues.append(f"[SWIFTTERM_OUTSIDE_TERMINAL] {rel}")
        if mod == "STTextView" and target != "FeatureSourceControl":
            issues.append(f"[STTEXTVIEW_OUTSIDE_SOURCE_CONTROL] {rel}")

        if target == "CommonFoundation" and mod in (
            {"Domain", "PresentationState", "DesignSystem", "AppComposition", "SwiftUI", "AppKit", "WebKit"}
            | ENGINE_LAYERS
            | FEATURE_TARGETS
        ):
            issues.append(f"[FORBIDDEN_IMPORT_IN_FOUNDATION:{mod}] {rel}")
        elif target == "Domain" and mod in (
            {"PresentationState", "DesignSystem", "AppComposition", "SwiftUI", "AppKit", "WebKit"}
            | ENGINE_LAYERS
            | FEATURE_TARGETS
        ):
            issues.append(f"[FORBIDDEN_IMPORT_IN_DOMAIN:{mod}] {rel}")
        elif target in (ENGINE_LAYERS - {"EngineRuntime"}) and mod in (
            {"EngineRuntime", "PresentationState", "DesignSystem", "AppComposition", "SwiftUI"}
            | FEATURE_TARGETS
        ):
            issues.append(f"[FORBIDDEN_IMPORT_IN_ENGINE:{target}:{mod}] {rel}")
        elif target == "EngineRuntime" and mod in (
            {"PresentationState", "DesignSystem", "AppComposition", "SwiftUI", "AppKit", "WebKit"}
            | FEATURE_TARGETS
        ):
            issues.append(f"[FORBIDDEN_IMPORT_IN_RUNTIME:{mod}] {rel}")
        elif target == "PresentationState" and mod in (
            {"SwiftUI", "AppKit", "WebKit", "DesignSystem", "AppComposition"}
            | ENGINE_LAYERS
            | FEATURE_TARGETS
        ):
            issues.append(f"[FORBIDDEN_IMPORT_IN_STATE:{mod}] {rel}")
        elif target == "DesignSystem":
            if mod in ({"PresentationState", "AppComposition"} | ENGINE_LAYERS | FEATURE_TARGETS):
                issues.append(f"[FORBIDDEN_IMPORT_IN_DS:{mod}] {rel}")
            if mod == "AppKit" and access in ("package", "public"):
                issues.append(f"[LEAKED_APPKIT_IN_DS] {rel}")
        elif target in FEATURE_TARGETS:
            if mod in (ENGINE_LAYERS | {"AppComposition", "MCP"}):
                issues.append(f"[FORBIDDEN_IMPORT_IN_FEATURE:{mod}] {rel}")
            if mod in FEATURE_TARGETS and mod != target:
                issues.append(f"[HORIZONTAL_FEATURE_IMPORT:{target}->{mod}] {rel}")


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
                issues.append(f"[REDUNDANT_{in_ext.upper()}_IN_EXT] {rel}:{idx}")
            brace_depth += code.count("{") - code.count("}")
            if brace_depth <= 0:
                in_ext = None


def _audit_swift_file(fpath, area, target, issues):
    rel = os.path.relpath(fpath, ROOT)
    if os.path.basename(fpath).endswith("Module.swift"):
        issues.append(f"[LEFTOVER_PLACEHOLDER] {rel}")
        return False

    raw_lines = open(fpath, encoding="utf-8").read().splitlines()
    n = len(raw_lines)
    if n > 500:
        issues.append(f"[LINE_CEILING >500] {rel}: {n} lines")
    if rel == "App/Entry/AppRootView.swift" and n > 60:
        issues.append(f"[APP_ROOT_VIEW_CEILING >60] {rel}: {n} lines")

    if area in ("Sources", "Tests"):
        if len(raw_lines) < 4 or not (
            raw_lines[0].startswith("// ABOUTME: ")
            and raw_lines[1].startswith("// ROLE: ")
            and raw_lines[2].startswith("// BOUNDARIES: ")
            and raw_lines[3].startswith("// CONTEXT: ")
        ):
            issues.append(f"[MISSING_ABOUTME] {rel}")
        elif CONTEXT_NOISE_RE.search(raw_lines[3]):
            issues.append(f"[PROCESS_NOISE_IN_CONTEXT] {rel}: {raw_lines[3].strip()}")

    code_lines = [re.sub(r"//.*", "", ln) for ln in raw_lines]
    text = "\n".join(code_lines)

    _check_imports(rel, area, target, text, issues)

    if area == "Sources":
        if re.search(r"\bBundle\.main\b", text):
            issues.append(f"[FORBIDDEN_BUNDLE_MAIN] {rel}")
        if re.search(r"\b(fatalError|print|NSLog)\s*\(", text):
            issues.append(f"[FORBIDDEN_DEBUG_CALL] {rel}")
        if target != "AppComposition":
            for idx, ln in enumerate(code_lines, 1):
                if PUBLIC_DECL_RE.match(ln):
                    issues.append(f"[FORBIDDEN_PUBLIC_OUTSIDE_COMPOSITION] {rel}:{idx}")

    if area in ("App", "Sources"):
        if LEGACY_SWIFTUI_RE.search(text):
            issues.append(f"[LEGACY_SWIFTUI_API] {rel}")
        is_symbol_catalog = rel.startswith(
            "Packages/AgenticFactoryKit/Sources/DesignSystem/Tokens/AppSymbols"
        )
        if not is_symbol_catalog:
            if re.search(r"\benum\s+Symbols\b", text):
                issues.append(f"[LOCAL_ENUM_SYMBOLS] {rel}")
            if RAW_SYMBOL_CALL_RE.search(text):
                issues.append(f"[RAW_SF_SYMBOL_LITERAL] {rel}")
        if BORDERED_STYLE_RE.search(text):
            issues.append(f"[FORBIDDEN_BORDERED_BUTTON_STYLE] {rel}")
        if target in FEATURE_TARGETS or target == "AppComposition":
            if RAW_BW_COLOR_RE.search(text):
                issues.append(f"[RAW_COLOR_BW_IN_UI] {rel}")

    for idx, ln in enumerate(raw_lines, 1):
        if ln.strip().startswith("//") and re.search(r"\b(TODO|FIXME|HACK|XXX)\b", ln):
            issues.append(f"[COMMENT_MARKER] {rel}:{idx}")

    _check_redundant_ext_access(rel, raw_lines, issues)
    return True


def audit_xcstrings():
    """Verify Localizable.xcstrings has 0 empty/temp keys and 100% en+ru parity."""
    issues = []
    if not os.path.exists(XCSTRINGS_PATH):
        return 0, [f"[MISSING_XCSTRINGS] {XCSTRINGS_PATH}"]
    data = json.load(open(XCSTRINGS_PATH, encoding="utf-8"))
    strings = data.get("strings", {})
    for key, val in strings.items():
        if not key.strip():
            issues.append("[XCSTRINGS_EMPTY_KEY] ''")
            continue
        if key.startswith("smoke.") or key == "placeholder" or key.startswith("placeholder."):
            issues.append(f"[XCSTRINGS_TEMP_KEY] {key}")
        locs = val.get("localizations", {})
        en_val = locs.get("en", {}).get("stringUnit", {}).get("value", "")
        ru_val = locs.get("ru", {}).get("stringUnit", {}).get("value", "")
        if not en_val:
            issues.append(f"[XCSTRINGS_MISSING_EN] {key}")
        if not ru_val:
            issues.append(f"[XCSTRINGS_MISSING_RU] {key}")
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
                issues.append(f"[PMD_CPD_CLONE:{label}:{tokens_cnt}tok] {loc_str}")
    return summary, issues


def run_audit(targets=None, allow_cutover=False, skip_pmd=False, cpd_tokens=100):
    """Run full or targeted architectural audit. Returns (exit_code, report_lines)."""
    issues = []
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
            if _audit_swift_file(f, "App", "App", issues):
                checked += 1

    for t in src_targets:
        tdir = os.path.join(SOURCES_DIR, t)
        for f in sorted(glob.glob(os.path.join(tdir, "**/*.swift"), recursive=True)):
            if _audit_swift_file(f, "Sources", t, issues):
                checked += 1

    for t in test_targets:
        tdir = os.path.join(TESTS_DIR, t)
        for f in sorted(glob.glob(os.path.join(tdir, "**/*.swift"), recursive=True)):
            if _audit_swift_file(f, "Tests", t, issues):
                checked += 1

    xc_count = None
    if full_mode or (targets and "DesignSystem" in targets):
        xc_count, xc_issues = audit_xcstrings()
        issues.extend(xc_issues)

    if not allow_cutover:
        st = subprocess.check_output(["git", "-C", ROOT, "status", "--porcelain"], text=True)
        for ln in st.splitlines():
            path = ln[3:]
            if path.startswith(PROTECTED_PREFIXES):
                issues.append(f"[PROTECTED_PATH_MODIFIED] {ln}")

    cpd_summary = []
    if not skip_pmd:
        cpd_summary, cpd_issues = run_pmd_cpd(cpd_tokens=cpd_tokens)
        issues.extend(cpd_issues)

    scope_desc = (
        f"App + {len(src_targets)} Sources + {len(test_targets)} Tests"
        if full_mode
        else ", ".join(targets)
    )
    lines = [f"Audited {checked} Swift files ({scope_desc})."]
    if xc_count is not None:
        lines.append(f"Localizable.xcstrings: {xc_count} keys checked (en/ru parity).")
    lines.extend(cpd_summary)
    if issues:
        lines.append(f"FOUND {len(issues)} ISSUES:")
        for iss in issues:
            lines.append(f"  - {iss}")
        return 1, lines
    lines.append("STATIC AUDIT PASSED: 0 issues!")
    return 0, lines
