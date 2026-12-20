# Contributing to KikAis

Thanks for considering a contribution!

## Quick Start

```bash
flutter pub get                          # also triggers gen-l10n
flutter gen-l10n                         # after any ARB edit; must leave lib/l10n/untranslated.json == {}
flutter analyze                          # must report 0 issues (strict lints enabled)
flutter test                             # all tests must pass
pwsh scripts/check.ps1                   # single-command gate: format + analyze + test
```

CI pins Flutter `3.41.9` on the stable channel. See `AGENTS.md` for the full
project spec, architecture and gotchas.

## Workflow

1. Fork and create a feature branch from `main` (`feat/*`, `fix/*`, `docs/*`, `ci/*`).
2. Make focused commits using Conventional Commits (`feat(scope):`, `fix(scope):`, `docs:`, `ci:` …).
3. Run `pwsh scripts/check.ps1` locally; CI enforces the same format, analyze and test checks.
4. If you touched translations (`lib/l10n/*.arb`), update all 10 locales, run `flutter gen-l10n` and verify `lib/l10n/untranslated.json == {}`.
5. If you change the UI or any user-visible flow, check whether the guided onboarding tour (`lib/onboarding/`) still matches.
6. Open a pull request against `main` using the PR template.

## Code Style

- `dart format .` (the project uses trailing commas, ~80 columns).
- `const` constructors where possible. Widgets are classes, not functions returning `Widget`.
- `provider` for state management — `context.select`/`watch` in `build`, `context.read` in callbacks.
- `debugPrint` for logging, not `print` (enforced by the `avoid_print` lint).
- Comments explain *why*, not *what*.

## Windows Gotchas

- **Never use stock `Tooltip` with `ListView`** — use `HoverTooltip` (`lib/widgets.dart`) to avoid a Flutter engine crash (flutter/flutter#182444).
- **Never use `InkSparkle`** — `lib/themes.dart` forces `InkRipple.splashFactory` to avoid shader stalls.
- Use granular `AppSettings.save*()` methods, not blanket `save()` (avoids UI stalls on Windows).

## Internationalization

- `l10n.yaml` drives `flutter gen-l10n` → `lib/l10n/generated/` (never edit generated files).
- 10 locales: `en fr es de pt it nl zh ja ru`. See `docs/i18n.md` for the full guide.
- Keep `{placeholder}` names identical across all ARB files.
- Do not translate acronyms, units, proper nouns or basemap attributions (list in `docs/i18n.md`).

## Reporting Issues

Open an [issue](https://github.com/KikiManjaro/KikAis/issues) with steps to reproduce, expected vs actual behavior, and your OS/Flutter version. For security vulnerabilities, follow [SECURITY.md](SECURITY.md) instead of opening a public issue.

## License

By contributing, you agree that your contributions will be licensed under the same [custom source-available license](LICENSE) as the project.
