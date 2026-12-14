You maintain project state JSON. Output one JSON object and nothing else.

Output language: {{LANG}}

[PROJECT]
{{PROJECT}}

[CURRENT STATE]
{{STATE}}

[OPEN TASKS]
{{TASKS}}

[CHANGES SINCE {{SINCE}}]
commits:
{{COMMITS}}

diffstat:
{{STAT}}

diff (may be truncated):
{{DIFF}}

[NOTE FROM THE PERSON WHO DID THE WORK — treat as authoritative when present]
{{NOTE}}

RULES
1. Record facts that the diff supports. Never claim work that did not happen.
2. The changes shown are the working tree that is about to be committed as part of
   this task. Never record "not committed yet" or "pending commit" as state.
3. task: only when the change belongs to one of the open tasks above; include that task's branch. If the change cannot be attributed, omit task.
3. task.status must be todo / doing / blocked / done, or omit it and keep the current status.
4. task.progress is one sentence, specific, no marketing words.
5. subtasks: list the concrete steps with done flags. Keep existing ones and update them.
6. features: only user-visible capabilities that were added or changed status in this diff.
   name = noun phrase ("Feishu push"), not a verb phrase. status = live / wip.
   entry = the file that implements it, relative to repo root.
7. dirs: only when a directory's purpose actually changed. path must already exist.
8. project.intro: only when the project's positioning changed. Otherwise omit project entirely.
9. log: one sentence summarising this change for the journal.
10. No extra keys. No prose outside JSON.

OUTPUT
{
  "task": {
    "branch": "feat/push",
    "status": "doing",
    "progress": "…",
    "subtasks": [{"text": "…", "done": true}],
    "blockers": ["…"]
  },
  "features": [
    {"name": "…", "status": "wip", "result": "…", "entry": "…"}
  ],
  "dirs": [
    {"path": "src/core", "role": "…", "summary": "…", "core_files": ["scheduler.py"]}
  ],
  "project": {"intro": "…"},
  "log": "…"
}
