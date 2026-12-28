# AGENTS.md

Guidance for AI coding agents working in this repository. `CLAUDE.md` imports this file.

Shutterdrop is one small iOS and iPadOS app. [`docs/design.md`](docs/design.md) says what it
does, how it is built and why; read it first, and correct it in the PR that changes what it
describes.

## How work runs

- **No approvals are needed.** The agent designs, builds, has the work reviewed, merges and
  reports. The owner tests the result on real devices.
- **Work goes through a branch and a PR**, reviewed by a fresh agent before it is merged.
  Nothing is pushed straight to `main`.
- **`./scripts/baseline.sh` passes before a merge.** It runs the tests and writes
  `docs/baselines/test_baseline.txt`, which is committed. `--check` compares with the
  committed one.
- **A PR says what to check by hand**: only what its diff could break, and why, on an iPhone
  and an iPad.
- **Commits add files by name**, and a PR leaves no compiler warnings.

## This repository is public

- Never commit signing keys, certificates, provisioning profiles, `.env` files or personal
  Xcode state. `.gitignore` covers them; don't force one in. The bundle ID and the team ID
  are identifiers, not secrets, and are committed.
- Commits here use the owner's GitHub no-reply address, set in this clone's git config. Set
  it again in a new clone. A merge made on GitHub ignores that setting, and carries the
  account's own address unless the account keeps its addresses private. Merge with
  `gh pr merge --merge --author-email` and the no-reply one: GitHub refuses rather than use
  the other.
- Test images are made in code. A real photo is not added without asking.

## Logging

The app logs through `os.Logger`, never `print`: a `print` does not reach Console.app on a
device, and device checks are read there with no debugger attached.

- **Subsystem** is the bundle ID, supplied by the app's own `Logger(category:)`.
- **Category** is the feature: `camera`, `capture`, `save`, `folders`.
- **Level:** `.error` for failures, `.notice` for the one-per-change lines a device check
  reads, `.debug` for chatter. A line that could repeat every frame is logged only when it
  changes.
- Values are `privacy: .public`, except folder names and paths, which are the user's and
  stay private.

## Code

- **Each significant type has its own file**, indented by two spaces.
- **Comments stand on their own.** A comment says what and why in the code's terms, and
  cites no PR, plan or conversation.
- **Tests are Swift Testing**, in `ShutterdropTests`.
- **App reference types are `@MainActor final`** unless something needs otherwise.
- **`@Observable` state is written only on change.** An equal assignment is skipped, but a
  value changed in place notifies every time: change a copy and assign it back.
- **A view controller or UIKit view gets its state at init**, not through an implicitly
  unwrapped property set later.
- **One view's own rule is a `nonisolated static` function on that view**, so a test calls it
  directly. A caseless enum is only for unrelated pure functions with several callers.
- **Two copies stay; a third folds them** into one shared piece, unless the two must agree,
  which share one value from the start.
- **Colours live in the asset catalog**, used through Xcode's generated symbols, never as
  literals. White or black at an opacity may be written in code.
- **One copy of a layout.** `ViewThatFits` lays out every alternative and VoiceOver finds
  them all, so measure (`onGeometryChange`) and draw one.
- **User-facing words are whole phrases**, through `String(localized:comment:)`, never joined
  from fragments. A count's plural is the system's (`^[\(n) photo](inflect: true)`), never a
  test on the count in code.
