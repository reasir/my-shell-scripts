# AGENTS

## Functions (including inside scripts and shared modules)

Don't use a function's return status as output.
Output text that will be validated.
Use return status only as an indication of a successful run.

Validate output with the regular expressions.

## Shared Modules

Prior exiting function with non-zero return status,
write a message with `_echo-warning()`, or `_echo-error()`

## Style

Don't use emojis in text input prompts, description, comments, etc.

## Output and refactoring

- Keep terminal output compact and avoid repeating the same information.
- Align related values across lines and separate per-item output blocks.
- Use shared color variables; respect `--no-color` and `NO_COLOR`.
- Render control characters visibly and highlight problematic characters distinctly.
- Prefer simplifying or removing code over layering on checks.
- Avoid subprocesses in hot loops, especially per-file command substitution.

## Agent behaviour

When agent thinks that their job is finished,
it should consider committing the changes and
merging the current branch with `main`,
but first - ask user's permission.

Never add `Co-authored-by: Copilot` trailers to git commit messages.