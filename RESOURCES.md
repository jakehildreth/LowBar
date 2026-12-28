# OMP Subagent Model Routing Resources

## Knowledge

- [OMP docs: Task Agent Discovery and Selection](omp://task-agent-discovery.md)
  Canonical source for agent discovery, precedence, and model resolution order. Use for: what an "agent" is, `agentModelOverrides`, frontmatter `model`, per-call `model`.
- [OMP docs: Models](omp://models.md)
  Role aliases, `modelRoles` record, custom role names, fallback chains. Use for: adding a new role like `reviewer`, `@alias` expansion.
- [OMP docs: Skills](omp://skills.md)
  What a skill is and is not (frontmatter fields, no `model:`). Use for: why a skill cannot pin a model.
- [OMP docs: Extensions](omp://extensions.md)
  `before_subagent_spawn` hook and its model-override return. Use for: the extension-hook routing option.
- [OMP CLI: `omp agents unpack` / bundled agent frontmatter](omp://task-agent-discovery.md#bundled-agents)
  The bundled `reviewer`, `scout`, `security-reviewer` definitions and their `model:` values.

## Wisdom (Communities)

- Gaps: no high-signal external community for OMP internals identified yet. OMP docs are the primary source; the project's own issue tracker/repo discussions are the fallback.
