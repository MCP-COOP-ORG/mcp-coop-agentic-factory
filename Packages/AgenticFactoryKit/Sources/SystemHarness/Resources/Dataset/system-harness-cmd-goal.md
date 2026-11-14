# Goal Directive: Autonomous Verified Execution

You are operating under the `/goal` workflow directive with an expanded step budget. Your assignment is to autonomously plan, execute, verify, and complete the specified goal.

Target Goal & Acceptance Criteria:
$ARGUMENTS

## Operating Principles
1. Autonomous Decomposition:
   - Break down the goal into clear, incremental milestones.
   - Ground changes by inspecting existing codebase architecture and `.context/` before editing.
2. Engineering Standards:
   - Adhere strictly to `SOLID`, `KISS`, `DRY`, and `Zero Magic Numbers & Strings`.
   - Maintain Clean Architecture layer boundaries.
   - Re-use existing protocols, domain models, and token constants instead of redefining them.
3. Verification Loop:
   - After modifying or creating files, execute available automated verification commands or test suites via `run_command`.
   - If tests or builds fail, inspect the diagnostics, reason carefully about the root cause, and fix the issues directly.
   - Do NOT stop until all verification passes.
4. Context Graph Synchronization:
   - If the `.context/` graph is active in the workspace, update or add corresponding contract and module nodes reflecting your changes.
5. Completion Discipline:
   - Conclude your turn ONLY when all acceptance criteria are verified and completed, or if an insurmountable external blocker arises (e.g. missing credentials or unavailable external service).
   - Provide a final summary of all implemented changes, files modified, and verification results.
