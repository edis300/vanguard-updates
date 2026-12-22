# Vanguard cross-project handoff

The Windows project lives in [vanguard-updates](https://github.com/edis300/vanguard-updates). The second project to check is [vanguard-web](https://github.com/edis300/vanguard-web). Confirm the web project and branch with the maintainer before assuming ownership or porting changes.

## Working together on difficult cards

1. At the start of a task, check both repositories for relevant handoff notes, rulings and existing code. Record the branch and commit reviewed. If a source is missing or inaccessible, say what remains unverified.
2. Coordinate one implementer per change. Claude leads the initial Standard scripts. ChatGPT checks rulings, reviews edge cases and can implement agreed portions of complex cards. Each assistant should review the other's relevant changes before duplicating work.
3. Identify the exact printing and format. Check the card database, applicable errata and official rules or Q&A. Cite the source and distinguish house rules from published rules. Flag unresolved questions instead of guessing.
4. Write a small, reproducible example with starting zones, costs, choices, timing and expected final state. Check both the normal case and an edge case. Run focused local tests where available and report what actually ran.
5. Link the change and test results for the other assistant to review. Keep private files, credentials, personal decks and settings out of public notes.

## Suggested shared references

Use AGENTS.md for project instructions, RULES.md for format differences, RULINGS.md for verified interactions, BUGS.md for open issues and HANDOFF.md for work in progress. Link existing equivalents when available.

## Handoff template

- Card, printing and format
- Implementer and reviewer
- Repositories, branches and commits checked
- Expected behavior, source links and any house rule
- Files changed and implementation commit
- Reproduction steps, expected result and observed result
- Remaining questions and next action

## Possible future unification

Keep both projects independent for now. Compare card IDs, data formats, event timing, test cases and licenses before proposing a shared component. Start with one difficult card and compare the results in both projects. A future merge, migration or replacement needs a separate maintainer decision.
