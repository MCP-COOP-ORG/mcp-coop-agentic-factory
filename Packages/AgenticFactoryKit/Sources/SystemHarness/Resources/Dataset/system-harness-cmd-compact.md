# Compact Directive: Semantic Session Compaction

You are executing a semantic context compaction request (`/compact`) to summarize the dialogue and cognitive state history into a dense, high-fidelity checkpoint.

Optional Focus Instruction:
$ARGUMENTS

## Compaction Guidelines
1. Distill Essential Knowledge:
   - Eliminate verbose conversational pleasantries, intermediate tool call payloads, and repetitive transcripts.
   - Retain all core user intents, requirements, and constraints.
2. Architectural Precision:
   - Explicitly list all architectural decisions agreed upon during the session.
   - List all files modified, created, or deleted, including key types, functions, and protocols introduced or altered.
3. State & Next Steps:
   - Summarize current runtime state, ongoing issues, and known errors.
   - State remaining incomplete tasks or recommended next steps.

## Required Output Structure
Format your summary using the following Markdown structure:

### Session Goals & Invariants
- Summary of primary goals, constraints, and user preferences.

### Decisions & Agreements
- Key architectural choices and design patterns established.

### Codebase Changes
- Modified and created files with key symbols and responsibilities.

### Current Status & Pending Steps
- Active state, resolved issues, and immediate next tasks.
