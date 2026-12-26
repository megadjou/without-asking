# Without Asking

**Your Mac didn't tell this app anything. It looked.**

![The app window: "You're back. You were gone 4 minutes." Below it, a live map of open windows, a live trace of the motion sensor, and a list of facts about the user.](docs/window.png)

*The person in this picture is made up. Open the app and it will be you.*

Without Asking is a Mac app with no permissions. No prompt, no green dot, no orange dot. It shows you, live, what any app you download can see about you:

- your name, and your Mac's serial number
- which app you're in, and where all your windows are
- how many keys you've pressed since you logged in (not which ones)
- when you leave your desk, and how long you were gone
- when you're in a call, and which app is using the microphone
- the shaking of your keyboard as you type, and how far your lid is open
- which private files it could open, like your Terminal history and SSH keys folder

Each line has a **Why** button that says why it's open and what you can do about it.

## Try it

You need a Mac with macOS 13 or later and Apple's free Command Line Tools (`xcode-select --install`).

```sh
git clone https://github.com/megadjou/without-asking
cd without-asking
./build.sh
open "build/Without Asking.app"
```

Then tick **Stay on top** and go back to what you were doing.

## Can I trust it?

It's a fair question for this app in particular.

- It has no network code. It can't send anything anywhere.
- It saves nothing, unless you press **Save a picture**. That picture has counts only: no names, apps or files.
- It never opens a private file. It asks macOS "could I read this?" and stops there.
- It never reads what you copied, only that you copied something.

`./test/test.sh` checks these against the app you built. The source is five short files.

## What it can't see

Being fair to Apple: without permission, an app can't see your screen, hear you, know which keys you press, read window titles, or open your Documents, Desktop and Downloads folders. Apps from the Mac App Store run in a sandbox and see less than this list.

## Tested on

| Mac | macOS | Works |
|---|---|---|
| MacBook Pro, M3 Pro | 26.2 | 12 of 12 |

Have a different Mac? Run this and [open an issue](https://github.com/megadjou/without-asking/issues) with the result. It says yes or no for each item, plus your Mac model and macOS version. Nothing personal.

```sh
"build/Without Asking.app/Contents/MacOS/WithoutAsking" --report
```

Run it from Terminal and it borrows Terminal's permissions, so that line may not be empty.

## Thanks

The motion sensor was opened up by others first: [olvvier/apple-silicon-accelerometer](https://github.com/olvvier/apple-silicon-accelerometer) and [ds-kimi/keytremor](https://github.com/ds-kimi/keytremor), which shows how much typing it gives away.

MIT licence.
