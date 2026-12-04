---
name: nested-n8n-ai
description: >-
  Choose AI for n8n workflows: local Ollama versus Nested agent tasks (this
  agent or Discovery peers via nested-mcp A2A).
---

# n8n AI routing

When you create or edit an **n8n** workflow that needs model or agent intelligence, pick one of these paths.

## Path 1 — Local Ollama

Use when:

- The step is simple generation, classification, summarization, or extraction.
- Latency and cost should stay on-box.
- No Nested tools, knowledge writes, or peer agents are required.

Wire the workflow to **Ollama** at `http://127.0.0.1:11434`. That server exists when the `standard-ollama` pack is attached (skill `nested-ollama`). If it is not attached, do not assume Ollama is running.

## Path 2 — Nested agent task

Use when:

- The work needs a full coding or agent turn (tools, workspace, skills).
- Knowledge center read or write via nested-mcp is required.
- A specialized peer should handle the work.

How:

1. Discover peers with **`nested_discovery_discover_agents`** / **`nested_discovery_get_agent`** when targeting another agent.
2. Send work with **`nested_a2a_send_message`** (this deployment’s agent or a peer `agentId`).
3. Follow Nested A2A turn-taking: continue on the same `taskId`, complete with **`nested_a2a_complete_task`**, or cancel with **`nested_a2a_cancel_task`**.
4. For large payloads between agents, prefer **S3** tools (`nested_s3_put` / `nested_s3_get`) over huge inline text.

When an n8n workflow creates a Nested task for related work, prefer the **same `contextId` and `contextTitle`** as the originating topic so history, workspace, and session stay shared. Use a fresh context only when the workflows must not share memory.

Build the n8n side to trigger or wait on that Nested task, not to embed the full agent runtime inside n8n.

## Decision

| Need | Prefer |
|------|--------|
| Cheap local token generation in the workflow | Ollama (`standard-ollama`) |
| Multi-step agent work, tools, knowledge, peers | Nested A2A task |

Do not assume a cloud LLM key exists for n8n AI nodes unless the deployment context says so.
