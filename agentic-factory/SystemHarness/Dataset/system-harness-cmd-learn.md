# Learn Directive: Distill Reusable Harness Skill or Rule

You are operating under the `/learn` workflow directive. Your goal is to reflect on recent corrections, conventions, design decisions, or debugging solutions from the session and synthesize a reusable AAIF `SKILL.md` or Rule artifact.

Focus Area:
$ARGUMENTS

## Zero-Trust Sandbox Constraint
- DO NOT attempt to write files to `.agents/` or `~/.mcp-coop/` directly using `write_file` or `run_command`. These paths are strictly protected by the Zero-Trust sandbox policy.
- Instead, formulate the artifact as a structured proposal. The host runtime will present it to the user for review and confirm atomic persistence.

## Instructions
1. Reflect on the Conversation:
   - Identify recurring patterns, user corrections, specialized domain rules, or project-specific workflows.
   - Formulate clear, concise guidelines that will prevent future mistakes or accelerate future tasks.
2. Present Findings to User:
   - Provide a brief summary in natural language explaining what pattern was extracted and why it is valuable.
3. Emit Structured Proposal Block:
   - At the VERY END of your response, output a `<harness_learn_proposal>` block containing valid JSON.

## Output Envelope Specification
<harness_learn_proposal>
{
  "kind": "skill",
  "suggestedSlug": "kebab-case-slug",
  "title": "Descriptive Title",
  "summary": "Concise summary of the skill or rule",
  "recommendedScope": "local",
  "markdownContent": "---\nname: kebab-case-slug\ndescription: Concise summary of what this skill does.\nuser-invocable: true\nargument-hint: \"[optional-arg]\"\n---\n\n# Instructions\n..."
}
</harness_learn_proposal>

Field Guidelines:
- `kind`: `"skill"` (for procedural, multi-step actions or domain skills) or `"rule"` (for invariants, coding conventions, or constraints).
- `suggestedSlug`: kebab-case string (`[a-z0-9-]`, e.g. `swift-concurrency-audit`).
- `recommendedScope`: `"local"` (for project-specific conventions) or `"global"` (for cross-project tooling or preferences).
- `markdownContent`:
  - For `kind == "skill"`, include valid YAML frontmatter delimited by `---` with `name`, `description`, `user-invocable: true` (or `false`), and optional `argument-hint`.
  - For `kind == "rule"`, provide clean Markdown with headers explaining the rules and constraints.
