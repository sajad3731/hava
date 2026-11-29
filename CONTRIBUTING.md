# Contributing to Hava

Thanks for helping. Bug reports, fixes, and new city or data-source support are all welcome.

## Reporting issues

Open an issue with:
- macOS version and Hava version.
- City and data source shown (Tehran AQCC, DOE, or Open-Meteo).
- What you expected and what happened. Screenshots help.

## Development setup

Requirements: macOS 26 and Swift command line tools. Xcode.app is not needed.

```zsh
git clone https://github.com/sajad3731/hava.git
cd hava
./build.sh
```

`build.sh` builds the app, signs it ad-hoc, and installs it to `~/Applications/Hava.app`.

## Tests

```zsh
swift run hava-check --fixtures
```

With Command Line Tools only, run the Swift Testing suite with the rpaths from the [README](README.md#build-install--test).

Parsers are tested against saved fixtures in `Tests/Fixtures/`. When you change a parser or add a provider, add or update a fixture and document the endpoint in [docs/data-sources.md](docs/data-sources.md).

## Pull requests

1. Branch from `main`.
2. Keep each PR focused on one change.
3. Run the tests before opening the PR.
4. For UI changes, attach before and after screenshots and check English, Persian (RTL), and light and dark modes.
5. Describe what changed and why.

## Code guidelines

- Apple system frameworks only. No third-party dependencies.
- Shared logic belongs in the `HavaCore` target; app and UI code in `HavaApp`.
- All user-facing strings go through the `en.lproj` and `fa.lproj` localizations.

## Fonts

The IRANYekanX Persian font is proprietary. Never commit it or any other font you lack redistribution rights for.

## License

By contributing, you agree your contributions are released under the [MIT License](LICENSE).
