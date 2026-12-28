# Mission: OMP Subagent Model Routing

## Why
Jake runs multi-agent workflows (code review, orchestration, implementation) on Oh My Pi (OMP) and wants to control which model each kind of subagent runs on — pinning a dedicated reviewer model that applies by default, cannot be overridden by a skill, yet can still be overridden by Jake himself with a `^model` tag. Getting this wrong means reviews silently run on the wrong (slow, expensive, or wrong-family) model.

## Success looks like
- Jake can predict, without running a session, which model a given subagent spawn will use.
- Jake can add a new model role (e.g. `reviewer`) and route a specific agent to it from config alone.
- Jake can explain why a skill cannot override an `agentModelOverrides` entry, and why a `^model` tag still can.
- Jake can read `task.agentModelOverrides`, agent frontmatter, and `modelRoles` and say which one wins.

## Constraints
- Prefers terse, evidence-first explanations grounded in OMP docs, not parametric guesses.
- Uses `foundry/FW-*` models (Kimi K3.1 Pro, DeepSeek V4.1 Flash) as the working provider.
- Learn by understanding the resolution order and the settings surface, not by memorising.

## Out of scope
- Authoring OMP extensions/hooks (mentioned as an option; not a learning goal now).
- Provider auth, cost accounting internals, model catalog discovery.
