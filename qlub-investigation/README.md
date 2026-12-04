# qlub-investigation

Qlub investigation pack for incidents that start in Slack. The
`slack-investigation` formula accepts a Slack thread link or conversation
content, searches prior knowledge and private memory, and investigates fresh
evidence before it reports a conclusion.

All user-facing text follows ASD-STE100. The formula asks clear questions and
waits for answers when missing information blocks the investigation.

## Formula

`slack-investigation` uses this workflow:

1. Read the Slack thread or supplied content and extract the problem,
   timestamps, services, errors, documents, Jira tickets, Jaeger references,
   and repository references.
2. Search shared knowledge and private memory for similar incidents. Use prior
   diagnoses and fixes as leads, not as proof of the current cause.
3. Restate the problem and check understanding. Ask specific questions and
   wait for the user's answers when required.
4. Investigate Jaeger traces, shared documents, related Jira tickets, and code
   repositories when needed. Distinguish fresh evidence from prior knowledge
   and inference.
5. Return an ASD-STE100 report with cited evidence, the confirmed or
   unconfirmed cause, remaining gaps, and recommended next actions.

The formula is read-only. It does not post to Slack, update Jira, modify
repositories, or change production systems.

## Input

- `target` (required): Slack thread URL or conversation content.
- `context` (optional): Additional intent, environment, service, or time-window
  information.

## External capabilities

The pack contains formulas only. The deployment supplies these capabilities:

| Capability | Used for |
| --- | --- |
| Slack connector or bound Slack reader | Read a thread from a link |
| Knowledge centers and private memory | Find prior incidents, runbooks, and fixes |
| Jaeger connector or `jaeger-tracing` skill | Fetch and search traces |
| Document connectors | Read documents shared in Slack |
| Jira connector | Read related tickets and comments |
| GitHub connector or repository access | Read expected behavior, tests, configuration, and history |

The formula records an exact evidence gap when a required capability or access
is missing. It does not invent evidence or a root cause.

## Build and verify

```sh
make -C packs verify PACK=qlub-investigation
make -C packs build PACK=qlub-investigation
```
