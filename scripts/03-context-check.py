#!/usr/bin/env python3
"""Шаг 03 воркфлоу контекста: строгая 7-контурная валидация целостности графа по SCHEMA.md v3.0 (без записи на диск)."""

import argparse
import importlib.util
import json
import os
import re
import sys
from typing import Dict, List, Set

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


def run_check(repo_root: str, context_dir: str, strict_warnings: bool = False) -> int:
    """Проверяет все 7 контуров SCHEMA.md v3.0 и возвращает код завершения 0 или 1."""
    step01 = _load_step_module("01-context-scan.py", "step01_scan")
    step02 = _load_step_module("02-context-sync.py", "step02_sync")

    docs, parse_errors = step02.load_all_nodes(context_dir)
    errors: List[str] = list(parse_errors)
    warnings: List[str] = []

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

    counts: Dict[str, int] = {}
    for d in docs.values():
        counts[d.entity_type] = counts.get(d.entity_type, 0) + 1

    print(
        f"[03-CHECK] {'OK' if not errors else 'FAILED'} [{context_dir}] | nodes={len(docs)} {counts} | "
        f"source_files={len(source_owners)}/{len(disk_src)} | test_files={len(test_owners)}/{len(disk_tst)} | "
        f"errors={len(errors)} | warnings={len(warnings)}"
    )
    for err in errors:
        print(f"  ERROR: {err}")
    for warn in warnings:
        print(f"  WARN:  {warn}")

    return 1 if (errors or (strict_warnings and warnings)) else 0


def main() -> int:
    parser = argparse.ArgumentParser(description="Step 03: Validate all 7 integrity contours of SCHEMA.md v3.0.")
    parser.add_argument("--context-dir", default=".context", help="Relative or absolute path to context root")
    parser.add_argument("--root", default=os.path.dirname(SCRIPT_DIR), help="Repository root")
    parser.add_argument("--strict", action="store_true", help="Exit with code 1 on warnings as well as errors")
    args = parser.parse_args()
    repo_root = os.path.abspath(args.root)
    ctx_dir = args.context_dir if os.path.isabs(args.context_dir) else os.path.join(repo_root, args.context_dir)
    return run_check(repo_root, ctx_dir, strict_warnings=args.strict)


if __name__ == "__main__":
    sys.exit(main())
