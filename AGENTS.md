# For coding agents

An agent working on PrestoCV follows the same rules as a person. This file says where they are; read them before a change.

- **How to build, test, commit and open a pull request:** [CONTRIBUTING.md](CONTRIBUTING.md). Files, commits, pull requests and issues name no coding assistant and no model, and commits carry no attribution trailer for them.
- **The architecture:** [docs/architecture/README.md](docs/architecture/README.md), then [rules.md](docs/architecture/rules.md) (R1–R19) and [modules.md](docs/architecture/modules.md) (each target and the imports it may use). New code follows the target architecture, not the legacy code around it. Where another document disagrees with `docs/architecture/`, `docs/architecture/` wins.
- **The decisions:** the ADRs in [docs/architecture/adr/](docs/architecture/adr/README.md). An ADR binds once it is Accepted and merged; a Proposed one guides new code.
- **Where things are:** the table in the [README](README.md#where-things-are).
- **Reviews:** [docs/maintainers/reviews.md](docs/maintainers/reviews.md).
- **The look:** UI work starts from `docs/design/design-system.md`: a screen uses the roles and components of `PrestoCVNext/DesignSystem`, and a look value written in a screen fails `Tools/check-linux.sh`. The document says which parts review still holds.
- **Interface work:** In a page you write no system control: a row, a button, a switch, a menu and a field come from the folder. You write Button only in a bar, a menu, a swipe action or a dialog. Before adding a row, a button or anything that takes a tap, read the chapter "Use a component, never build one in a screen" of `docs/design/design-system.md`. A screen takes such a piece from `PrestoCVNext/DesignSystem`, or adds it there in the same pull request with that screen as its first user.
