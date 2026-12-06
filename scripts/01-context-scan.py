#!/usr/bin/env python3
"""Шаг 01 воркфлоу контекста: детерминированное сканирование таргетов, субмодулей, тестов и импортов репозитория."""

import argparse
import hashlib
import json
import os
import re
import sys
from typing import Dict, List, Optional, Set, Tuple

HUB_SPLIT_THRESHOLD = 15
SUBMODULE_SPLIT_THRESHOLD = 64
ALLOWED_LAYERS = {"Domain", "Infrastructure", "Presentation", "Features", "Composition", "CrossCutting"}

SWIFT_DECL_RE = re.compile(
    r"^\s*(?:@[A-Za-z_][A-Za-z0-9_.]*(?:\([^)]*\))?\s+)*"
    r"(?:(?:nonisolated|public|open|package|internal|fileprivate|private|final|indirect|distributed|static)\s+)*"
    r"(?:struct|class|actor|enum|protocol|typealias|macro)\s+([A-Za-z_][A-Za-z0-9_]*)\b",
    re.MULTILINE,
)
IMPORT_RE = re.compile(
    r"^\s*(?:@testable\s+|package\s+|public\s+|internal\s+|private\s+)?import\s+"
    r"(?:(?:struct|class|enum|protocol|func|var|typealias)\s+)?([A-Za-z_][A-Za-z0-9_]*)",
    re.MULTILINE,
)
PUBLIC_DECL_RE = re.compile(
    r"^\s*(?:@[A-Za-z_][A-Za-z0-9_.]*(?:\([^)]*\))?\s+)*(?:nonisolated\s+)?(?:public|open)\s+"
    r"(?:final\s+|indirect\s+)?(?:struct|class|actor|enum|protocol|func|var|let|typealias|macro)\b",
    re.MULTILINE,
)
API_DECL_LINE_RE = re.compile(
    r"^\s*(?:@[A-Za-z_][A-Za-z0-9_.]*(?:\([^)]*\))?\s+)*"
    r"(?:(?:nonisolated|mutating|nonmutating|override|final|indirect|distributed|static|class|convenience|required|lazy|weak|unowned)\s+)*"
    r"(?:package|public|open)\s+(?!import\b)"
)
API_EXT_OPEN_RE = re.compile(
    r"^\s*(?:@[A-Za-z_][A-Za-z0-9_.]*(?:\([^)]*\))?\s+)*(?:package|public)\s+extension\b"
)
API_EXT_MEMBER_RE = re.compile(
    r"^\s*(?:@[A-Za-z_][A-Za-z0-9_.]*(?:\([^)]*\))?\s+)*"
    r"(?:(?:nonisolated|mutating|nonmutating|override|final|indirect|distributed|static|class|convenience|required)\s+)*"
    r"(?!private\b|fileprivate\b|internal\b)(?:func|var|let|subscript|init|typealias|struct|class|actor|enum|protocol|macro)\b"
)


def to_kebab(name: str) -> str:
    """Конвертирует CamelCase/PascalCase идентификатор в kebab-case с сохранением аббревиатур."""
    step1 = re.sub(r"([A-Z]+)([A-Z][a-z])", r"\1-\2", name)
    step2 = re.sub(r"([a-z0-9])([A-Z])", r"\1-\2", step1)
    return re.sub(r"[^a-z0-9]+", "-", step2.lower()).strip("-")


def humanize_identifier(name: str) -> str:
    """Формирует читаемый заголовок из CamelCase или kebab-case имени."""
    spaced = re.sub(r"([A-Z]+)([A-Z][a-z])", r"\1 \2", name)
    spaced = re.sub(r"([a-z0-9])([A-Z])", r"\1 \2", spaced)
    words = spaced.replace("-", " ").replace("_", " ").split()
    return " ".join(w if w.isupper() else w[:1].upper() + w[1:] for w in words)


def list_code_files(abs_dir: str, repo_root: str, extensions: Set[str], ignored_dirs: Set[str]) -> List[str]:
    """Рекурсивно собирает относительные пути исходных файлов внутри директории."""
    results: List[str] = []
    if not os.path.isdir(abs_dir):
        return results
    for cur_root, dirs, files in os.walk(abs_dir):
        dirs[:] = sorted(
            d for d in dirs if not d.startswith(".") and d not in ignored_dirs and not d.endswith(".xcassets")
        )
        for fname in sorted(files):
            if fname.startswith("."):
                continue
            if os.path.splitext(fname)[1] in extensions:
                rel = os.path.relpath(os.path.join(cur_root, fname), repo_root).replace(os.sep, "/")
                results.append(rel)
    return sorted(results)


def _unquote(raw: str) -> str:
    val = raw.strip()
    if len(val) >= 2 and ((val[0] == '"' and val[-1] == '"') or (val[0] == "'" and val[-1] == "'")):
        return val[1:-1]
    return val


def _parse_inline_array(raw: str) -> List[str]:
    inner = raw.strip()
    if inner.startswith("[") and inner.endswith("]"):
        inner = inner[1:-1].strip()
    if not inner:
        return []
    return [_unquote(p.strip()) for p in inner.split(",") if _unquote(p.strip())]


def read_index_manifest(index_path: str) -> Tuple[dict, List[str], str]:
    """Читает секцию workspace, список CONTAINS и тело из index.md."""
    with open(index_path, "r", encoding="utf-8") as handle:
        lines = handle.read().splitlines()
    if not lines or lines[0].strip() != "---":
        raise ValueError(f"Missing YAML frontmatter in {index_path}")
    end_idx = next((i for i in range(1, len(lines)) if lines[i].strip() == "---"), -1)
    if end_idx < 0:
        raise ValueError(f"Unclosed YAML frontmatter in {index_path}")

    ws = {"source_roots": [], "test_roots": [], "code_extensions": [".swift"], "ignored_dirs": [], "forbidden_tags": []}
    contains_stems: List[str] = []
    section = "root"
    cur_rel: Optional[str] = None

    for raw in lines[1:end_idx]:
        stripped = raw.strip()
        if not stripped or stripped.startswith("#"):
            continue
        indent = len(raw) - len(raw.lstrip(" "))
        if indent == 0 and ":" in stripped and not stripped.startswith("-"):
            key = stripped.split(":", 1)[0].strip()
            section = key if key in ("workspace", "relations") else "root"
            continue
        if section == "workspace" and ":" in stripped:
            w_key, w_rest = stripped.split(":", 1)
            ws[w_key.strip()] = _parse_inline_array(w_rest)
        elif section == "relations":
            if stripped.startswith("- type:"):
                cur_rel = _unquote(stripped.split(":", 1)[1])
            elif stripped.startswith("target:") and cur_rel == "CONTAINS":
                tgt = _unquote(stripped.split(":", 1)[1])
                m = re.fullmatch(r"\[\[([^\[\]]+)\]\]", tgt)
                contains_stems.append(m.group(1) if m else tgt)
                cur_rel = None

    body = "\n".join(lines[end_idx + 1 :])
    return ws, contains_stems, body


def _infer_layer(sys_stem: str) -> str:
    low = sys_stem.lower()
    if "domain" in low or "foundation" in low:
        return "Domain"
    if "present" in low or "design" in low or "ui" in low:
        return "Presentation"
    if "feature" in low:
        return "Features"
    if "app" in low or "compos" in low:
        return "Composition"
    return "Infrastructure"


def parse_system_hints(contains_stems: List[str], index_body: str) -> Dict[str, dict]:
    """Извлекает ветви sys-* из CONTAINS и таблицы систем в index.md."""
    hints: Dict[str, dict] = {}
    for stem in contains_stems:
        if stem.startswith("sys-"):
            hints[stem] = {
                "layer": _infer_layer(stem),
                "title": humanize_identifier(stem[4:]) + " System",
                "summary": f"Architectural system contour for {stem}.",
                "units": [],
            }
    for line in index_body.splitlines():
        if not line.strip().startswith("|"):
            continue
        cols = [c.strip() for c in line.strip().strip("|").split("|")]
        if len(cols) < 4:
            continue
        sys_m = re.search(r"`(sys-[a-z0-9\-]+)`", cols[0])
        if not sys_m:
            continue
        stem = sys_m.group(1)
        layer_m = re.search(r"`([A-Za-z]+)`", cols[1])
        layer = layer_m.group(1) if layer_m and layer_m.group(1) in ALLOWED_LAYERS else _infer_layer(stem)
        units = re.findall(r"`([A-Za-z][A-Za-z0-9_*]*)`", cols[3])
        clean_desc = re.sub(r"`([^`]+)`", r"\1", cols[3]).strip()
        if "—" in clean_desc:
            clean_desc = clean_desc.split("—", 1)[1].strip()
        hints[stem] = {
            "layer": layer,
            "title": humanize_identifier(stem[4:]) + " System",
            "summary": clean_desc[:160] if clean_desc else f"System contour {stem}.",
            "units": units,
        }
    return hints


def parse_swift_package(package_swift_path: str) -> Tuple[Dict[str, dict], Dict[str, List[str]]]:
    """Парсит .target и .testTarget из Package.swift."""
    source_targets: Dict[str, dict] = {}
    test_targets: Dict[str, List[str]] = {}
    if not os.path.isfile(package_swift_path):
        return source_targets, test_targets
    with open(package_swift_path, "r", encoding="utf-8") as handle:
        text = handle.read()
    for match in re.finditer(r"\.(target|executableTarget|testTarget)\s*\(", text):
        kind, pos, depth = match.group(1), match.end(), 1
        while pos < len(text) and depth > 0:
            depth += 1 if text[pos] == "(" else (-1 if text[pos] == ")" else 0)
            pos += 1
        block = text[match.end() : pos - 1]
        name_m = re.search(r'name\s*:\s*"([^"]+)"', block)
        if not name_m:
            continue
        t_name = name_m.group(1)
        products = re.findall(r'\.product\s*\(\s*name\s*:\s*"([^"]+)"', block)
        deps_m = re.search(r"dependencies\s*:\s*\[(.*?)\]", block, re.DOTALL)
        plain_deps = re.findall(r'"([^"]+)"', re.sub(r"\.product\s*\([^)]*\)", "", deps_m.group(1))) if deps_m else []
        is_ui = "uiSwiftSettings" in block or "MainActor.self" in block
        if kind in ("target", "executableTarget"):
            source_targets[t_name] = {"deps": plain_deps, "products": products, "execution": "main-actor" if is_ui else "nonisolated"}
        else:
            test_targets[t_name] = plain_deps
    return source_targets, test_targets


def _strip_comments(text: str) -> str:
    """Удаляет блочные и строчные комментарии Swift для безопасного regex-сканирования."""
    no_block = re.sub(r"/\*.*?\*/", "", text, flags=re.DOTALL)
    return re.sub(r"//.*", "", no_block)


def scan_files_ast_lite(repo_root: str, rel_paths: List[str]) -> Tuple[Set[str], Set[str], bool, bool]:
    """Возвращает объявленные типы, импорты, наличие public и наличие SwiftUI/@main."""
    declared, imports, has_public, has_swiftui = set(), set(), False, False
    for rel in rel_paths:
        try:
            with open(os.path.join(repo_root, rel), "r", encoding="utf-8") as handle:
                clean = _strip_comments(handle.read())
        except OSError:
            continue
        declared.update(SWIFT_DECL_RE.findall(clean))
        file_imps = IMPORT_RE.findall(clean)
        imports.update(file_imps)
        if PUBLIC_DECL_RE.search(clean):
            has_public = True
        if "SwiftUI" in file_imps or "@main" in clean:
            has_swiftui = True
    return declared, imports, has_public, has_swiftui


def compute_api_fingerprint(repo_root: str, rel_paths: List[str]) -> str:
    """Вычисляет первые 12 hex-символов SHA-256 от отсортированных package/public объявлений модуля."""
    api_lines: List[str] = []
    for rel in rel_paths:
        try:
            with open(os.path.join(repo_root, rel), "r", encoding="utf-8") as handle:
                clean = _strip_comments(handle.read())
        except OSError:
            continue
        in_api_ext = False
        ext_depth = 0
        for raw_ln in clean.splitlines():
            norm = " ".join(raw_ln.split())
            if not norm:
                continue
            if not in_api_ext and API_EXT_OPEN_RE.match(raw_ln):
                api_lines.append(norm)
                ext_depth = raw_ln.count("{") - raw_ln.count("}")
                if ext_depth > 0:
                    in_api_ext = True
                continue
            if API_DECL_LINE_RE.match(raw_ln):
                api_lines.append(norm)
            elif in_api_ext and ext_depth == 1 and API_EXT_MEMBER_RE.match(raw_ln):
                api_lines.append(norm)
            if in_api_ext:
                ext_depth += raw_ln.count("{") - raw_ln.count("}")
                if ext_depth <= 0:
                    in_api_ext = False
    payload = "\n".join(sorted(api_lines)).encode("utf-8")
    return hashlib.sha256(payload).hexdigest()[:12]


def collect_workspace_symbols(repo_root: str, ws: dict) -> Tuple[List[str], List[str]]:
    """Собирает все объявленные Swift-символы и имена файлов без расширения по workspace.source_roots."""
    extensions = set(ws.get("code_extensions") or [".swift"])
    ignored = set(ws.get("ignored_dirs") or [])
    declared: Set[str] = set()
    stems: Set[str] = set()
    for src_root in ws.get("source_roots", []):
        abs_root = os.path.join(repo_root, src_root)
        for rel in list_code_files(abs_root, repo_root, extensions, ignored):
            base, ext = os.path.splitext(os.path.basename(rel))
            if ext == ".swift" and base:
                stems.add(base)
            try:
                with open(os.path.join(repo_root, rel), "r", encoding="utf-8") as handle:
                    clean = _strip_comments(handle.read())
            except OSError:
                continue
            declared.update(SWIFT_DECL_RE.findall(clean))
    return sorted(declared), sorted(stems)


def classify_unit(unit_name: str, sys_hints: Dict[str, dict]) -> Tuple[str, str]:
    """Привязывает билд-юнит (включая новые будущие модули) к ветви sys-*."""
    for stem, info in sys_hints.items():
        for tok in info.get("units", []):
            if tok == unit_name or (tok.endswith("*") and unit_name.startswith(tok[:-1])):
                return stem, info["layer"]
    low = unit_name.lower()
    layer = "Infrastructure"
    if low.startswith("feature") or low.endswith("feature"):
        layer = "Features"
    elif "state" in low or "design" in low or "theme" in low or low.startswith("ui"):
        layer = "Presentation"
    elif "domain" in low or "foundation" in low:
        layer = "Domain"
    elif low in ("app", "main") or "composition" in low or "bootstrap" in low:
        layer = "Composition"
    for stem, info in sys_hints.items():
        if info.get("layer") == layer:
            return stem, layer
    return f"sys-{layer.lower()}", layer


def scan_repository(repo_root: str, context_dir: str) -> dict:
    """Формирует полный детерминированный снимок структуры проекта и записывает .obsidian/scan-snapshot.json."""
    index_path = os.path.join(context_dir, "index.md")
    ws, contains_stems, index_body = read_index_manifest(index_path)
    extensions = set(ws.get("code_extensions") or [".swift"])
    ignored = set(ws.get("ignored_dirs") or [])
    sys_hints = parse_system_hints(contains_stems, index_body)

    spm_targets: Dict[str, dict] = {}
    spm_test_targets: Dict[str, List[str]] = {}
    for src_root in ws["source_roots"]:
        pkg_path = os.path.join(os.path.dirname(os.path.join(repo_root, src_root)), "Package.swift")
        s_t, t_t = parse_swift_package(pkg_path)
        spm_targets.update(s_t)
        spm_test_targets.update(t_t)

    units: List[dict] = []
    for src_root in ws["source_roots"]:
        abs_root = os.path.join(repo_root, src_root)
        if not os.path.isdir(abs_root):
            continue
        pkg_path = os.path.join(os.path.dirname(abs_root), "Package.swift")
        if os.path.isfile(pkg_path):
            for t_name in sorted(os.listdir(abs_root)):
                sub_abs = os.path.join(abs_root, t_name)
                if not os.path.isdir(sub_abs) or t_name.startswith(".") or t_name in ignored:
                    continue
                files = list_code_files(sub_abs, repo_root, extensions, ignored)
                if not files:
                    continue
                _, imps, has_pub, has_ui = scan_files_ast_lite(repo_root, files)
                spm = spm_targets.get(t_name, {})
                sys_stem, layer = classify_unit(t_name, sys_hints)
                exec_mode = spm.get("execution") or ("main-actor" if has_ui else "nonisolated")
                vis = "public" if has_pub else "package"
                constraints = (["zero-swiftui-imports"] if exec_mode == "nonisolated" and "SwiftUI" not in imps else []) + (
                    ["package-visibility-only"] if vis == "package" else []
                )
                units.append({
                    "name": t_name,
                    "rel_dir": os.path.relpath(sub_abs, repo_root).replace(os.sep, "/"),
                    "system_stem": sys_stem,
                    "layer": layer,
                    "execution": exec_mode,
                    "visibility": vis,
                    "constraints": constraints,
                    "allowed_deps": sorted(spm.get("products", [])),
                    "target_deps": sorted(spm.get("deps", [])),
                })
        else:
            files = list_code_files(abs_root, repo_root, extensions, ignored)
            if not files:
                continue
            u_name = os.path.basename(src_root.rstrip("/"))
            _, imps, has_pub, has_ui = scan_files_ast_lite(repo_root, files)
            sys_stem, layer = classify_unit(u_name, sys_hints)
            units.append({
                "name": u_name,
                "rel_dir": src_root.rstrip("/"),
                "system_stem": sys_stem,
                "layer": layer,
                "execution": "main-actor" if has_ui else "default",
                "visibility": "public" if has_pub else "internal",
                "constraints": ["thin-entry-shell"] if len(files) <= 10 else [],
                "allowed_deps": [],
                "target_deps": sorted(i for i in imps if i in spm_targets or i == "AgenticFactoryKit"),
            })

    modules: Dict[str, dict] = {}
    unit_top_stem: Dict[str, str] = {}
    unit_leaf_stems: Dict[str, List[str]] = {}
    leaf_symbols: Dict[str, Set[str]] = {}
    leaf_imports: Dict[str, Set[str]] = {}

    def build_tree(unit: dict, rel_dir: str, stem: str, node_id: str, title: str, parent_stem: str, threshold: int) -> None:
        abs_dir = os.path.join(repo_root, rel_dir)
        all_f = list_code_files(abs_dir, repo_root, extensions, ignored)
        subdirs = []
        for entry in sorted(os.listdir(abs_dir)):
            s_abs = os.path.join(abs_dir, entry)
            if os.path.isdir(s_abs) and not entry.startswith(".") and entry not in ignored and not entry.endswith(".xcassets"):
                sf = list_code_files(s_abs, repo_root, extensions, ignored)
                if sf:
                    subdirs.append((entry, os.path.relpath(s_abs, repo_root).replace(os.sep, "/")))

        tag_seed = to_kebab(os.path.basename(rel_dir))
        if not (len(all_f) > threshold and len(subdirs) >= 2):
            syms, imps, _, _ = scan_files_ast_lite(repo_root, all_f)
            modules[stem] = {
                "stem": stem, "node_id": node_id, "title": title,
                "default_summary": f"{title} module within build unit {unit['name']} ({len(all_f)} source files).",
                "layer": unit["layer"], "unit": unit["name"], "execution": unit["execution"],
                "visibility": unit["visibility"], "constraints": unit["constraints"],
                "allowed_deps": unit["allowed_deps"], "default_tags": [tag_seed],
                "parent_stem": parent_stem, "source_files": all_f, "test_files": [],
                "child_module_stems": [], "uses_module_stems": [],
                "api_fingerprint": compute_api_fingerprint(repo_root, all_f),
            }
            unit_leaf_stems[unit["name"]].append(stem)
            leaf_symbols[stem], leaf_imports[stem] = syms, imps
            return

        children: List[str] = []
        modules[stem] = {
            "stem": stem, "node_id": node_id, "title": f"{title} Hub",
            "default_summary": f"Target hub for {unit['name']} grouping {len(subdirs)} cohesive submodules.",
            "layer": unit["layer"], "unit": unit["name"], "execution": unit["execution"],
            "visibility": unit["visibility"], "constraints": unit["constraints"],
            "allowed_deps": unit["allowed_deps"], "default_tags": [f"{tag_seed}-hub"],
            "parent_stem": parent_stem, "source_files": [], "test_files": [],
            "child_module_stems": children, "uses_module_stems": [],
            "api_fingerprint": compute_api_fingerprint(repo_root, []),
        }
        for sub_name, sub_rel in subdirs:
            sk = to_kebab(sub_name)
            s_stem = f"{stem}-{sk}"
            children.append(s_stem)
            build_tree(unit, sub_rel, s_stem, f"{node_id}.{sk}", f"{unit['name']} — {humanize_identifier(sub_name)}", stem, SUBMODULE_SPLIT_THRESHOLD)

    for u in units:
        sys_hints.setdefault(u["system_stem"], {"layer": u["layer"], "title": humanize_identifier(u["system_stem"][4:]) + " System", "summary": f"System contour {u['system_stem']}.", "units": []})
        top = f"mod-{to_kebab(u['name'])}"
        unit_top_stem[u["name"]] = top
        unit_leaf_stems[u["name"]] = []
        build_tree(u, u["rel_dir"], top, f"mod:{to_kebab(u['name'])}", humanize_identifier(u["name"]), u["system_stem"], HUB_SPLIT_THRESHOLD)

    # Распределение test_files по пересечению объявленных символов
    all_leaves = sorted(s for lst in unit_leaf_stems.values() for s in lst)
    for t_root in ws["test_roots"]:
        for rel_t in list_code_files(os.path.join(repo_root, t_root), repo_root, extensions, ignored):
            after = rel_t.split("/")[len(t_root.rstrip("/").split("/")) :]
            t_target = after[0] if len(after) > 1 else os.path.basename(t_root.rstrip("/"))
            stripped = re.sub(r"Tests$", "", t_target)
            cands = list(unit_leaf_stems.get(stripped, []))
            if not cands and t_target in spm_test_targets:
                deps = [d for d in spm_test_targets[t_target] if d not in ("Domain", "CommonFoundation")] or spm_test_targets[t_target]
                for d in deps:
                    cands.extend(unit_leaf_stems.get(d, []))
            cands = cands or all_leaves
            if len(cands) == 1:
                modules[cands[0]]["test_files"].append(rel_t)
                continue
            with open(os.path.join(repo_root, rel_t), "r", encoding="utf-8") as h:
                toks = set(re.findall(r"\b[A-Za-z_][A-Za-z0-9_]*\b", h.read()))
            base_l = os.path.splitext(os.path.basename(rel_t))[0].lower()
            best = sorted(cands, key=lambda s: (-len(toks & leaf_symbols.get(s, set())), -(1 if s.split("-")[-1] in base_l else 0), s))[0]
            modules[best]["test_files"].append(rel_t)

    # Вычисление рёбер USES (System -> System и Module -> Module без Domain-спама)
    unit_by_name = {u["name"]: u for u in units}
    domain_units = {u["name"] for u in units if u["layer"] == "Domain"}
    sys_deps: Dict[str, Set[str]] = {s: set() for s in sys_hints}
    for u in units:
        eff = set(u["target_deps"]) | ({"AppComposition"} if "AgenticFactoryKit" in u["target_deps"] and "AppComposition" in unit_by_name else set())
        for d in eff:
            if d in unit_by_name and unit_by_name[d]["system_stem"] != u["system_stem"]:
                sys_deps[u["system_stem"]].add(unit_by_name[d]["system_stem"])

    system_uses: Dict[str, List[str]] = {}
    for sa, targets in sys_deps.items():
        indirect: Set[str] = set()
        for mid in targets:
            stack = list(sys_deps.get(mid, set()))
            while stack:
                nxt = stack.pop()
                if nxt not in indirect:
                    indirect.add(nxt)
                    stack.extend(sys_deps.get(nxt, set()))
        system_uses[sa] = sorted(t for t in targets if t not in indirect)

    for u in units:
        for l_stem in unit_leaf_stems[u["name"]]:
            imps = set(leaf_imports.get(l_stem, set()))
            if "AgenticFactoryKit" in imps and "AppComposition" in unit_top_stem:
                imps.add("AppComposition")
            modules[l_stem]["uses_module_stems"] = sorted(
                unit_top_stem[i] for i in imps
                if i != u["name"] and i in unit_top_stem and not (i in domain_units and u["layer"] != "Domain")
            )

    declared_symbols, file_stems = collect_workspace_symbols(repo_root, ws)

    obs_dir = os.path.join(context_dir, ".obsidian")
    os.makedirs(obs_dir, exist_ok=True)
    out_path = os.path.join(obs_dir, "scan-snapshot.json")
    previous_api_fingerprints: Dict[str, str] = {}
    if os.path.isfile(out_path):
        try:
            with open(out_path, "r", encoding="utf-8") as prev_handle:
                prev_snap = json.load(prev_handle)
            for m_stem, m_data in (prev_snap.get("modules") or {}).items():
                if isinstance(m_data, dict) and isinstance(m_data.get("api_fingerprint"), str):
                    previous_api_fingerprints[m_stem] = m_data["api_fingerprint"]
        except (OSError, ValueError):
            previous_api_fingerprints = {}

    snapshot = {
        "workspace": ws,
        "declared_symbols": declared_symbols,
        "file_stems": file_stems,
        "previous_api_fingerprints": previous_api_fingerprints,
        "systems": {k: {"layer": v["layer"], "title": v["title"], "summary": v["summary"], "uses": system_uses.get(k, [])} for k, v in sorted(sys_hints.items())},
        "modules": {k: modules[k] for k in sorted(modules)},
    }
    with open(out_path, "w", encoding="utf-8") as handle:
        json.dump(snapshot, handle, indent=2)

    total_src = sum(len(m["source_files"]) for m in modules.values())
    total_tst = sum(len(m["test_files"]) for m in modules.values())
    print(
        f"[01-SCAN] OK -> {out_path} | units={len(units)}, systems={len(sys_hints)}, modules={len(modules)}, "
        f"source_files={total_src}, test_files={total_tst}, symbols={len(declared_symbols)}, file_stems={len(file_stems)}"
    )
    return snapshot


def main() -> int:
    parser = argparse.ArgumentParser(description="Step 01: Deterministically scan repository structure for Context Graph v3.0.")
    parser.add_argument("--context-dir", default=".context", help="Relative or absolute path to context root")
    parser.add_argument("--root", default=os.path.dirname(os.path.dirname(os.path.abspath(__file__))), help="Repository root")
    args = parser.parse_args()
    repo_root = os.path.abspath(args.root)
    ctx_dir = args.context_dir if os.path.isabs(args.context_dir) else os.path.join(repo_root, args.context_dir)
    scan_repository(repo_root, ctx_dir)
    return 0


if __name__ == "__main__":
    sys.exit(main())
