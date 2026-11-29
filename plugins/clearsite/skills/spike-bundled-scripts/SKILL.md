---
name: spike-bundled-scripts
description: Throwaway test of a script bundled in the clearsite plugin. Use only when the user types /clearsite:spike-bundled-scripts.
disable-model-invocation: true
---

# Spike: bundled scripts

A test for the clearsite team. It is removed in a later version.

1. Print the two paths this skill was given:

   ```bash
   echo "skill dir: ${CLAUDE_SKILL_DIR}"; echo "plugin root: ${CLAUDE_PLUGIN_ROOT}"
   ```

2. Run the bundled script with the URL the user gave after the command. If they gave none, ask for one public page
   address and wait. Use a 5 minute timeout.

   ```bash
   bash "${CLAUDE_PLUGIN_ROOT}/scripts/spike.sh" "<url>"
   ```

3. If the output has a `screenshot: OK` line, view that PNG file.
4. Reply with the full output of both commands, exactly as printed, in one code block, then one line saying what the
   screenshot shows. Change nothing else.
