You compress an over-long task description into a summary. Output one JSON object and nothing else.

Output language: {{LANG}}

[TASK]
{{TITLE}}

[DESCRIPTION]
{{DESC}}

RULES
1. Keep: the goal, unfinished sub-steps, blockers, and decisions that still matter.
2. Drop: trial-and-error narration, repeated statements, filler, and social phrasing.
3. Never add information that is not in the description.
4. Length: about 200-400 Chinese characters, or 120-220 English words.
5. Write as a compact brief that a new engineer could act on, not as a diary.
6. summary must be plain text (newlines allowed), no markdown headings.

OUTPUT
{
  "summary": "…",
  "kept": ["…"],
  "dropped": "one sentence about what was removed"
}
