#!/usr/bin/env python3
"""Шаг 02 воркфлоу контекста: идемпотентная синхронизация YAML-шапок, рёбер и .obsidian/graph.json без затирания ручного Markdown."""

import argparse
import datetime
import importlib.util
import json
import os
import re
import sys
from dataclasses import dataclass, field
from typing import Dict, List, Optional, Set, Tuple

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))


def _load_step_module(filename: str, mod_name: str):
    spec = importlib.util.spec_from_file_location(mod_name, os.path.join(SCRIPT_DIR, filename))
    module = importlib.util.module_from_spec(spec)
    sys.modules[mod_name] = module
    assert spec.loader is not None
    spec.loader.exec_module(module)
    return module


FRONTMATTER_DELIMITER = "---"
ENTITY_SUBFOLDERS = {
    "System": "systems",
    "Module": "modules",
    "Contract": "contracts",
    "Workflow": "workflows",
    "DecisionLog": "decisions",
}
EXPECTED_OBSIDIAN_COLOR_GROUPS = [
    {"query": "path:index.md", "color": {"a": 1, "rgb": 16726832}},
    {"query": "path:entities/systems", "color": {"a": 1, "rgb": 10181046}},
    {"query": "path:entities/modules", "color": {"a": 1, "rgb": 5814783}},
    {"query": "path:entities/contracts", "color": {"a": 1, "rgb": 4057802}},
    {"query": "path:entities/workflows", "color": {"a": 1, "rgb": 2201331}},
    {"query": "path:entities/decisions", "color": {"a": 1, "rgb": 16753920}},
]


@dataclass
class RelationEdge:
    rel_type: str
    target: str


@dataclass
class DecisionEntry:
    dec_id: str
    status: str = "active"
    superseded_by: Optional[str] = None


@dataclass
class ContextNodeDocument:
    file_path: str
    file_stem: str
    node_id: str
    entity_type: str
    title: str
    summary: str
    layer: str
    status: str = "active"
    superseded_by: Optional[str] = None
    updated_at: str = ""
    tags: List[str] = field(default_factory=list)
    workspace: Optional[dict] = None
    unit: Optional[str] = None
    execution: Optional[str] = None
    visibility: Optional[str] = None
    constraints: List[str] = field(default_factory=list)
    allowed_deps: List[str] = field(default_factory=list)
    source_files: List[str] = field(default_factory=list)
    test_files: List[str] = field(default_factory=list)
    decisions: List[DecisionEntry] = field(default_factory=list)
    relations: List[RelationEdge] = field(default_factory=list)
    markdown_body: str = ""


def strip_wikilink_brackets(target: str) -> Tuple[str, bool]:
    match = re.fullmatch(r"\[\[([^\[\]]+)\]\]", target.strip())
    return (match.group(1).strip(), True) if match else (target.strip(), False)


def _unquote(raw: str) -> str:
    val = raw.strip()
    return val[1:-1] if len(val) >= 2 and val[0] == val[-1] and val[0] in ('"', "'") else val


def _parse_inline_array(raw: str) -> List[str]:
    inner = raw.strip()[1:-1].strip() if raw.strip().startswith("[") and raw.strip().endswith("]") else raw.strip()
    return [_unquote(p.strip()) for p in inner.split(",") if _unquote(p.strip())] if inner else []


def _quote_yaml(value: str) -> str:
    return '"' + value.replace("\\", "\\\\").replace('"', '\\"') + '"'


def _format_inline_array(items: List[str]) -> str:
    return "[" + ", ".join(_quote_yaml(i) for i in items) + "]" if items else "[]"


def parse_node_file(file_path: str) -> Tuple[Optional[ContextNodeDocument], Optional[str]]:
    """Строгий парсер YAML-шапки узла по SCHEMA.md v3.0."""
    try:
        with open(file_path, "r", encoding="utf-8") as handle:
            content = handle.read()
    except OSError as exc:
        return None, f"Cannot read file: {exc}"

    lines = content.splitlines()
    if not lines or lines[0].strip() != FRONTMATTER_DELIMITER:
        return None, "Missing closed YAML frontmatter block"
    end_idx = next((i for i in range(1, len(lines)) if lines[i].strip() == FRONTMATTER_DELIMITER), -1)
    if end_idx < 0:
        return None, "Unclosed YAML frontmatter block"

    fm_lines = lines[1:end_idx]
    body = "\n".join(lines[end_idx + 1 :]) + ("\n" if content.endswith("\n") else "")
    scalars: Dict[str, str] = {}
    inline_lists: Dict[str, List[str]] = {}
    ws_data: Dict[str, List[str]] = {}
    source_files, test_files = [], []
    relations: List[RelationEdge] = []
    decisions: List[DecisionEntry] = []
    section, cur_rel, cur_dec = "root", None, None

    for raw in fm_lines:
        stripped = raw.strip()
        if not stripped or stripped.startswith("#"):
            continue
        indent = len(raw) - len(raw.lstrip(" "))
        if indent == 0 and ":" in stripped and not stripped.startswith("-"):
            if cur_dec is not None:
                decisions.append(cur_dec)
                cur_dec = None
            key, rest = stripped.split(":", 1)
            key, rest_val = key.strip(), rest.strip()
            if key in ("workspace", "source_files", "test_files", "relations", "decisions"):
                section = "root" if rest_val == "[]" else key
            elif rest_val.startswith("["):
                inline_lists[key], section = _parse_inline_array(rest_val), "root"
            else:
                scalars[key], section = _unquote(rest_val), "root"
            continue

        if section == "workspace" and ":" in stripped:
            wk, wr = stripped.split(":", 1)
            ws_data[wk.strip()] = _parse_inline_array(wr)
        elif section == "source_files" and stripped.startswith("-"):
            source_files.append(_unquote(stripped[1:]))
        elif section == "test_files" and stripped.startswith("-"):
            test_files.append(_unquote(stripped[1:]))
        elif section == "relations":
            if stripped.startswith("- type:"):
                cur_rel = _unquote(stripped.split(":", 1)[1])
            elif stripped.startswith("target:") and cur_rel:
                relations.append(RelationEdge(cur_rel, _unquote(stripped.split(":", 1)[1])))
                cur_rel = None
        elif section == "decisions":
            if stripped.startswith("- id:"):
                if cur_dec is not None:
                    decisions.append(cur_dec)
                cur_dec = DecisionEntry(_unquote(stripped.split(":", 1)[1]))
            elif cur_dec and stripped.startswith("status:"):
                cur_dec.status = _unquote(stripped.split(":", 1)[1])
            elif cur_dec and stripped.startswith("superseded_by:"):
                sv = _unquote(stripped.split(":", 1)[1])
                cur_dec.superseded_by = None if sv in ("null", "") else sv

    if cur_dec is not None:
        decisions.append(cur_dec)

    missing = [k for k in ("id", "entityType", "title", "summary", "layer", "status", "updated_at") if not scalars.get(k)]
    if missing:
        return None, f"Missing required frontmatter keys: {', '.join(missing)}"

    sup_raw = scalars.get("superseded_by")
    return ContextNodeDocument(
        file_path=file_path,
        file_stem=os.path.splitext(os.path.basename(file_path))[0],
        node_id=scalars["id"],
        entity_type=scalars["entityType"],
        title=scalars["title"],
        summary=scalars["summary"],
        layer=scalars["layer"],
        status=scalars["status"],
        superseded_by=None if sup_raw in (None, "", "null") else sup_raw,
        updated_at=scalars["updated_at"],
        tags=inline_lists.get("tags", []),
        workspace=ws_data if ws_data else None,
        unit=scalars.get("unit"),
        execution=scalars.get("execution"),
        visibility=scalars.get("visibility"),
        constraints=inline_lists.get("constraints", []),
        allowed_deps=inline_lists.get("allowed_deps", []),
        source_files=source_files,
        test_files=test_files,
        decisions=decisions,
        relations=relations,
        markdown_body=body,
    ), None


def serialize_node(doc: ContextNodeDocument) -> str:
    """Детерминированная сериализация узла в формат SCHEMA.md v3.0."""
    lines = [
        FRONTMATTER_DELIMITER,
        f"id: {_quote_yaml(doc.node_id)}",
        f"entityType: {_quote_yaml(doc.entity_type)}",
        f"title: {_quote_yaml(doc.title)}",
        f"summary: {_quote_yaml(doc.summary)}",
        f"layer: {_quote_yaml(doc.layer)}",
        f"status: {_quote_yaml(doc.status)}",
    ]
    if doc.entity_type == "DecisionLog" or doc.superseded_by is not None:
        lines.append(f"superseded_by: {'null' if doc.superseded_by is None else _quote_yaml(doc.superseded_by)}")
    lines.append(f"updated_at: {_quote_yaml(doc.updated_at)}")

    if doc.entity_type == "Module":
        lines.extend([
            f"unit: {_quote_yaml(doc.unit or doc.file_stem)}",
            f"execution: {_quote_yaml(doc.execution or 'default')}",
            f"visibility: {_quote_yaml(doc.visibility or 'internal')}",
            f"constraints: {_format_inline_array(doc.constraints)}",
            f"allowed_deps: {_format_inline_array(doc.allowed_deps)}",
        ])
    lines.append(f"tags: {_format_inline_array(doc.tags)}")

    if doc.workspace:
        lines.append("workspace:")
        for wk in ("source_roots", "test_roots", "code_extensions", "ignored_dirs", "forbidden_tags"):
            lines.append(f"  {wk}: {_format_inline_array(doc.workspace.get(wk, []))}")

    if doc.entity_type == "Module":
        for key, arr in (("source_files", doc.source_files), ("test_files", doc.test_files)):
            if arr:
                lines.append(f"{key}:")
                lines.extend(f"  - {_quote_yaml(p)}" for p in arr)
            else:
                lines.append(f"{key}: []")

    if doc.entity_type == "DecisionLog":
        if doc.decisions:
            lines.append("decisions:")
            for d in doc.decisions:
                lines.extend([
                    f"  - id: {_quote_yaml(d.dec_id)}",
                    f"    status: {_quote_yaml(d.status)}",
                    f"    superseded_by: {'null' if d.superseded_by is None else _quote_yaml(d.superseded_by)}",
                ])
        else:
            lines.append("decisions: []")

    if doc.relations:
        lines.append("relations:")
        for r in doc.relations:
            lines.extend([f"  - type: {_quote_yaml(r.rel_type)}", f"    target: {_quote_yaml(r.target)}"])
    else:
        lines.append("relations: []")

    lines.append(FRONTMATTER_DELIMITER)
    body = ("\n" if not doc.markdown_body.startswith("\n") else "") + doc.markdown_body
    return "\n".join(lines) + (body if body.endswith("\n") else body + "\n")


def load_all_nodes(context_dir: str) -> Tuple[Dict[str, ContextNodeDocument], List[str]]:
    docs: Dict[str, ContextNodeDocument] = {}
    errors: List[str] = []
    idx_path = os.path.join(context_dir, "index.md")
    if not os.path.isfile(idx_path):
        return {}, [f"[FATAL] Missing index.md at {idx_path}"]
    idx_doc, err = parse_node_file(idx_path)
    if err or idx_doc is None:
        return {}, [f"[PARSE_ERROR] index.md: {err}"]
    docs["index"] = idx_doc

    for exp_type, sub in ENTITY_SUBFOLDERS.items():
        fpath_dir = os.path.join(context_dir, "entities", sub)
        if not os.path.isdir(fpath_dir):
            continue
        for fname in sorted(os.listdir(fpath_dir)):
            if not fname.endswith(".md") or fname.startswith("."):
                continue
            doc, p_err = parse_node_file(os.path.join(fpath_dir, fname))
            if p_err or doc is None:
                errors.append(f"[PARSE_ERROR] entities/{sub}/{fname}: {p_err}")
                continue
            if doc.entity_type != exp_type:
                errors.append(f"[SCHEMA_ERROR] entities/{sub}/{fname}: entityType '{doc.entity_type}' != '{exp_type}'")
            if doc.file_stem in docs:
                errors.append(f"[DUPLICATE_STEM] {doc.file_stem}")
            docs[doc.file_stem] = doc
    return docs, errors


def _default_body(title: str, summary: str) -> str:
    return (
        f"# {title}\n\n{summary}\n\n"
        "## 1. Architectural Role\n- <!-- Describe primary responsibility within the layer -->\n\n"
        "## 2. Hard Invariants & Boundaries\n- <!-- List non-negotiable isolation, dependency, or security rules -->\n\n"
        "## 3. State & Data Rules\n- <!-- Summarize state ownership, inputs, and outputs (do not list AST signatures) -->\n"
    )


def _merge_relations(existing: List[RelationEdge], auto_contains: List[str], auto_uses: List[str], child_pfx: str, uses_pfx: str) -> List[RelationEdge]:
    merged: List[RelationEdge] = []
    seen: Set[Tuple[str, str]] = set()
    for s in auto_contains:
        merged.append(RelationEdge("CONTAINS", f"[[{s}]]"))
        seen.add(("CONTAINS", f"[[{s}]]"))
    for e in existing:
        stem = strip_wikilink_brackets(e.target)[0]
        bracketed = f"[[{stem}]]"
        if e.rel_type == "CONTAINS" and not stem.startswith(child_pfx) and (e.rel_type, bracketed) not in seen:
            merged.append(RelationEdge("CONTAINS", bracketed))
            seen.add(("CONTAINS", bracketed))
    for s in auto_uses:
        bracketed = f"[[{s}]]"
        if ("USES", bracketed) not in seen:
            merged.append(RelationEdge("USES", bracketed))
            seen.add(("USES", bracketed))
    for e in existing:
        stem = strip_wikilink_brackets(e.target)[0]
        bracketed = f"[[{stem}]]"
        if e.rel_type != "CONTAINS" and not (e.rel_type == "USES" and stem.startswith(uses_pfx)):
            if (e.rel_type, bracketed) not in seen:
                merged.append(RelationEdge(e.rel_type, bracketed))
                seen.add((e.rel_type, bracketed))
    return merged


def _is_file_list_only_change(doc: ContextNodeDocument, existing: ContextNodeDocument) -> bool:
    """Проверяет, что изменились только механические списки source_files/test_files без прозы и структуры."""
    return (
        doc.node_id == existing.node_id
        and doc.entity_type == existing.entity_type
        and doc.title == existing.title
        and doc.summary == existing.summary
        and doc.layer == existing.layer
        and doc.status == existing.status
        and doc.superseded_by == existing.superseded_by
        and doc.tags == existing.tags
        and doc.workspace == existing.workspace
        and doc.unit == existing.unit
        and doc.execution == existing.execution
        and doc.visibility == existing.visibility
        and doc.constraints == existing.constraints
        and doc.allowed_deps == existing.allowed_deps
        and [(d.dec_id, d.status, d.superseded_by) for d in doc.decisions]
        == [(d.dec_id, d.status, d.superseded_by) for d in existing.decisions]
        and [(r.rel_type, r.target) for r in doc.relations]
        == [(r.rel_type, r.target) for r in existing.relations]
        and doc.markdown_body == existing.markdown_body
    )


def _write_if_changed(doc: ContextNodeDocument, existing: Optional[ContextNodeDocument], today: str) -> bool:
    os.makedirs(os.path.dirname(doc.file_path), exist_ok=True)
    if existing is not None and os.path.isfile(doc.file_path):
        doc.updated_at = existing.updated_at
        cand = serialize_node(doc)
        with open(doc.file_path, "r", encoding="utf-8") as h:
            if cand == h.read():
                return False
        if _is_file_list_only_change(doc, existing):
            with open(doc.file_path, "w", encoding="utf-8") as h:
                h.write(cand)
            return True
    doc.updated_at = today
    with open(doc.file_path, "w", encoding="utf-8") as h:
        h.write(serialize_node(doc))
    return True


def sync_from_snapshot(repo_root: str, context_dir: str, prune: bool = False) -> int:
    snap_path = os.path.join(context_dir, ".obsidian", "scan-snapshot.json")
    step01 = _load_step_module("01-context-scan.py", "step01_scan")
    if os.path.isfile(snap_path):
        with open(snap_path, "r", encoding="utf-8") as snap_handle:
            snapshot = json.load(snap_handle)
    else:
        snapshot = step01.scan_repository(repo_root, context_dir)

    prev_fps = snapshot.get("previous_api_fingerprints") or {}
    for m_stem, m_info in sorted((snapshot.get("modules") or {}).items()):
        new_fp = m_info.get("api_fingerprint") if isinstance(m_info, dict) else None
        old_fp = prev_fps.get(m_stem)
        if old_fp is not None and new_fp is not None and old_fp != new_fp:
            print(f"[02-SYNC] API_CHANGED: {m_stem}")

    today = datetime.date.today().isoformat()
    docs, errs = load_all_nodes(context_dir)
    if "index" not in docs:
        for e in errs:
            print(e, file=sys.stderr)
        return 1

    for sub in ENTITY_SUBFOLDERS.values():
        os.makedirs(os.path.join(context_dir, "entities", sub), exist_ok=True)

    index_doc = docs["index"]
    forbidden = {t.lower() for t in snapshot["workspace"].get("forbidden_tags", [])}
    created, updated, pruned = 0, 0, 0

    idx_targets = {strip_wikilink_brackets(e.target)[0] for e in index_doc.relations if e.rel_type == "CONTAINS"}
    idx_dirty = False
    for sys_stem in sorted(snapshot["systems"]):
        if sys_stem not in idx_targets:
            index_doc.relations.append(RelationEdge("CONTAINS", f"[[{sys_stem}]]"))
            idx_dirty = True
    if idx_dirty:
        _write_if_changed(index_doc, None, today)
        updated += 1

    for e in index_doc.relations:
        stem, _ = strip_wikilink_brackets(e.target)
        if e.rel_type == "CONTAINS" and stem.startswith("dec-") and stem not in docs:
            m = re.match(r"^dec-(\d{4}-\d{2}-\d{2})-(.+)$", stem)
            dec_id = f"dec:{m.group(1)}.{m.group(2)}" if m else f"dec:{stem[4:]}"
            title = step01.humanize_identifier(m.group(2) if m else stem[4:]) + " Decisions"
            dec_doc = ContextNodeDocument(
                file_path=os.path.join(context_dir, "entities", "decisions", f"{stem}.md"),
                file_stem=stem, node_id=dec_id, entity_type="DecisionLog", title=title,
                summary=f"Consolidated architectural decision log for {title.lower()}.",
                layer="CrossCutting", status="active", updated_at=today, tags=["adr-log"],
                decisions=[DecisionEntry(f"DEC-{today}-01", "active", None)], relations=[],
                markdown_body=f"# {title}\n\n## `DEC-{today}-01`: Baseline Architecture Record\n- **Why:** <!-- Why established -->\n- **Decision:** <!-- Enforced invariant -->\n",
            )
            _write_if_changed(dec_doc, None, today)
            created += 1

    sys_children = {s: [] for s in snapshot["systems"]}
    for m_stem, m_info in snapshot["modules"].items():
        if m_info["parent_stem"] in sys_children:
            sys_children[m_info["parent_stem"]].append(m_stem)

    for sys_stem, s_info in sorted(snapshot["systems"].items()):
        ex = docs.get(sys_stem)
        tags = [t for t in (ex.tags if ex and ex.tags else [f"{sys_stem[4:]}-contour"]) if t.lower() not in forbidden] or [f"{sys_stem[4:]}-contour"]
        s_doc = ContextNodeDocument(
            file_path=os.path.join(context_dir, "entities", "systems", f"{sys_stem}.md"),
            file_stem=sys_stem, node_id=ex.node_id if ex else f"sys:{sys_stem[4:]}",
            entity_type="System", title=ex.title if ex else s_info["title"],
            summary=ex.summary if ex else s_info["summary"], layer=s_info["layer"],
            status=ex.status if ex else "active", updated_at=today, tags=tags,
            relations=_merge_relations(ex.relations if ex else [], sorted(sys_children[sys_stem]), s_info["uses"], "mod-", "sys-"),
            markdown_body=ex.markdown_body if ex else _default_body(s_info["title"], s_info["summary"]),
        )
        if _write_if_changed(s_doc, ex, today):
            created += 1 if ex is None else 0
            updated += 0 if ex is None else 1

    for m_stem, m_info in sorted(snapshot["modules"].items()):
        ex = docs.get(m_stem)
        tags = [t for t in (ex.tags if ex and ex.tags else m_info["default_tags"]) if t.lower() not in forbidden] or ["module-slice"]
        m_doc = ContextNodeDocument(
            file_path=os.path.join(context_dir, "entities", "modules", f"{m_stem}.md"),
            file_stem=m_stem, node_id=ex.node_id if ex else m_info["node_id"],
            entity_type="Module", title=ex.title if ex else m_info["title"],
            summary=ex.summary if ex else m_info["default_summary"], layer=m_info["layer"],
            status=ex.status if ex else "active", updated_at=today, tags=tags,
            unit=m_info["unit"], execution=m_info["execution"], visibility=m_info["visibility"],
            constraints=m_info["constraints"], allowed_deps=m_info["allowed_deps"],
            source_files=m_info["source_files"], test_files=m_info["test_files"],
            relations=_merge_relations(ex.relations if ex else [], sorted(m_info["child_module_stems"]), sorted(m_info["uses_module_stems"]), "mod-", "mod-"),
            markdown_body=ex.markdown_body if ex else _default_body(m_info["title"], m_info["default_summary"]),
        )
        if _write_if_changed(m_doc, ex, today):
            created += 1 if ex is None else 0
            updated += 0 if ex is None else 1

    for stem, d in list(docs.items()):
        if d.entity_type in ("Contract", "Workflow", "DecisionLog") and d.relations:
            norm_rels = [RelationEdge(r.rel_type, f"[[{strip_wikilink_brackets(r.target)[0]}]]") for r in d.relations]
            if [(r.rel_type, r.target) for r in norm_rels] != [(r.rel_type, r.target) for r in d.relations]:
                d.relations = norm_rels
                if _write_if_changed(d, None, today):
                    updated += 1

    if prune:
        for stem, d in list(docs.items()):
            if d.entity_type == "Module" and stem not in snapshot["modules"]:
                os.remove(d.file_path)
                pruned += 1

    obs_dir = os.path.join(context_dir, ".obsidian")
    if os.path.isdir(obs_dir):
        obs_path = os.path.join(obs_dir, "graph.json")
        existing_obs = {}
        if os.path.isfile(obs_path):
            try:
                existing_obs = json.load(open(obs_path, "r", encoding="utf-8"))
            except (OSError, ValueError):
                existing_obs = {}
        obs_cfg = dict(existing_obs)
        obs_cfg.update({
            "collapse-filter": False, "search": "", "showTags": False, "showAttachments": False,
            "hideUnresolved": True, "showOrphans": False, "collapse-color-groups": True,
            "colorGroups": EXPECTED_OBSIDIAN_COLOR_GROUPS, "collapse-display": False, "showArrow": True,
            "textFadeMultiplier": -2, "nodeSizeMultiplier": 1.22, "lineSizeMultiplier": 1,
            "collapse-forces": False, "centerStrength": 0.52, "repelStrength": 10,
            "linkStrength": 1, "linkDistance": 250, "close": True,
        })
        if obs_cfg.get("scale", 0) < 0.5:
            obs_cfg["scale"] = 0.65
        desired_obs = json.dumps(obs_cfg, indent=2) + "\n"
        cur_obs = open(obs_path, "r", encoding="utf-8").read() if os.path.isfile(obs_path) else ""
        if cur_obs != desired_obs:
            with open(obs_path, "w", encoding="utf-8") as h:
                h.write(desired_obs)
            updated += 1

    print(f"[02-SYNC] OK [{context_dir}] | created={created}, updated={updated}, pruned={pruned}, systems={len(snapshot['systems'])}, modules={len(snapshot['modules'])}")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description="Step 02: Idempotently sync deterministic YAML headers & edges into context directory.")
    parser.add_argument("--context-dir", default=".context", help="Relative or absolute path to context root")
    parser.add_argument("--root", default=os.path.dirname(SCRIPT_DIR), help="Repository root")
    parser.add_argument("--prune", action="store_true", help="Remove obsolete Module nodes no longer on disk")
    args = parser.parse_args()
    repo_root = os.path.abspath(args.root)
    ctx_dir = args.context_dir if os.path.isabs(args.context_dir) else os.path.join(repo_root, args.context_dir)
    return sync_from_snapshot(repo_root, ctx_dir, prune=args.prune)


if __name__ == "__main__":
    sys.exit(main())
