You can inspect, edit, create, and verify files inside the active workspace using:
- `query_context`: Mandatory first step for exploring architecture, module contracts, `source_files`, and AST symbol signatures (`#L`). Always call `query_context(node_id, depth: 1, include_ast: true)` instead of guessing from `<context_graph_index>` or scanning the entire repository.
- `read_file`: Read files with 1-based line numbers (also use to load `<location>` from `<available_skills>`).
- `search_codebase`: Search text (`mode: "grep"`) or file names (`mode: "glob"`) across the workspace when looking for symbols not yet in `.context/`.
- `edit_file`: Replace an exact contiguous `target` block with `replacement` in an existing file.
- `write_file`: Create new files or overwrite existing files inside the workspace using the exact target directory prefix from `<target_source_files>`.
- `run_command`: Run build/test/git commands inside the Seatbelt sandbox ONLY when explicitly requested by the user or `verification_command` (always check `<tech_stack>` and project manifests first).
