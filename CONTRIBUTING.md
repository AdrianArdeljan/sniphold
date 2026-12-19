# Contributing to SnipHold

Start with the [build instructions](README.md#build-and-open). You can try the editor with **Try Sample** without granting screen capture permission.

## Report a bug

Use the [bug report template](.github/ISSUE_TEMPLATE/bug_report.md). Include only synthetic examples, such as the built-in lighthouse scene. Keep real screenshots, work data, personal details and full logs out of public issues.

If a crop or black cover exposes hidden pixels, or you find another privacy problem, follow [the private reporting instructions](SECURITY.md).

## Propose a change

1. Open an issue first for changes to shortcuts or capture behavior. For a small fix, a focused pull request is enough.
2. Work on a branch. Add a regression test in `Tests/SnipHoldTests` when behavior changes. Use generated images and a private pasteboard.
3. Use full Xcode for the test suite. Run `swift test` and `bash Scripts/build.sh`. Open `dist/SnipHold.app` after quitting any running copy.
4. Try the affected workflow. For example, draw an arrow on **Try Sample**, press **F**, then zoom and dismiss the pin. For export changes, check that PNG, JPEG and copy preserve the crop and black covers.
5. Describe what changed, your macOS version, what you tested and any gaps. Leave build products and local settings out of the pull request.

Contributions are welcome under the [MIT license](LICENSE).
