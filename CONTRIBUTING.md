# Contributing

## Report a bug or suggest an idea

Open an [issue](https://github.com/ericxu1070/workout-tracker/issues/new/choose). Issues are public, so leave out your log file: it holds your weight, meals and training.

## Send a change

For anything bigger than a small fix, open an issue first, so we agree on the change before you build it.

1. Fork the repo and set up Flutter as in [Build](README.md#build).
2. Read [AGENTS.md](AGENTS.md). It lists which file to change for each task, and the rules for saved logs, colors and text. It applies to people too.
3. Make one change per pull request. Add a test for a bug fix or new logic.
4. Run the checks:

   ```bash
   tools/check.sh test/engine
   ```

   Replace `test/engine` with the test folders for the code you changed. With no folder it runs every test, which takes minutes.
5. Open the pull request. If a screen changes, add a screenshot from before and one from after.

CI runs every test and builds the app for Android and, when `flutter/` changes, for iOS.

The project uses the [MIT license](LICENSE), and your contribution is released under it too. If you add code, a model or data from somewhere else, add its source and license to [NOTICE](NOTICE).
