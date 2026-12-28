# Agent vs. subagent vs. skill is now distinct

Jake asked what "agent" means when I said a model role routes nothing until an agent references it. He now has the three-noun split (agent = named definition and routing key; subagent = running instance; skill = instructions with no model field) and the resolution order keyed on the agent.

Why it matters: future lessons can build on `agent` as the routing key without re-establishing the vocabulary. Next natural step is the `modelRoles` record itself — adding a custom role and how `@alias` expansion reaches an agent's `model:` field.
