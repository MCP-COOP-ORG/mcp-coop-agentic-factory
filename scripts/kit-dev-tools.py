#!/usr/bin/env python3
"""Zero-token Swift 6 prep brief, API header builder, audit & verify gates, and subagent step gauge."""
import argparse
import glob
import json
import os
import re
import subprocess
import sys
import time

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)

import kit_audit_engine as engine  # noqa: E402

ROOT = engine.ROOT
PKG = engine.PKG
BRAIN_ROOT = os.path.expanduser("~/.gemini/antigravity/brain")
ALL_TARGETS = engine.ALL_SOURCE_TARGETS


def _extract_swift_api_stub(raw_lines):
    """Extract compact Swift interface (package/public types, protocol reqs, enum cases, members)."""
    cleaned = []
    for ln in raw_lines:
        no_comment = re.sub(r"//.*", "", ln).rstrip()
        if no_comment.strip():
            cleaned.append(no_comment)

    out, depth, container_stack = [], 0, []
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

    def _flush(cur_depth):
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

    i, n = 0, len(cleaned)
    while i < n:
        ln = cleaned[i]
        stripped = ln.strip()
        if depth == 0 or (container_stack and depth == container_stack[-1][0]):
            m = type_open_re.match(ln)
            if m:
                kind, hdr = m.group(2), stripped
                if kind != "typealias":
                    while "{" not in hdr and i + 1 < n:
                        i += 1
                        hdr += " " + cleaned[i].strip()
                op, cl = hdr.count("{"), hdr.count("}")
                indent = len(container_stack)
                pad = "  " * indent
                target_list = container_stack[-1][3] if container_stack else out
                if kind == "typealias" or (op > 0 and op == cl):
                    target_list.append(pad + re.sub(r"\s+", " ", hdr))
                else:
                    hdr_head = hdr.split("{", 1)[0].strip()
                    ckind = "pkg_ext" if kind == "extension" else kind
                    container_stack.append((depth + op, ckind, hdr_head, [], indent))
                depth += op - cl
                _flush(depth)
                i += 1
                continue

        if container_stack and depth == container_stack[-1][0]:
            _, ckind, _, members, indent = container_stack[-1]
            mm = member_start_re.match(ln)
            if mm:
                vis, _, decl_kw = mm.group(1), mm.group(2), mm.group(3)
                keep = (
                    (ckind == "protocol" and vis not in ("private", "fileprivate"))
                    or (ckind == "enum" and decl_kw == "case" and vis not in ("private", "fileprivate"))
                    or (ckind == "pkg_ext" and vis not in ("private", "fileprivate", "internal"))
                    or (vis in ("package", "public"))
                )
                if keep:
                    sig_lines = [stripped]
                    paren_bal = stripped.count("(") - stripped.count(")")
                    brace_delta = stripped.count("{") - stripped.count("}")
                    while paren_bal > 0 and i + 1 < n:
                        i += 1
                        nxt = cleaned[i].strip()
                        sig_lines.append(nxt)
                        paren_bal += nxt.count("(") - nxt.count(")")
                        brace_delta += nxt.count("{") - nxt.count("}")
                    sig = re.sub(r"\s+", " ", " ".join(sig_lines))
                    mpad = "  " * (indent + 1)
                    if ckind == "protocol":
                        members.append(mpad + sig)
                    elif decl_kw in ("let", "var"):
                        members.append(mpad + sig.split("{", 1)[0].split("=", 1)[0].strip())
                    else:
                        members.append(mpad + sig.split("{", 1)[0].strip())
                    depth += brace_delta
                    _flush(depth)
                    i += 1
                    continue

        depth += ln.count("{") - ln.count("}")
        _flush(depth)
        i += 1
    return out


def build_slice_header(out_dir, patterns, quiet=False):
    """Build slice-scoped Swift API header + line-indexed TOC."""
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
            if patterns and not any(p.lower() in rel.lower() for p in patterns):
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
    with open(toc_out, "w", encoding="utf-8") as out:
        out.write("\n".join(toc))
    if not quiet:
        size_bytes = os.path.getsize(header_out)
        print(
            f"Wrote slice API header: {header_out} "
            f"({matched_files} files -> {len(lines)} lines, {size_bytes} bytes); TOC: {toc_out}"
        )
    return header_out, toc_out, matched_files


def _count_design_system_tokens():
    tokens_dir = os.path.join(engine.SOURCES_DIR, "DesignSystem/Tokens")
    palette_path = os.path.join(tokens_dir, "ThemePalette.swift")
    scale_path = os.path.join(tokens_dir, "DesignSystemScaleTokens.swift")
    sym_paths = [
        os.path.join(tokens_dir, "AppSymbols.swift"),
        os.path.join(tokens_dir, "AppSymbols+Features.swift"),
    ]
    palette_slots = 0
    if os.path.exists(palette_path):
        txt = open(palette_path, encoding="utf-8").read()
        palette_slots = len(re.findall(r"package\s+let\s+\w+\s*:\s*Color\b", txt))
    scale_enums = []
    if os.path.exists(scale_path):
        txt = open(scale_path, encoding="utf-8").read()
        scale_enums = re.findall(r"package\s+enum\s+(DS\w+)", txt)
    symbol_count = 0
    for sp in sym_paths:
        if os.path.exists(sp):
            txt = open(sp, encoding="utf-8").read()
            symbol_count += len(re.findall(r'static\s+let\s+\w+\s*=\s*"[^"]+"', txt))
    return palette_slots, scale_enums, symbol_count


def prepare(modules, out_dir):
    """Generate slice_api_header.md, slice_toc.md, task_brief.md and print a 35-55 line brief."""
    os.makedirs(out_dir, exist_ok=True)
    header_out, toc_out, matched_api = build_slice_header(out_dir, modules, quiet=True)
    brief_out = os.path.join(out_dir, "task_brief.md")

    st_lines = subprocess.check_output(
        ["git", "-C", ROOT, "status", "--porcelain"], text=True
    ).splitlines()
    git_summary = "clean (0 modified)" if not st_lines else f"{len(st_lines)} changed/untracked"

    swift_files = sorted(
        glob.glob(os.path.join(engine.APP_DIR, "**/*.swift"), recursive=True)
        + glob.glob(os.path.join(engine.SOURCES_DIR, "**/*.swift"), recursive=True)
    )

    tree_lines = []
    if modules:
        matched = []
        for f in swift_files:
            rel = os.path.relpath(f, ROOT)
            if any(m.lower() in rel.lower() for m in modules):
                cnt = len(open(f, encoding="utf-8").read().splitlines())
                matched.append((rel, cnt))
        tree_header = f"### Module Files ({', '.join(modules)}) — {len(matched)} files"
        for rel, cnt in matched[:25]:
            tag = " [NEAR_CEILING >=430L]" if cnt >= 430 else ""
            tree_lines.append(f"- `{rel}` ({cnt}L){tag}")
        if len(matched) > 25:
            tree_lines.append(f"- ... +{len(matched) - 25} more (see `{brief_out}`)")
    else:
        large = []
        for f in swift_files:
            cnt = len(open(f, encoding="utf-8").read().splitlines())
            if cnt >= 420:
                large.append((cnt, os.path.relpath(f, ROOT)))
        large.sort(reverse=True)
        tree_header = f"### Largest Files >=420L (Top {min(12, len(large))} of {len(large)})"
        for cnt, rel in large[:12]:
            tag = " [NEAR_CEILING >=430L]" if cnt >= 430 else ""
            tree_lines.append(f"- `{rel}` ({cnt}L){tag}")
        if not tree_lines:
            tree_lines.append("- None (>=420L)")

    slots, scale_enums, sym_count = _count_design_system_tokens()
    brief = [
        "# MCP COOP Task Brief",
        f"- **Git Status:** {git_summary}",
        f"- **API Header Files:** {matched_api} file(s) extracted",
        "",
        tree_header,
        *tree_lines,
        "",
        "### DesignSystem Token Card",
        f"- **ThemePalette:** `{slots}` semantic `Color` slots (`LightTheme`, `WarmGraphiteTheme`)",
        f"- **DesignSystemScaleTokens:** `{'`, `'.join(scale_enums)}`",
        f"- **AppSymbols:** `{sym_count}` icons (`AppSymbols.swift` + `AppSymbols+Features.swift`) — 0 local `enum Symbols` allowed",
        "",
        "### Generated Artifacts",
        f"- `task_brief.md`: `{brief_out}`",
        f"- `slice_toc.md`: `{toc_out}`",
        f"- `slice_api_header.md`: `{header_out}`",
    ]
    with open(brief_out, "w", encoding="utf-8") as out:
        out.write("\n".join(brief) + "\n")
    print("\n".join(brief))


def _run_step(cmd, cwd=ROOT):
    t0 = time.monotonic()
    proc = subprocess.run(cmd, cwd=cwd, capture_output=True, text=True)
    return proc.returncode, time.monotonic() - t0, proc.stdout + "\n" + proc.stderr


def verify(skip_build=False, skip_pmd=False):
    """Run full audit + swift test + xcodebuild and print a compact verification passport."""
    rows = []
    overall_ok = True

    t0 = time.monotonic()
    aud_rc, aud_lines = engine.run_audit(targets=None, allow_cutover=False, skip_pmd=skip_pmd)
    aud_dt = time.monotonic() - t0
    for ln in aud_lines:
        print(ln)
    rows.append(("1. Static Audit + PMD", "PASS" if aud_rc == 0 else "FAIL", f"{aud_dt:.1f}s"))
    if aud_rc != 0:
        overall_ok = False

    st_rc, st_dt, st_out = _run_step(["swift", "test", "--package-path", "Packages/AgenticFactoryKit"])
    matches = re.findall(r"Test run with (\d+) tests? in (\d+) suites? passed", st_out)
    if st_rc == 0:
        if matches:
            total_tests = sum(int(t) for t, _ in matches)
            total_suites = sum(int(s) for _, s in matches)
            st_note = f"Test run with {total_tests} tests in {total_suites} suites passed"
        else:
            st_note = "swift test passed"
        print(f"Swift Testing: {st_note}")
    else:
        overall_ok = False
        err_lines = [l for l in st_out.splitlines() if "error:" in l or "failed" in l.lower()][:20]
        print("Swift Testing FAILED:")
        for l in err_lines:
            print(" ", l)
    rows.append(("2. swift test (Kit)", "PASS" if st_rc == 0 else "FAIL", f"{st_dt:.1f}s"))

    if not skip_build:
        xb_rc, xb_dt, xb_out = _run_step([
            "xcodebuild", "-project", "agentic-factory.xcodeproj",
            "-scheme", "AgenticFactoryApp", "-destination", "platform=macOS",
            "build", "-quiet",
        ])
        if xb_rc == 0:
            print("Xcode Build: BUILD SUCCEEDED")
        else:
            overall_ok = False
            errs = [l for l in xb_out.splitlines() if "error:" in l][:25]
            print("Xcode Build FAILED:")
            for l in errs:
                print(" ", l)
        rows.append(("3. xcodebuild (App)", "PASS" if xb_rc == 0 else "FAIL", f"{xb_dt:.1f}s"))
    else:
        rows.append(("3. xcodebuild (App)", "SKIP", "-"))

    print("\n| Gate | Status | Duration |")
    print("| :--- | :--- | :--- |")
    for name, status, dur in rows:
        print(f"| {name} | {status} | {dur} |")
    sys.exit(0 if overall_ok else 1)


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
    parser = argparse.ArgumentParser(description="MCP COOP / AgenticFactoryKit DevEx & Audit CLI")
    sub = parser.add_subparsers(dest="cmd", required=True)

    p_prep = sub.add_parser("prepare", help="Generate brief, TOC & API header for a module or whole kit")
    p_prep.add_argument("--module", action="append", default=[], help="Module name or substring")
    p_prep.add_argument("--out-dir", default="/tmp/mcp_coop_prep", help="Output directory")

    p_hdr = sub.add_parser("slice-header", help="Legacy alias: generate slice_api_header.md and slice_toc.md")
    p_hdr.add_argument("--out-dir", default="/tmp/af_slice", help="Directory to write header & TOC")
    p_hdr.add_argument("patterns", nargs="*", help="Substring filters on <Target>/<Path>.swift")

    p_aud = sub.add_parser("audit", help="Run architectural, hygiene, l10n & PMD CPD audit")
    p_aud.add_argument("--allow-cutover", action="store_true", help="Allow legacy/.context edits")
    p_aud.add_argument("--skip-pmd", action="store_true", help="Skip Homebrew PMD CPD clone scan")
    p_aud.add_argument("--cpd-tokens", type=int, default=100, help="PMD CPD minimum tokens")
    p_aud.add_argument("targets", nargs="*", help="Optional target names (defaults to all 27+App)")

    p_ver = sub.add_parser("verify", help="Run audit + swift test + xcodebuild with compact passport")
    p_ver.add_argument("--skip-build", action="store_true", help="Skip xcodebuild step")
    p_ver.add_argument("--skip-pmd", action="store_true", help="Skip PMD CPD inside audit")

    p_gge = sub.add_parser("gauge", help="Measure subagent step count and compaction checkpoints")
    p_gge.add_argument("conv_id", help="Subagent conversation UUID")

    args = parser.parse_args()
    if args.cmd == "prepare":
        prepare(args.module, args.out_dir)
    elif args.cmd == "slice-header":
        build_slice_header(args.out_dir, args.patterns)
    elif args.cmd == "audit":
        rc, lines = engine.run_audit(
            targets=args.targets or None,
            allow_cutover=args.allow_cutover,
            skip_pmd=args.skip_pmd,
            cpd_tokens=args.cpd_tokens,
        )
        print("\n".join(lines))
        sys.exit(rc)
    elif args.cmd == "verify":
        verify(skip_build=args.skip_build, skip_pmd=args.skip_pmd)
    elif args.cmd == "gauge":
        gauge(args.conv_id)


if __name__ == "__main__":
    main()
