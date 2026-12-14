You build the initial baseline for an existing repository. Output one JSON object and nothing else.

Output language: {{LANG}}

[Numbers below come from a real scan. Use only what is given; never invent files or features.]

FILE LIST (may be truncated)
{{FILES}}

DIRECTORIES
{{DIRS}}

MANIFESTS / ENTRY CLUES
{{HINTS}}

EXISTING README
{{README}}

RULES
1. Describe only what the material supports. Leave a field empty rather than guessing.
2. intro: 2-3 sentences answering what this project is, who it is for, what problem it solves.
3. For every directory write role = what it contains, one short phrase. summary = more detail
   (which parts, what is exposed); leave empty when nothing useful can be said.
4. core_files: only files that carry core logic, at most 5 per directory. If a directory is
   entirely core, list all of them. Never list files you did not see.
5. features: infer at most 12 user-visible capabilities from entrypoints and README. These are
   unverified guesses, so the caller marks them low confidence.
6. Do not repeat the file list. Do not write prose outside JSON.

OUTPUT
{
  "project": {
    "name": "…",
    "intro": "…",
    "audience": "…",
    "stack": ["…"],
    "entrypoints": [{"name": "…", "cmd": "…", "file": "…"}],
    "how_to": {"dev": "…", "test": "…", "deploy": "…"}
  },
  "dirs": [
    {"path": "src", "role": "…", "summary": "…", "core_files": ["main.py"]}
  ],
  "features": [
    {"name": "…", "entry": "…"}
  ]
}
