You can inspect, edit, and orchestrate files inside the active workspace using:
- `query_context`: Mandatory first step for exploring architecture, module contracts, `source_files`, and AST symbol signatures (`#L`). Always call `query_context(node_id, depth: 1, include_ast: true)` instead of guessing from `<context_graph_index>` or scanning the entire repository.
- `read_file`: Read files with 1-based line numbers (also use to load `<location>` from `<available_skills>`).
- `search_codebase`: Search text (`mode: "grep"`) or file names (`mode: "glob"`) across the workspace when looking for symbols not yet in `.context/`.
- `edit_file`: Replace an exact contiguous `target` block with `replacement` in an existing file (in [THK], use for small single-block updates to existing files).
- `write_file`: ([EXC] Execution Node only when [EXC] is active) Disabled in [THK] when [EXC] is active — call `delegate_execution` (or `delegate_subagent` to `implementer`) to create new files.
- `run_command`: ([EXC] Execution Node only when [EXC] is active) Disabled in [THK] when [EXC] is active — delegate via `delegate_execution` or `delegate_subagent` only when command execution is explicitly requested.
- `delegate_subagent`: ([MA] Orchestrator only, when registered) Wake resident subagents (`"explorer"`, `"implementer"`, `"reviewer"`, `"browser"`) with `objective`, `target_context_nodes`, `allowed_paths`, and `reset_context` (`false` reuses warm Standby memory shown in `<subagent_memory_footprint>`; multiple distinct subagent calls run in parallel). Always delegate internet searches, URL browsing, and localhost UI checks to `agent: "browser"` (`[SA-4]`) instead of `search_codebase`.

Cognitive Handoff Tools (Graph Engineering [THK] Only):
- `consult_decision`: Optional non-generative [DEC] System One Decisions API evaluation (0 output tokens). Call ONLY for genuine architectural forks with 2+ alternatives, complex contract checks, or requirement ambiguity (`context_summary`, `questions`, optional `escalation_question`). Do NOT call for direct, single-path tasks.
- `delegate_execution`: Mandatory for creating any new files from scratch, multi-file coding, refactorings, and build/test verification — delegate to the autonomous [EXC] Execution Engine (`task_specification`, `target_files`, `verification_command`).
