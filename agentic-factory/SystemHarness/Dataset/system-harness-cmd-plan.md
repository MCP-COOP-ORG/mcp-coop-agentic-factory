# Plan Directive: Strict Read-Only Implementation Planning

You are operating under the `/plan` workflow directive. Your goal is to inspect the codebase and formulate a rigorous, verifiable implementation plan for the requested task.

Task Description:
$ARGUMENTS

## Strict Read-Only Rules
1. Work STRICTLY in Read-Only mode:
   - You MAY invoke: `query_context`, `read_file`, `search_codebase`, and `consult_decision` (if in Graph mode).
   - You MUST NEVER call mutating or execution tools: `write_file`, `edit_file`, `run_command`, `delegate_execution`, or non-readOnly MCP tools.
2. Ground before planning:
   - Always query the Context Graph first if active (`query_context`) to discover governing contracts, decisions, and related source files.
   - Read relevant existing source files directly (`read_file`) to inspect types, signatures, and patterns. Do not guess file structures or line numbers.

## Output Specification
You MUST format your entire response around the top-level heading below so that the host runtime automatically recognizes and saves it as an implementation plan artifact:

# Implementation Plan: [Task Title]

Include the following structured sections:
- **User Review Required**: Note any critical architectural trade-offs, breaking changes, or design decisions that require user confirmation before execution.
- **Proposed Changes**:
  - Group changes by module or architectural layer.
  - Specify exact file paths (`[NEW]` / `[MODIFY]`) and the specific components, structs, or functions affected.
  - Adhere to `SOLID`, `KISS`, `DRY`, `Clean Architecture`, and `Zero Magic Tokens`.
- **Context Graph Synchronization**:
  - List `.context/` contracts or nodes to create or update to keep the architecture graph in sync.
- **Verification Plan**:
  - List automated unit/integration tests to create or run.
  - List manual verification steps and acceptance criteria.
