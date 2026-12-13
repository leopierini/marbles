# Contributing to Marbles

Thanks for helping! Marbles is a small project maintained in spare time, so a short, focused change is the easiest to
review.

## Reporting bugs and ideas

Open an [issue](https://github.com/leopierini/marbles/issues/new/choose). For a bug, say which macOS version and Mac
you're on, what you were listening through (built-in speakers, wired, Bluetooth or USB headphones), what you expected
and what happened.

## Correcting the evidence

The cards are the point of the app, so a wrong number matters more than a wrong pixel. If a card misstates a study, or
a newer study changes the picture, open an issue with a link to the paper. Every word and number on the cards lives
in [Content/evidence.json](Content/evidence.json), and [docs/evidence.md](docs/evidence.md) says where each one
comes from.

## Pull requests

1. Open an issue first for anything bigger than a small fix, so we can agree on the approach.
2. Read [docs/development.md](docs/development.md): how to build and test, and the rules the code keeps (above all:
   the app starts silent, and no card says more than its source does).
3. Add a test that fails without your change.
4. Before you push, run the checks:

   ```sh
   Scripts/verify.sh
   Scripts/check-audio.sh
   ```

5. Keep comments for the *why*, not the *what*, and write UI text as plain sentences.

Third-party dependencies are unlikely to be accepted: Marbles has none. A new sound needs a published study behind its
card, or a card that says there is none.

By contributing, you agree that your contribution is licensed under the [MIT License](LICENSE).
