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