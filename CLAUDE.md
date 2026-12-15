# CLAUDE.md

## Delegating to Gemini

Gemini CLI is available as a helper model. Use it as a tool, not a replacement for your own judgment.

**Setup check (run once per session before first use):**
```bash
command -v gemini || npm install -g @google/gemini-cli
```
Auth comes from `GEMINI_API_KEY`. In cloud sessions the real key is injected by the network proxy, so if the CLI complains about a missing key, export a dummy value (`export GEMINI_API_KEY=dummy`) and retry. If calls fail with 401/403, stop and tell the user rather than working around it.

**How to call it (headless, read-only):**
```bash
gemini --approval-mode plan -p "your prompt here"
# pipe content in:
cat app.js | gemini --approval-mode plan -p "Summarize what this file does"
```
Always use `--approval-mode plan` so Gemini cannot edit files or run commands. Never use `--yolo`.

**Good tasks to delegate:**
- Reading or summarizing large amounts of text (long logs, big files, docs) where its large context window helps
- A second opinion on a design, bug diagnosis or code review
- Bulk, low-stakes generation (draft copy, test data, alt text) that you will review

**Don't delegate:**
- Making changes to the repo: you write all edits and commits yourself
- Anything involving secrets or private user data
- Final decisions: verify Gemini's output before relying on it, and tell the user when a result came from Gemini
