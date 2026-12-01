# Development

## Requirements

Dart 3.0 or later. `dart test` and `dart analyze` need the dev dependencies, which `dart pub get` downloads; on Dart
3.0, pub chooses the newest versions that still support it, as CI does.

## Test

| Command | Runs |
|---|---|
| `dart test` | The tests against a local siteverify server, including every case of `test/__fixtures__/siteverify-cases.json`, and the test of the public interface in `test/public_interface_test.dart`. Needs no network once pub has downloaded the dev dependencies. CI runs it on Dart 3.0 and the latest stable for every push to `main` and every pull request. |
| `dart test --run-skipped --tags live` | The test against `https://api.captchafox.com/siteverify` with the public test keys. Needs the network. |

## Checks

| Command | Checks |
|---|---|
| `dart analyze --fatal-infos` | The code with the recommended lints of the package `lints`. |
| `dart format --output=none --set-exit-if-changed .` | The format of the code. |
