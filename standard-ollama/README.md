# standard-ollama

Optional local LLM for a Nested agent. Attach this pack when a deployment
should run Ollama; the agent image does not start it.

On each boot the agent:

1. Runs `setup/install-ollama.sh` once (skipped after a successful install):
   Ollama v0.40.21 from the GitHub release, verified against a pinned
   SHA-256. `OLLAMA_INSTALL_VERSION` selects another release; it is checked
   against that release's `sha256sum.txt`.
2. Runs `services/start.sh` every boot: `ollama serve` on `127.0.0.1:11434`,
   then pulls `smollm2:135m` in the background if it is missing. The pull
   does not hold up boot; its log is `ollama-pull.log` in the Ollama data
   directory. A set but empty `OLLAMA_MODEL` skips the pull.

A service that fails to become ready does not stop the agent. Bind
`OLLAMA_HOST` or `OLLAMA_MODEL` as deployment env when the defaults are wrong.

Skill: `nested-ollama`.
