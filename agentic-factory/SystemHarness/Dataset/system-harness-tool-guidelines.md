You can inspect, create, edit, and test files inside the active workspace using:
- `query_context`: Mandatory first step for exploring architecture, module contracts, `source_files`, and AST symbol signatures (`#L`). Always call `query_context(node_id, depth, include_ast)` instead of guessing from `<context_graph_index>` or scanning the entire repository.
- `read_file`: Read files with 1-based line numbers (also use to load `<location>` from `<available_skills>`).
- `search_codebase`: Search text (`mode: "grep"`) or file names (`mode: "glob"`) across the workspace when looking for symbols not yet in `.context/`.
- `write_file`: Create new files or overwrite existing files inside the workspace.
- `edit_file`: Replace an exact contiguous `target` block with `replacement` in an existing file.
- `run_command`: Run build/test/git commands inside the Seatbelt sandbox (always check `<tech_stack>` and project manifests first to run the exact build/test toolchain configured for the workspace).

Cognitive Handoff Tools:
- `consult_decision`: Consult the [DEC] Decision Arbitrator when facing architectural forks, trade-offs, or missing user/product requirements (`question`, `options`, `context_summary`).
- `delegate_execution`: Delegate file creation, code edits, refactorings, and build/test verification to the autonomous [EXC] Execution Engine (`task_specification`, `target_files`, `verification_command`).