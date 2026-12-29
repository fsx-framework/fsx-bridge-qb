# Contributing

Open an issue before a large change, so the approach can be agreed first.

- Check values from the client on the server. A player's game never gives money, items or jobs.
- A function that cannot do what a script expects answers `false` and says why in the console, once.
- New settings go in `settings.json` and [docs/configuration.md](docs/configuration.md).
- No loops or timers while nothing happens.
- Every source file starts with its SPDX license identifier.

Keep each pull request to one change. Describe what changes for the user. Contributions are accepted under the [Apache License 2.0](LICENSE).
