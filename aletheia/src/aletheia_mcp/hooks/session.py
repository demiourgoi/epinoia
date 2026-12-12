"""The `session_start` context hook (`aletheia hook-context`).

`system_message` from the notifier is user-facing only; anything the
*model* must know goes through `hook_specific_output.additional_context`
(D4). This hook injects one static line once per session, so the agent
knows its edits are tracked and that failed edits are cleaned up
automatically — without depending on the model reading any docs.

No HTTP call: the line is static, and a session must not pay a server
round trip before its first edit.
"""

from __future__ import annotations

import json

CONTEXT = (
    "Aletheia change review is active in this project: your edits with the "
    "built-in edit and write_file tools are recorded for review automatically "
    "(you do not need to call any tool for it), edits that fail are removed "
    "from the review automatically, and the user reviews your changes at the "
    "URL shown in the conversation once per turn. If a turn ends with review "
    "feedback listing rejected files, those files were rolled back on disk: "
    "read them again before re-editing."
)


def main() -> int:
    print(json.dumps({"hook_specific_output": {"additional_context": CONTEXT}}))
    return 0


if __name__ == "__main__":  # pragma: no cover
    raise SystemExit(main())
