#!/usr/bin/env python3
"""Шаг 03 воркфлоу контекста: строгая 12-контурная валидация целостности графа по SCHEMA.md v3.0 (без записи на диск)."""

import argparse
import glob
import importlib.util
import json
import os
import re
import subprocess
import sys
from typing import Dict, List, Set, Tuple

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))


def _load_step_module(filename: str, mod_name: str):
    spec = importlib.util.spec_from_file_location(mod_name, os.path.join(SCRIPT_DIR, filename))
    module = importlib.util.module_from_spec(spec)
    sys.modules[mod_name] = module
    assert spec.loader is not None
    spec.loader.exec_module(module)
    return module


ALLOWED_ENTITY_TYPES = {"GraphIndex", "System", "Module", "Contract", "Workflow", "DecisionLog"}
ALLOWED_LAYERS = {"Domain", "Infrastructure", "Presentation", "Features", "Composition", "CrossCutting"}
ALLOWED_STATUSES = {"active", "deprecated", "superseded"}
TIER_A_RELATIONS = {"CONTAINS"}
TIER_B_RELATIONS = {"IMPLEMENTS", "USES", "ROUTES_TO", "SUPERSEDES"}
ALL_RELATION_TYPES = TIER_A_RELATIONS | TIER_B_RELATIONS

ALLOWED_EDGE_MATRIX = {
    "GraphIndex": {"CONTAINS": {"System", "DecisionLog"}},
    "System": {"CONTAINS": {"Module", "Workflow", "DecisionLog"}, "USES": {"System"}},
    "Module": {"CONTAINS": {"Module", "Contract", "Workflow", "DecisionLog"}, "IMPLEMENTS": {"Contract"}, "USES": {"Module", "Contract"}},
    "Contract": {},
    "Workflow": {"ROUTES_TO": {"Module", "Contract"}, "USES": {"Module", "Contract"}},
    "DecisionLog": {"SUPERSEDES": {"DecisionLog"}},
}

MAX_CONTAINS_CHILDREN = 10
MAX_LEAF_SOURCE_FILES = 64
MAX_BODY_NON_EMPTY_LINES = 50
STALENESS_COMMIT_THRESHOLD = 5

NON_CODE_FILE_EXTENSIONS = (
    ".md", ".json", ".jsonl", ".yml", ".yaml", ".xcstrings", ".py", ".sh", ".app",
    ".plist", ".xcodeproj", ".xcconfig", ".entitlements", ".sb", ".svg", ".png",
    ".jpg", ".jpeg", ".gif", ".txt", ".log", ".toml", ".html", ".css", ".js",
    ".ts", ".xctest", ".xcassets", ".swiftmodule", ".dylib", ".framework", ".pdf",
)

GHOST_SYMBOL_ALLOWLIST: Set[str] = {
    # Context Graph v3.0 Ontology & Layers
    "GraphIndex", "GraphSpecification", "System", "Module", "Contract", "Workflow",
    "DecisionLog", "CrossCutting", "Domain", "Infrastructure", "Presentation",
    "Features", "Composition", "Obsidian",
    # Swift Language, Stdlib, Concurrency & Compiler Settings
    "Swift", "Sendable", "MainActor", "GlobalActor", "Actor", "Task", "TaskGroup",
    "ThrowingTaskGroup", "DiscardingTaskGroup", "AsyncStream", "AsyncThrowingStream",
    "AsyncSequence", "CheckedContinuation", "UnsafeContinuation", "CancellationError",
    "ContinuousClock", "SuspendingClock", "Duration", "Mutex", "Atomic", "Codable",
    "Encodable", "Decodable", "Equatable", "Hashable", "Comparable", "Identifiable",
    "CustomStringConvertible", "LocalizedError", "Error", "Result", "Optional",
    "String", "Substring", "Character", "StaticString", "Int8", "Int16", "Int32",
    "Int64", "UInt", "UInt8", "UInt16", "UInt32", "UInt64", "Double", "Float",
    "Bool", "Array", "Dictionary", "Set", "Collection", "Sequence", "Range",
    "ClosedRange", "UUID", "Date", "Data", "Decimal", "Locale", "TimeZone",
    "Calendar", "IndexSet", "KeyPath", "WritableKeyPath", "Never", "Void",
    "AnyObject", "AnyHashable", "AnySendable", "SIMD2", "SIMD3", "SIMD4",
    "ExistentialAny", "InternalImportsByDefault", "NonisolatedNonsendingByDefault",
    "StrictConcurrency", "StrictMemorySafety", "UnsafeRawPointer",
    "UnsafeMutableRawPointer", "UnsafePointer", "UnsafeMutablePointer",
    "UnsafeBufferPointer", "UnsafeMutableBufferPointer", "OpaquePointer",
    "Darwin", "Glibc", "Synchronization", "Observation", "Observable",
    "ObservationIgnored", "ObservationTracked", "Testing", "SwiftLanguageMode",
    "IndexStore",
    # Apple Frameworks & Core SDK Types
    "Foundation", "SwiftUI", "AppKit", "WebKit", "Security", "Virtualization",
    "Network", "Charts", "OSLog", "CryptoKit", "CoreGraphics", "CoreFoundation",
    "QuartzCore", "Metal", "UniformTypeIdentifiers", "Combine", "Compression",
    "AVFoundation", "MetricKit", "SpeechAnalyzer", "XCTest", "XCUITest",
    "SwiftTesting",
    "Bundle", "FileManager", "UserDefaults", "URLRequest", "URLResponse",
    "HTTPURLResponse", "URLSession", "URLComponents", "URLError", "CocoaError",
    "NSError", "Process", "Pipe", "FileHandle", "JSONEncoder", "JSONDecoder",
    "PropertyListEncoder", "PropertyListDecoder", "AttributedString",
    "NotificationCenter", "Notification", "DispatchQueue", "DispatchSemaphore",
    "DispatchGroup", "DispatchSource", "DispatchQoS", "OperationQueue", "NSLock",
    "NSRecursiveLock", "RunLoop", "Timer", "Logger", "OSStatus", "NSLog",
    "NSObject", "NSString", "NSData", "NSURL", "NSRegularExpression", "Scanner",
    "ByteCountFormatter", "ISO8601DateFormatter", "DateFormatter", "NumberFormatter",
    "Keychain", "SecItem", "SecKey", "SecTrust", "SecCode", "SecAccessControl",
    "SecurityServer", "NWConnection", "NWListener", "NWEndpoint", "NWParameters",
    "NWPathMonitor", "ProxyConfiguration", "UTType", "SHA256", "SymmetricKey",
    "View", "ViewThatFits", "Scene", "WindowGroup", "Window", "Settings",
    "Commands", "ViewBuilder", "Shape", "Path", "Color", "Image", "Text", "Label",
    "Button", "Toggle", "Picker", "Slider", "TextField", "SecureField",
    "TextEditor", "List", "ScrollView", "ScrollViewReader", "ScrollPosition",
    "VStack", "HStack", "ZStack", "LazyVStack", "LazyHStack", "LazyVGrid",
    "LazyHGrid", "Grid", "GridItem", "GeometryReader", "GeometryProxy", "Canvas",
    "TimelineView", "NavigationSplitView", "NavigationStack", "NavigationView",
    "TabView", "Group", "Section", "Divider", "Spacer", "Capsule", "Circle",
    "Rectangle", "RoundedRectangle", "EmptyView", "AnyView", "AnyShapeStyle",
    "Animatable", "Animation", "Transaction", "Alignment", "EdgeInsets",
    "UnitPoint", "Angle", "Font", "Material", "ColorScheme", "Environment",
    "EnvironmentValues", "State", "Binding", "StateObject", "ObservedObject",
    "EnvironmentObject", "ObservableObject", "Published", "FocusState",
    "FocusedValues", "KeyEquivalent", "AppStorage", "SceneStorage",
    "PreferenceKey", "ViewModifier", "ButtonStyle", "PrimitiveButtonStyle",
    "PreviewProvider", "NSViewRepresentable", "NSViewControllerRepresentable",
    "AttributeGraph",
    "NSApplication", "NSApplicationDelegate", "NSApp", "NSWindow", "NSPanel",
    "NSPopover", "NSView", "NSViewController", "NSTextView", "NSTextStorage",
    "NSLayoutManager", "NSScrollView", "NSSplitView", "NSVisualEffectView",
    "NSGlassEffectView", "NSColor", "NSFont", "NSImage", "NSCursor", "NSEvent",
    "NSMenu", "NSMenuItem", "NSOpenPanel", "NSSavePanel", "NSAlert",
    "NSPasteboard", "NSWorkspace", "NSScreen", "NSAnimationContext",
    "NSAppearance", "NSHostingView", "NSHostingController",
    "NSRunningApplication", "CGFloat", "CGPoint", "CGSize", "CGRect", "CGColor",
    "CGImage", "CGContext", "CGAffineTransform", "CALayer",
    "WKWebView", "WKWebViewConfiguration", "WKWebsiteDataStore",
    "WKContentRuleList", "WKContentRuleListStore", "WKContentWorld",
    "WKUserContentController", "WKUserScript", "WKScriptMessage",
    "WKScriptMessageHandler", "WKNavigation", "WKNavigationDelegate",
    "WKNavigationAction", "WKNavigationResponse", "WKUIDelegate", "WKPreferences",
    "WKWebpagePreferences",
    "Chart", "BarMark", "LineMark", "AreaMark", "PointMark", "RuleMark",
    "RectangleMark", "SectorMark", "AxisMarks",
    "VZVirtualMachine", "VZVirtualMachineConfiguration", "VZLinuxBootLoader",
    "VZVirtioFileSystemDeviceConfiguration",
    # Encapsulated SDKs & Platform/Infra/Tooling Domain Terms
    "Containerization", "LinuxContainer", "SwiftTerm", "TerminalView",
    "STTextView", "ToolAnnotations", "Seatbelt", "MicroVM", "VirtioFS",
    "OverlayFS", "OpenSandbox", "SwiftFormat", "SwiftLint", "Periphery",
    "Makefile", "Xcode", "Instruments", "GitHub", "Docker", "OpenAI",
    "Anthropic", "Gemini", "Claude", "Ollama", "SQLite", "Markdown", "OAuth",
    "Teredo", "Bearer", "Stdio", "StreamableHTTP", "ReAct", "UITests", "Sources",
    "Tests", "Release", "Debug",
}

PASCAL_CASE_RE = re.compile(r"^(?:[A-Z][a-z0-9]+[A-Z][A-Za-z0-9]*|[A-Z]{2,}[a-z][A-Za-z0-9]*)$")
DOT_PATH_RE = re.compile(r"^[A-Z][A-Za-z0-9]*(?:\.[A-Za-z_][A-Za-z0-9_]*)*$")
DEC_HEADING_RE = re.compile(r"^##\s+`?(DEC-\d{4}-\d{2}-\d{2}-\d{2})`?", re.MULTILINE)
CROSS_DOC_PATH_RE = re.compile(
    r"(?<![A-Za-z0-9_./-])((?:scripts/[A-Za-z0-9_.*<>-]+\.py|spec/[A-Za-z0-9_./*<>-]+\.md|\.context/[A-Za-z0-9_./*<>-]+))"
)
CROSS_DOC_STEM_RE = re.compile(r"`((?:sys|mod|con|flow|dec)-[a-z0-9][a-z0-9-]*)`")


def _strip_frontmatter_and_fences(raw: str) -> str:
    """Удаляет YAML frontmatter и fenced code blocks из Markdown-документа."""
    text = raw
    if text.startswith("---\n") or text.startswith("---\r\n"):
        lines = text.splitlines()
        end_idx = next((i for i in range(1, len(lines)) if lines[i].strip() == "---"), -1)
        if end_idx > 0:
            text = "\n".join(lines[end_idx + 1 :])
    return re.sub(r"```.*?```", "", text, flags=re.DOTALL)


def _load_known_symbols(repo_root: str, context_dir: str, docs: dict, ws: dict, step01) -> Tuple[Set[str], Set[str]]:
    """Загружает declared_symbols, file_stems и динамические имена таргетов/тестов."""
    declared: Set[str] = set()
    file_stems: Set[str] = set()
    snap_path = os.path.join(context_dir, ".obsidian", "scan-snapshot.json")
    loaded_from_snap = False
    if os.path.isfile(snap_path):
        try:
            with open(snap_path, "r", encoding="utf-8") as handle:
                snap = json.load(handle)
            snap_decls = snap.get("declared_symbols")
            snap_stems = snap.get("file_stems")
            if isinstance(snap_decls, list) and isinstance(snap_stems, list):
                declared.update(snap_decls)
                file_stems.update(snap_stems)
                loaded_from_snap = True
        except (OSError, ValueError):
            loaded_from_snap = False

    if not loaded_from_snap:
        live_decls, live_stems = step01.collect_workspace_symbols(repo_root, ws)
        declared.update(live_decls)
        file_stems.update(live_stems)

    # Динамически добавляем имена модулей/таргетов, Package.swift и тест-файлов
    dynamic_names: Set[str] = set()
    for doc in docs.values():
        if doc.unit:
            dynamic_names.add(doc.unit)

    extensions = set(ws.get("code_extensions") or [".swift"])
    ignored = set(ws.get("ignored_dirs") or [])
    for root_key in ("source_roots", "test_roots"):
        for rel_root in ws.get(root_key, []):
            abs_root = os.path.join(repo_root, rel_root)
            if not os.path.isdir(abs_root):
                continue
            dynamic_names.add(os.path.basename(rel_root.rstrip("/")))
            for entry in os.listdir(abs_root):
                if os.path.isdir(os.path.join(abs_root, entry)) and not entry.startswith("."):
                    dynamic_names.add(entry)
            pkg_path = os.path.join(os.path.dirname(abs_root), "Package.swift")
            if os.path.isfile(pkg_path):
                try:
                    pkg_text = open(pkg_path, "r", encoding="utf-8").read()
                    pkg_name_m = re.search(r'Package\s*\(\s*name\s*:\s*"([^"]+)"', pkg_text)
                    if pkg_name_m:
                        dynamic_names.add(pkg_name_m.group(1))
                except OSError:
                    pass
                src_t, tst_t = step01.parse_swift_package(pkg_path)
                dynamic_names.update(src_t.keys())
                dynamic_names.update(tst_t.keys())
            if root_key == "test_roots":
                for rel_t in step01.list_code_files(abs_root, repo_root, extensions, ignored):
                    base, ext = os.path.splitext(os.path.basename(rel_t))
                    if ext == ".swift" and base:
                        file_stems.add(base)

    return declared | file_stems | dynamic_names | GHOST_SYMBOL_ALLOWLIST, file_stems


def _extract_backtick_base_symbol(raw_span: str, file_stems: Set[str]) -> str:
    """Извлекает базовый PascalCase-идентификатор из inline-бэктика или возвращает '' если не символ кода."""
    span = raw_span.strip()
    if not span:
        return ""
    if span == "Package.swift":
        return ""
    if any(span.lower().endswith(ext) for ext in NON_CODE_FILE_EXTENSIONS):
        return ""
    if any(ch in span for ch in ("/", "*", " ", "->", "=", "|", ",", ";", "!", "?", "$", "#", "[", "]", "{", "}", "~", "\\", '"', "'")):
        return ""

    # Удаляем вызовы и generic-параметры вроде Shape.path(in:) или Foo<Bar>
    cleaned = re.sub(r"\([^)]*\)", "", span)
    cleaned = re.sub(r"<[^>]*>", "", cleaned)
    if cleaned.startswith("@"):
        cleaned = cleaned[1:]
    if not cleaned or ":" in cleaned:
        return ""

    if cleaned.endswith(".swift"):
        stem = cleaned[:-6]
        if stem in file_stems:
            return ""
        cleaned = stem

    if "+" in cleaned:
        if cleaned in file_stems:
            return ""
        return ""

    if not DOT_PATH_RE.match(cleaned):
        return ""

    base = cleaned.split(".", 1)[0]
    if len(base) < 4 or not PASCAL_CASE_RE.match(base):
        return ""
    return base


def _check_ghost_symbols(repo_root: str, context_dir: str, docs: dict, ws: dict, step01, warnings: List[str]) -> None:
    """Контур 8: проверяет backticked PascalCase-идентификаторы на несуществующие символы."""
    known_symbols, file_stems = _load_known_symbols(repo_root, context_dir, docs, ws, step01)

    md_paths: List[str] = []
    for cur_root, dirs, files in os.walk(context_dir):
        dirs[:] = sorted(d for d in dirs if not d.startswith("."))
        for fname in sorted(files):
            if fname.endswith(".md") and fname != "SCHEMA.md":
                md_paths.append(os.path.join(cur_root, fname))
    agents_path = os.path.join(repo_root, "AGENTS.md")
    if os.path.isfile(agents_path):
        md_paths.append(agents_path)
    spec_dir = os.path.join(repo_root, "spec")
    if os.path.isdir(spec_dir):
        md_paths.extend(sorted(glob.glob(os.path.join(spec_dir, "*.md"))))

    for abs_path in md_paths:
        rel_path = os.path.relpath(abs_path, repo_root).replace(os.sep, "/")
        try:
            with open(abs_path, "r", encoding="utf-8") as handle:
                text = _strip_frontmatter_and_fences(handle.read())
        except OSError:
            continue
        seen_unknown: Set[str] = set()
        for span in re.findall(r"`([^`\n]+)`", text):
            base = _extract_backtick_base_symbol(span, file_stems)
            if base and base not in known_symbols and base not in seen_unknown:
                seen_unknown.add(base)
                warnings.append(f"[8:ghostSymbolDrift] {rel_path}: unknown symbol '{base}'")


def _check_canonical_body_structure(docs: dict, errors: List[str]) -> None:
    """Контур 9: проверяет каноническую структуру Markdown-тела по SCHEMA.md §3.6."""
    for stem, doc in sorted(docs.items()):
        body = doc.markdown_body
        et = doc.entity_type
        if et in ("System", "Module"):
            for req in ("## 1. Architectural Role", "## 2. Hard Invariants", "## 3. State & Data Rules"):
                if req not in body:
                    errors.append(f"[9:canonicalBodyStructure] {stem} ({et}): missing required heading '{req}'")
        elif et == "Contract":
            for req in ("## 1. Scope", "## 2. Contract Guarantees", "**C1"):
                if req not in body:
                    errors.append(f"[9:canonicalBodyStructure] {stem} (Contract): missing required marker '{req}'")
        elif et == "Workflow":
            for req in ("## 1. Execution Pipeline", "**Step 1", "## 2. Behavioral", "**G1"):
                if req not in body:
                    errors.append(f"[9:canonicalBodyStructure] {stem} (Workflow): missing required marker '{req}'")
        elif et == "DecisionLog":
            yaml_ids = [d.dec_id for d in doc.decisions]
            md_ids = DEC_HEADING_RE.findall(body)
            if len(yaml_ids) != len(set(yaml_ids)):
                errors.append(f"[9:canonicalBodyStructure] {stem} (DecisionLog): duplicate IDs in YAML decisions[]")
            if len(md_ids) != len(set(md_ids)):
                errors.append(f"[9:canonicalBodyStructure] {stem} (DecisionLog): duplicate DEC headings in Markdown body")
            missing_in_md = sorted(set(yaml_ids) - set(md_ids))
            extra_in_md = sorted(set(md_ids) - set(yaml_ids))
            if missing_in_md or extra_in_md:
                errors.append(
                    f"[9:canonicalBodyStructure] {stem} (DecisionLog): YAML/Markdown ADR parity mismatch "
                    f"(missing_in_md={missing_in_md}, extra_in_md={extra_in_md})"
                )
            sections = re.split(r"(?m)^(?=##\s+`?DEC-\d{4}-\d{2}-\d{2}-\d{2}`?)", body)
            if len(sections) <= 1 and yaml_ids:
                errors.append(f"[9:canonicalBodyStructure] {stem} (DecisionLog): missing ADR sections")
            for sec in sections[1:]:
                hdr_m = DEC_HEADING_RE.match(sec)
                dec_label = hdr_m.group(1) if hdr_m else "DEC"
                if "- **Why:**" not in sec:
                    errors.append(f"[9:canonicalBodyStructure] {stem} ({dec_label}): missing '- **Why:**'")
                if "- **Decision:**" not in sec:
                    errors.append(f"[9:canonicalBodyStructure] {stem} ({dec_label}): missing '- **Decision:**'")


def _check_semantic_staleness(
    repo_root: str, docs: dict, strict_staleness: bool, warnings: List[str], infos: List[str]
) -> None:
    """Контур 10: проверяет отставание .md узлов модулей от git-коммитов в их source_files."""
    try:
        probe = subprocess.run(
            ["git", "-C", repo_root, "rev-parse", "--is-inside-work-tree"],
            capture_output=True,
            text=True,
            check=False,
        )
        if probe.returncode != 0 or probe.stdout.strip() != "true":
            return
    except OSError:
        return

    for stem, doc in sorted(docs.items()):
        if doc.entity_type != "Module" or not doc.source_files:
            continue
        rel_md = os.path.relpath(doc.file_path, repo_root).replace(os.sep, "/")
        last_proc = subprocess.run(
            ["git", "-C", repo_root, "log", "-1", "--format=%H", "--", rel_md],
            capture_output=True,
            text=True,
            check=False,
        )
        node_commit = last_proc.stdout.strip()
        if last_proc.returncode != 0 or not node_commit:
            continue
        cnt_proc = subprocess.run(
            ["git", "-C", repo_root, "rev-list", "--count", f"{node_commit}..HEAD", "--", *doc.source_files],
            capture_output=True,
            text=True,
            check=False,
        )
        if cnt_proc.returncode != 0:
            continue
        try:
            newer_commits = int(cnt_proc.stdout.strip())
        except ValueError:
            continue
        if newer_commits >= STALENESS_COMMIT_THRESHOLD:
            msg = (
                f"[10:semanticStaleness] {stem}: {newer_commits} commit(s) on source_files "
                f"newer than node commit {node_commit[:8]}"
            )
            if strict_staleness:
                warnings.append(msg)
            else:
                infos.append(msg)


def _is_link_placeholder(ref: str) -> bool:
    return any(tok in ref for tok in ("<", ">", "*", "...")) or ref.endswith("-")


def _check_cross_doc_links(repo_root: str, docs: dict, errors: List[str]) -> None:
    """Контур 11: проверяет ссылки на scripts/*.py, spec/*.md, .context/* и узлы графа в AGENTS.md и spec/*.md."""
    target_files: List[str] = []
    agents_path = os.path.join(repo_root, "AGENTS.md")
    if os.path.isfile(agents_path):
        target_files.append(agents_path)
    spec_dir = os.path.join(repo_root, "spec")
    if os.path.isdir(spec_dir):
        target_files.extend(sorted(glob.glob(os.path.join(spec_dir, "*.md"))))

    valid_stems = set(docs.keys())
    for abs_path in target_files:
        rel_doc = os.path.relpath(abs_path, repo_root).replace(os.sep, "/")
        try:
            with open(abs_path, "r", encoding="utf-8") as handle:
                raw = handle.read()
        except OSError:
            continue

        seen_broken: Set[Tuple[str, str]] = set()
        for match in CROSS_DOC_PATH_RE.finditer(raw):
            ref = match.group(1).split("#", 1)[0].rstrip(".,;:)")
            if not ref or _is_link_placeholder(ref):
                continue
            if ref.startswith(".context/.obsidian"):
                continue
            full_ref = os.path.join(repo_root, ref)
            if not os.path.exists(full_ref) and ("PATH", ref) not in seen_broken:
                seen_broken.add(("PATH", ref))
                errors.append(f"[11:crossDocLinkIntegrity] {rel_doc}: missing referenced path '{ref}'")

        no_fences = re.sub(r"```.*?```", "", raw, flags=re.DOTALL)
        for match in CROSS_DOC_STEM_RE.finditer(no_fences):
            stem = match.group(1)
            if _is_link_placeholder(stem):
                continue
            if stem not in valid_stems and ("STEM", stem) not in seen_broken:
                seen_broken.add(("STEM", stem))
                errors.append(f"[11:crossDocLinkIntegrity] {rel_doc}: unresolved context node stem '{stem}'")


def _check_orphan_contracts(docs: dict, docs_by_id: dict, step02, warnings: List[str]) -> None:
    """Контур 12: предупреждает о Contract-узлах без входящих USES/IMPLEMENTS от Module или Workflow."""
    contract_in: Dict[str, List[str]] = {
        stem: [] for stem, doc in docs.items() if doc.entity_type == "Contract"
    }
    for stem, doc in docs.items():
        if doc.entity_type not in ("Module", "Workflow"):
            continue
        for edge in doc.relations:
            if edge.rel_type not in ("USES", "IMPLEMENTS"):
                continue
            target_stem, _ = step02.strip_wikilink_brackets(edge.target)
            target_doc = docs.get(target_stem) or docs_by_id.get(target_stem)
            if target_doc is not None and target_doc.entity_type == "Contract":
                contract_in[target_doc.file_stem].append(stem)

    for stem, incoming in sorted(contract_in.items()):
        if not incoming:
            warnings.append(
                f"[12:orphanContractCoverage] {stem}: Contract has 0 incoming USES/IMPLEMENTS edges from any Module or Workflow"
            )


def run_check(
    repo_root: str,
    context_dir: str,
    strict_warnings: bool = False,
    strict_staleness: bool = False,
) -> int:
    """Проверяет все 12 контуров SCHEMA.md v3.0 и возвращает код завершения 0 или 1."""
    step01 = _load_step_module("01-context-scan.py", "step01_scan")
    step02 = _load_step_module("02-context-sync.py", "step02_sync")

    docs, parse_errors = step02.load_all_nodes(context_dir)
    errors: List[str] = list(parse_errors)
    warnings: List[str] = []
    infos: List[str] = []

    if "index" not in docs:
        for err in errors:
            print(f"  ERROR: {err}")
        return 1

    index_doc = docs["index"]
    ws = index_doc.workspace or {}
    forbidden_tags = {t.lower() for t in ws.get("forbidden_tags", [])}
    docs_by_id = {d.node_id: d for d in docs.values()}
    if len(docs_by_id) != len(docs):
        errors.append("[DUPLICATE_ID] Duplicate YAML 'id' detected across context nodes")

    contains_in: Dict[str, List[str]] = {s: [] for s in docs}
    contains_out: Dict[str, List[str]] = {s: [] for s in docs}
    source_owners: Dict[str, List[str]] = {}
    test_owners: Dict[str, List[str]] = {}

    for stem, doc in sorted(docs.items()):
        if doc.entity_type not in ALLOWED_ENTITY_TYPES:
            errors.append(f"[ONTOLOGY] {stem}: invalid entityType '{doc.entity_type}'")
        if doc.layer not in ALLOWED_LAYERS:
            errors.append(f"[ONTOLOGY] {stem}: invalid layer '{doc.layer}'")
        if doc.status not in ALLOWED_STATUSES:
            errors.append(f"[ONTOLOGY] {stem}: invalid status '{doc.status}'")

        for rel_file in doc.source_files:
            if not os.path.isfile(os.path.join(repo_root, rel_file)):
                errors.append(f"[1:missingFile] {stem}: missing source_file '{rel_file}'")
            source_owners.setdefault(rel_file, []).append(stem)

        for rel_test in doc.test_files:
            if not os.path.isfile(os.path.join(repo_root, rel_test)):
                errors.append(f"[1:missingFile] {stem}: missing test_file '{rel_test}'")
            test_owners.setdefault(rel_test, []).append(stem)

        for edge in doc.relations:
            if edge.rel_type not in ALL_RELATION_TYPES:
                errors.append(f"[2:brokenRelation] {stem}: unknown relation type '{edge.rel_type}'")
                continue
            target_stem, has_brackets = step02.strip_wikilink_brackets(edge.target)
            if not has_brackets:
                errors.append(f"[3:spanningTreeViolation] {stem}: {edge.rel_type} target '{edge.target}' MUST use '[[{target_stem}]]'")

            target_doc = docs.get(target_stem) or docs_by_id.get(target_stem)
            if target_doc is None:
                errors.append(f"[2:brokenRelation] {stem}: unresolved {edge.rel_type} target '{edge.target}'")
                continue

            allowed_targets = ALLOWED_EDGE_MATRIX.get(doc.entity_type, {}).get(edge.rel_type, set())
            if target_doc.entity_type not in allowed_targets:
                errors.append(
                    f"[2:brokenRelation] {stem} ({doc.entity_type}) --{edge.rel_type}--> "
                    f"{target_doc.file_stem} ({target_doc.entity_type}) is forbidden"
                )
            if edge.rel_type == "CONTAINS":
                contains_in[target_doc.file_stem].append(stem)
                contains_out[stem].append(target_doc.file_stem)

        if len(contains_out[stem]) > MAX_CONTAINS_CHILDREN:
            warnings.append(f"[3:branchCeiling] {stem}: CONTAINS {len(contains_out[stem])} children (> {MAX_CONTAINS_CHILDREN})")

        stripped_code = re.sub(r"```.*?```", "", doc.markdown_body, flags=re.DOTALL)
        stripped_code = re.sub(r"`[^`\n]+`", "", stripped_code)
        body_links = re.findall(r"\[\[([^\[\]]+)\]\]", stripped_code)
        if body_links:
            errors.append(f"[4:forbiddenBodySyntax] {stem}: prose [[wikilinks]] are forbidden: {body_links}")

        bad_tags = [t for t in doc.tags if t.lower() in forbidden_tags]
        if bad_tags:
            errors.append(f"[4:forbiddenTag] {stem}: uses forbidden workspace stack tags: {bad_tags}")

        non_empty_lines = [ln for ln in doc.markdown_body.splitlines() if ln.strip()]
        if len(non_empty_lines) > MAX_BODY_NON_EMPTY_LINES:
            warnings.append(f"[4:bodyBudget] {stem}: Markdown body has {len(non_empty_lines)} non-empty lines (> {MAX_BODY_NON_EMPTY_LINES})")

        if doc.entity_type == "Module":
            child_mods = [c for c in contains_out[stem] if docs[c].entity_type == "Module"]
            if child_mods and (doc.source_files or doc.test_files):
                errors.append(f"[5:fileOwnershipViolation] {stem}: parent Module hub MUST have empty source_files & test_files")
            if not child_mods and len(doc.source_files) > MAX_LEAF_SOURCE_FILES:
                warnings.append(f"[5:fileCeiling] {stem}: leaf Module owns {len(doc.source_files)} source_files (> {MAX_LEAF_SOURCE_FILES})")

    if contains_in.get("index"):
        errors.append("[3:spanningTreeViolation] index: root GraphIndex MUST have CONTAINS in-degree = 0")
    for stem, parents in sorted(contains_in.items()):
        if stem == "index":
            continue
        if len(parents) == 0:
            errors.append(f"[3:spanningTreeViolation] {stem}: orphan node (CONTAINS in-degree = 0)")
        elif len(parents) > 1:
            errors.append(f"[3:spanningTreeViolation] {stem}: multi-parent diamond via CONTAINS from {parents}")

    visited: Set[str] = set()
    queue = ["index"]
    while queue:
        cur = queue.pop(0)
        if cur not in visited:
            visited.add(cur)
            queue.extend(c for c in contains_out.get(cur, []) if c not in visited)
    unreachable = sorted(set(docs.keys()) - visited)
    if unreachable:
        errors.append(f"[3:spanningTreeViolation] Unreachable cycle/island nodes from index: {unreachable}")

    for path, owners in sorted(source_owners.items()):
        if len(owners) > 1:
            errors.append(f"[5:duplicateOwnership] source_file '{path}' claimed by multiple modules: {owners}")
    for path, owners in sorted(test_owners.items()):
        if len(owners) > 1:
            errors.append(f"[5:duplicateOwnership] test_file '{path}' claimed by multiple modules: {owners}")

    extensions = set(ws.get("code_extensions") or [".swift"])
    ignored = set(ws.get("ignored_dirs") or [])
    disk_src: Set[str] = set()
    for s_root in ws.get("source_roots", []):
        disk_src.update(step01.list_code_files(os.path.join(repo_root, s_root), repo_root, extensions, ignored))
    disk_tst: Set[str] = set()
    for t_root in ws.get("test_roots", []):
        disk_tst.update(step01.list_code_files(os.path.join(repo_root, t_root), repo_root, extensions, ignored))

    for p in sorted(disk_src - set(source_owners.keys())):
        warnings.append(f"[6:untrackedSourceFile] {p}")
    for p in sorted(disk_tst - set(test_owners.keys())):
        warnings.append(f"[6:untrackedTestFile] {p}")

    obs_path = os.path.join(context_dir, ".obsidian", "graph.json")
    if not os.path.isfile(obs_path):
        warnings.append("[7:obsidianConfigDrift] Missing .obsidian/graph.json")
    else:
        try:
            obs_cfg = json.load(open(obs_path, "r", encoding="utf-8"))
            exp_q = [g["query"] for g in step02.EXPECTED_OBSIDIAN_COLOR_GROUPS]
            act_q = [g.get("query") for g in obs_cfg.get("colorGroups", [])]
            if obs_cfg.get("showArrow") is not True or obs_cfg.get("showTags") is not False or obs_cfg.get("showOrphans") is not False or act_q != exp_q:
                warnings.append("[7:obsidianConfigDrift] .obsidian/graph.json drifted from SCHEMA v3.0")
        except (OSError, ValueError) as exc:
            warnings.append(f"[7:obsidianConfigDrift] Invalid .obsidian/graph.json: {exc}")

    # Контуры 8–12: семантический и кросс-документный аудит
    _check_ghost_symbols(repo_root, context_dir, docs, ws, step01, warnings)
    _check_canonical_body_structure(docs, errors)
    _check_semantic_staleness(repo_root, docs, strict_staleness, warnings, infos)
    _check_cross_doc_links(repo_root, docs, errors)
    _check_orphan_contracts(docs, docs_by_id, step02, warnings)

    counts: Dict[str, int] = {}
    for d in docs.values():
        counts[d.entity_type] = counts.get(d.entity_type, 0) + 1

    info_suffix = f" | infos={len(infos)}" if infos else ""
    print(
        f"[03-CHECK] {'OK' if not errors else 'FAILED'} [{context_dir}] | nodes={len(docs)} {counts} | "
        f"source_files={len(source_owners)}/{len(disk_src)} | test_files={len(test_owners)}/{len(disk_tst)} | "
        f"errors={len(errors)} | warnings={len(warnings)}{info_suffix}"
    )
    for err in errors:
        print(f"  ERROR: {err}")
    for warn in warnings:
        print(f"  WARN:  {warn}")
    for info in infos:
        print(f"  INFO:  {info}")

    return 1 if (errors or (strict_warnings and warnings)) else 0


def main() -> int:
    parser = argparse.ArgumentParser(description="Step 03: Validate all 12 integrity contours of SCHEMA.md v3.0.")
    parser.add_argument("--context-dir", default=".context", help="Relative or absolute path to context root")
    parser.add_argument("--root", default=os.path.dirname(SCRIPT_DIR), help="Repository root")
    parser.add_argument("--strict", action="store_true", help="Exit with code 1 on warnings as well as errors")
    parser.add_argument(
        "--strict-staleness",
        action="store_true",
        help="Promote Contour 10 semantic staleness findings from INFO to WARNING",
    )
    args = parser.parse_args()
    repo_root = os.path.abspath(args.root)
    ctx_dir = args.context_dir if os.path.isabs(args.context_dir) else os.path.join(repo_root, args.context_dir)
    return run_check(
        repo_root,
        ctx_dir,
        strict_warnings=args.strict,
        strict_staleness=args.strict_staleness,
    )


if __name__ == "__main__":
    sys.exit(main())
