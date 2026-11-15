#!/usr/bin/env python3
"""Zero-token Swift 6 API header builder, layer-boundary linter & subagent step gauge for AgenticFactoryKit.

Usage:
  1. Generate slice-scoped API header + TOC (defaults to /tmp or --out-dir <scratch_dir>):
     python3 scripts/kit-dev-tools.py slice-header --out-dir <scratch_dir> [path_substring ...]

  2. Static & architectural hygiene audit across targets:
     python3 scripts/kit-dev-tools.py audit DesignSystem FeatureChat FeaturesTests ...

  3. Measure subagent step count & compaction checkpoints:
     python3 scripts/kit-dev-tools.py gauge <subagent_conversation_id>
"""
import argparse
import glob
import json
import os
import re
import subprocess
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
PKG = os.path.join(ROOT, "Packages/AgenticFactoryKit")
BRAIN_ROOT = os.path.expanduser("~/.gemini/antigravity/brain")

ALL_TARGETS = [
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

FEATURE_TARGETS = {
    "FeatureProjects",
    "FeatureOrchestration",
    "FeatureChat",
    "FeatureTerminal",
    "FeatureSourceControl",
    "FeatureDiagnostics",
    "FeatureSettings",
}


def _extract_swift_api_stub(raw_lines):
    """Extract compact Swift interface (package/public types including nested namespaces, protocol reqs, enum cases, members)."""
    cleaned = []
    for ln in raw_lines:
        no_comment = re.sub(r"//.*", "", ln).rstrip()
        if no_comment.strip():
            cleaned.append(no_comment)

    out = []
    depth = 0
    container_stack = []

    type_open_re = re.compile(
        r"^\s*(?:@[A-Za-z0-9_()\s]+\s+)*(?:nonisolated\s+)?(package|public)\s+"
        r"(?:final\s+|indirect\s+)?(protocol|struct|class|actor|enum|extension|typealias)\b(.*)$"
    )
    member_start_re = re.compile(
        r"^\s*(?:@[A-Za-z0-9_()\s]+\s+)*(?:nonisolated\s+|mutating\s+|override\s+)*"
        r"(?:(package|public|private|fileprivate|internal)\s+)?"
        r"(?:(static|class)\s+)?"
        r"(init|func|var|let|case|subscript|associatedtype|typealias)\b"
    )

    def _flush_containers_above(cur_depth):
        while container_stack and cur_depth < container_stack[-1][0]:
            _, _, chdr, cmems, indent = container_stack.pop()
            pad = "  " * indent
            target_list = container_stack[-1][3] if container_stack else out
            if cmems:
                target_list.append(f"{pad}{chdr} {{")
                target_list.extend(cmems)
                target_list.append(f"{pad}}}")
            else:
                target_list.append(f"{pad}{chdr} {{}}")

    i = 0
    n = len(cleaned)
    while i < n:
        ln = cleaned[i]
        stripped = ln.strip()

        if depth == 0 or (container_stack and depth == container_stack[-1][0]):
            m = type_open_re.match(ln)
            if m:
                kind = m.group(2)
                hdr = stripped
                if kind != "typealias":
                    while "{" not in hdr and i + 1 < n:
                        i += 1
                        hdr += " " + cleaned[i].strip()
                open_braces = hdr.count("{")
                close_braces = hdr.count("}")
                indent = len(container_stack)
                pad = "  " * indent
                target_list = container_stack[-1][3] if container_stack else out
                if kind == "typealias" or (open_braces > 0 and open_braces == close_braces):
                    target_list.append(pad + re.sub(r"\s+", " ", hdr))
                else:
                    hdr_head = hdr.split("{", 1)[0].strip()
                    ckind = "pkg_ext" if kind == "extension" else kind
                    container_stack.append((depth + open_braces, ckind, hdr_head, [], indent))
                depth += open_braces - close_braces
                _flush_containers_above(depth)
                i += 1
                continue

        if container_stack and depth == container_stack[-1][0]:
            _, ckind, _, members, indent = container_stack[-1]
            mm = member_start_re.match(ln)
            if mm:
                vis, _, decl_kw = mm.group(1), mm.group(2), mm.group(3)
                keep = False
                if ckind == "protocol" and vis not in ("private", "fileprivate"):
                    keep = True
                elif ckind == "enum" and decl_kw == "case" and vis not in ("private", "fileprivate"):
                    keep = True
                elif ckind == "pkg_ext" and vis not in ("private", "fileprivate", "internal"):
                    keep = True
                elif vis in ("package", "public"):
                    keep = True

                if keep:
                    sig_lines = [stripped]
                    paren_balance = stripped.count("(") - stripped.count(")")
                    brace_delta = stripped.count("{") - stripped.count("}")
                    while paren_balance > 0 and i + 1 < n:
                        i += 1
                        nxt = cleaned[i].strip()
                        sig_lines.append(nxt)
                        paren_balance += nxt.count("(") - nxt.count(")")
                        brace_delta += nxt.count("{") - nxt.count("}")
                    sig = re.sub(r"\s+", " ", " ".join(sig_lines))
                    mpad = "  " * (indent + 1)
                    if ckind == "protocol":
                        members.append(mpad + sig)
                    elif decl_kw in ("let", "var"):
                        head = sig.split("{", 1)[0].split("=", 1)[0].strip()
                        members.append(mpad + head)
                    else:
                        head = sig.split("{", 1)[0].strip()
                        members.append(mpad + head)
                    depth += brace_delta
                    _flush_containers_above(depth)
                    i += 1
                    continue

        depth += ln.count("{") - ln.count("}")
        _flush_containers_above(depth)
        i += 1

    return out


def build_slice_header(out_dir, patterns):
    """Build a slice-scoped Swift API header + line-indexed TOC."""
    os.makedirs(out_dir, exist_ok=True)
    header_out = os.path.join(out_dir, "slice_api_header.md")
    toc_out = os.path.join(out_dir, "slice_toc.md")

    lines = [
        "# Slice-Scoped Swift 6 `package`/`public` API Header",
        "> Exact signatures & token names required by this slice. Do NOT `read_file` ready modules.\n",
    ]
    toc = ["# Line-Indexed TOC for `slice_api_header.md`\n"]
    matched_files = 0
    for t in ALL_TARGETS:
        tdir = os.path.join(PKG, "Sources", t)
        if not os.path.isdir(tdir):
            continue
        t_entries = []
        for f in sorted(glob.glob(os.path.join(tdir, "**/*.swift"), recursive=True)):
            rel = os.path.relpath(f, os.path.join(PKG, "Sources"))
            if rel.endswith("Module.swift"):
                continue
            if patterns and not any(p in rel for p in patterns):
                continue
            stubs = _extract_swift_api_stub(open(f, encoding="utf-8").read().splitlines())
            if stubs:
                matched_files += 1
                t_entries.append((rel, stubs))
        if t_entries:
            mod_start = len(lines) + 1
            lines.append(f"## Module `{t}`")
            toc.append(f"## Module `{t}` (starts L{mod_start})")
            for rel, stubs in t_entries:
                f_start = len(lines) + 1
                lines.append(f"### `{rel}`")
                lines.append("```swift")
                lines.extend(stubs)
                lines.append("```")
                f_end = len(lines)
                toc.append(f"- `{rel}`: L{f_start}-L{f_end}")
            lines.append("")
            toc.append("")

    with open(header_out, "w", encoding="utf-8") as out:
        out.write("\n".join(lines))
    size_bytes = os.path.getsize(header_out)
    with open(toc_out, "w", encoding="utf-8") as out:
        out.write("\n".join(toc))
    print(
        f"Wrote slice API header: {header_out} "
        f"({matched_files} files -> {len(lines)} lines, {size_bytes} bytes); TOC: {toc_out}"
    )


def audit(targets, allow_cutover=False):
    """Run static quality, ABOUTME, line-ceiling, and hexagonal boundary checks."""
    issues = []
    checked = 0
    for area in ("Sources", "Tests"):
        for t in targets:
            tdir = os.path.join(PKG, area, t)
            if not os.path.isdir(tdir):
                continue
            for f in sorted(glob.glob(os.path.join(tdir, "**/*.swift"), recursive=True)):
                rel = os.path.relpath(f, PKG)
                if os.path.basename(f).endswith("Module.swift"):
                    issues.append(f"[LEFTOVER_PLACEHOLDER] {rel}")
                    continue
                checked += 1
                raw_lines = open(f, encoding="utf-8").read().splitlines()
                n = len(raw_lines)
                if n > 500:
                    issues.append(f"[LINE_CEILING >500] {rel}: {n} lines")
                if len(raw_lines) < 4 or not (
                    raw_lines[0].startswith("// ABOUTME: ")
                    and raw_lines[1].startswith("// ROLE: ")
                    and raw_lines[2].startswith("// BOUNDARIES: ")
                    and raw_lines[3].startswith("// CONTEXT: ")
                ):
                    issues.append(f"[MISSING_ABOUTME] {rel}")

                code_lines = [re.sub(r"//.*", "", ln) for ln in raw_lines]
                text = "\n".join(code_lines)

                if area == "Sources":
                    if re.search(r"\bBundle\.main\b", text):
                        issues.append(f"[FORBIDDEN_BUNDLE_MAIN] {rel}")
                    if re.search(r"\b(fatalError|print|NSLog)\s*\(", text):
                        issues.append(f"[FORBIDDEN_DEBUG_CALL] {rel}")

                for idx, ln in enumerate(raw_lines, 1):
                    if ln.strip().startswith("//") and re.search(r"\b(TODO|FIXME|HACK|XXX)\b", ln):
                        issues.append(f"[COMMENT_MARKER] {rel}:{idx}")

                if t == "PresentationState" and area == "Sources":
                    for bad_mod in (
                        "SwiftUI",
                        "AppKit",
                        "WebKit",
                        "EngineRuntime",
                        "EngineSandbox",
                        "EngineContext",
                        "PlatformServices",
                        "SystemHarness",
                        "DesignSystem",
                    ):
                        if re.search(rf"^\s*(?:package\s+|internal\s+|public\s+)?import\s+{bad_mod}\b", text, re.M):
                            issues.append(f"[FORBIDDEN_IMPORT_IN_STATE:{bad_mod}] {rel}")

                if t == "DesignSystem" and area == "Sources":
                    for bad_mod in (
                        "EngineRuntime",
                        "EngineSandbox",
                        "EngineContext",
                        "PlatformServices",
                        "SystemHarness",
                        "PresentationState",
                    ):
                        if re.search(rf"^\s*(?:package\s+|internal\s+|public\s+)?import\s+{bad_mod}\b", text, re.M):
                            issues.append(f"[FORBIDDEN_IMPORT_IN_DS:{bad_mod}] {rel}")
                    if re.search(r"^\s*(?:package|public)\s+import\s+AppKit\b", text, re.M):
                        issues.append(f"[LEAKED_APPKIT_IN_DS] {rel}")

                if t in FEATURE_TARGETS and area == "Sources":
                    for bad_mod in (
                        "EngineRuntime",
                        "EngineSandbox",
                        "EngineContext",
                        "PlatformServices",
                        "SystemHarness",
                        "MCP",
                    ):
                        if re.search(rf"^\s*(?:package\s+|internal\s+|public\s+)?import\s+{bad_mod}\b", text, re.M):
                            issues.append(f"[FORBIDDEN_IMPORT_IN_FEATURE:{bad_mod}] {rel}")
                    if t != "FeatureTerminal" and re.search(
                        r"^\s*(?:package\s+|internal\s+|public\s+)?import\s+SwiftTerm\b", text, re.M
                    ):
                        issues.append(f"[SWIFTTERM_OUTSIDE_TERMINAL] {rel}")
                    if t != "FeatureSourceControl" and re.search(
                        r"^\s*(?:package\s+|internal\s+|public\s+)?import\s+STTextView\b", text, re.M
                    ):
                        issues.append(f"[STTEXTVIEW_OUTSIDE_SOURCE_CONTROL] {rel}")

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

    if not allow_cutover:
        st = subprocess.check_output(["git", "-C", ROOT, "status", "--porcelain"], text=True)
        for ln in st.splitlines():
            path = ln[3:]
            if path.startswith(("agentic-factory/", "agentic-factoryTests/", "agentic-factoryUITests/", ".context/")):
                issues.append(f"[PROTECTED_PATH_MODIFIED] {ln}")

    print(f"Audited {checked} Swift files across {targets}.")
    if issues:
        print(f"FOUND {len(issues)} ISSUES:")
        for i in issues:
            print("  -", i)
        sys.exit(1)
    else:
        print("STATIC AUDIT PASSED: 0 issues!")


def gauge(conv_id):
    """Report subagent total_steps, checkpoints, and full transcript size."""
    tpath = os.path.join(BRAIN_ROOT, conv_id, ".system_generated/logs/transcript.jsonl")
    fpath = os.path.join(BRAIN_ROOT, conv_id, ".system_generated/logs/transcript_full.jsonl")
    rows = [json.loads(ln) for ln in open(tpath, encoding="utf-8")]
    total = len(rows)
    checkpoints = [r.get("step_index") for r in rows if r.get("type") == "CHECKPOINT"]
    last_cp = checkpoints[-1] if checkpoints else None
    since_cp = (total - 1 - last_cp) if last_cp is not None else total
    kb = os.path.getsize(fpath) / 1024.0 if os.path.exists(fpath) else 0.0
    print(
        f"CONTEXT GAUGE [{conv_id[:8]}]: total_steps={total}, "
        f"checkpoints={checkpoints}, steps_since_last_checkpoint={since_cp}, "
        f"transcript_full={kb:.1f}KB"
    )


def main():
    parser = argparse.ArgumentParser(description="AgenticFactoryKit slice & audit developer tool")
    sub = parser.add_subparsers(dest="cmd", required=True)

    p_hdr = sub.add_parser("slice-header", help="Generate slice_api_header.md and slice_toc.md")
    p_hdr.add_argument("--out-dir", default="/tmp/af_slice", help="Directory to write header & TOC")
    p_hdr.add_argument("patterns", nargs="*", help="Substring filters on <Target>/<Path>.swift")

    p_aud = sub.add_parser("audit", help="Audit Swift targets for SRP ceiling, ABOUTME, and boundaries")
    p_aud.add_argument("--allow-cutover", action="store_true", help="Allow legacy/context edits during Phase 5")
    p_aud.add_argument("targets", nargs="+", help="Target directory names under Sources/ or Tests/")

    p_gge = sub.add_parser("gauge", help="Measure subagent step count and compaction checkpoints")
    p_gge.add_argument("conv_id", help="Subagent conversation UUID")

    args = parser.parse_args()
    if args.cmd == "slice-header":
        build_slice_header(args.out_dir, args.patterns)
    elif args.cmd == "audit":
        audit(args.targets, allow_cutover=args.allow_cutover)
    elif args.cmd == "gauge":
        gauge(args.conv_id)


if __name__ == "__main__":
    main()
