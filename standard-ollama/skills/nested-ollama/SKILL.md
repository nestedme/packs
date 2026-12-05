---
name: nested-ollama
description: >-
  Call the local Ollama server started by the standard-ollama pack. Use for
  light on-box inference, classification, summarization, or extraction.
---

# Local Ollama

This pack installs Ollama and starts it on loopback at every agent boot.

- **Base URL:** `http://127.0.0.1:11434` (override with `OLLAMA_HOST`, which is `host:port`)
- **Default model:** `smollm2:135m` (override with `OLLAMA_MODEL`; empty skips the pull)
- **First pull:** the boot service pulls the model in the background. Check `/api/tags` (or `ollama list`) before the first call. While the pull runs, the model is missing; the log is `ollama-pull.log` next to the model store.
- **Model store:** `/nested/ollama/models` when `/nested` is writable, otherwise `~/.nested/ollama/models`

Talk to the Ollama HTTP API on that base URL (`/api/generate`, `/api/chat`, `/api/tags`). Do not assume a cloud LLM credential exists for the same job.

Use Ollama when the step is simple generation, classification, summarization, or extraction and should stay on-box. When the work needs Nested tools, knowledge writes, or a peer agent, use nested-mcp A2A instead of embedding that work in a local model call.

If `ollama` is not on PATH or the base URL does not answer, say the local model server is unavailable. Do not invent another endpoint.
