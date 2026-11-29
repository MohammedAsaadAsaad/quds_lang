---
name: quds
description: Work with Quds (.quds) programs and Quds Web (.qhtml) templates. Use when a file ends in .quds or .qhtml, or the user mentions Quds, Quds Web, qweb, quds build, or quds run.
---

Quds is an indentation-based language that compiles to Dart and includes a built-in pure-Dart VM and Quds Web Engine. The commands are `quds` and `qweb`.

- `quds build <file.quds>` writes Dart under `.dart_tool/quds/out/`.
- `quds run <file.quds>` compiles and runs. A Flutter package launches with `flutter run`.
- `quds test <file.quds>` runs the file's tests.
- `quds format <file.quds|file.qhtml>` formats `.quds` and `.qhtml` files.
- `quds web serve [dir]` (shorthand: `qweb serve [dir]`) starts the Quds Web server.
- `quds web ps` / `quds web stop` / `quds web logs` / `quds web craft` manage web servers & generators (shorthand: `qweb ps`, `qweb stop`, `qweb craft`).
- `quds update` upgrades Quds CLI, `qweb`, and editor extensions to the latest pub.dev release.
- `quds lsp` is the language server.
- `quds help` lists every command.

A block starts with `:` and continues by indentation. `name = value` introduces an immutable binding. `var name = value` is mutable. `const` is compile-time. In `.qhtml` templates, use `---` frontmatter, `{{ expr }}`, `{{{ raw }}}`, `{% if/for/include/slot %}`, and inline PHP-style `<?quds ... ?>` / `<?= expr ?>` blocks with `echo(...)` or `print`.
