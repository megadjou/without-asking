# Without Asking

**Your Mac didn't tell this app anything. It looked.**

[![An orange eye opens. "Hello, Robin. I didn't ask for any permissions. You have 8 apps open. You were just in Notes." Then a live window: "You just switched to Safari", a map of open windows, and "You're back. You were gone 4 minutes."](docs/demo.gif)](https://megadjou.github.io/without-asking/launch.mp4)

**[Watch it with sound](https://megadjou.github.io/without-asking/launch.mp4)** (31 seconds). Robin is made up. Open the app and it will be you.

**[Website](https://megadjou.github.io/without-asking/)**. It notices a few things about you too.

Without Asking is a Mac app with no permissions. No prompt, no green dot, no orange dot. It shows you, live, 45 things any app you download can see about you. A few of them:

- your name, and your Mac's serial number
- which app you're in, and where all your windows are
- how many keys you've pressed since you logged in (not which ones)
- when you leave your desk, and how long you were gone
- when you're in a call, and which app is using the microphone
- the shaking of your keyboard as you type, and how far your lid is open
- which private files it could open, like your Terminal history and SSH keys folder
- every program that's running, and the full command that started each of your own
- which servers your other apps are talking to right now, and which ports are open
- your local network address, your router, and whether a VPN looks on
- four IDs that point to your Mac, three of them permanent

![The app window with a list of facts about Robin, a live map of windows and a trace of the motion sensor](docs/window.png)

![Three sections of the list: your apps and files, your network, and IDs that point to this Mac](docs/list.png)

Each line has a **Why** button that says why it's open and what you can do about it.

## Get it

**[Download Without Asking](https://github.com/megadjou/without-asking/releases/latest/download/Without-Asking.zip)** for macOS 13 or later, Apple chip or Intel.

macOS will block it the first time, because I haven't paid for an Apple developer account and Apple hasn't checked this app. To open it:

1. Unzip it and double-click the app. Close the warning.
2. Go to System Settings, Privacy & Security, scroll down and press **Open Anyway**. The button stays there for about an hour after step 1. macOS may ask for your password.

Prefer not to trust a stranger's download? Good habit. Build it yourself in a minute, with Apple's free Command Line Tools (`xcode-select --install`):

```sh
git clone https://github.com/megadjou/without-asking
cd without-asking
./build.sh
open "build/Without Asking.app"
```

Then go back to what you were doing. Tick **Stay on top** to keep the window in view, or close it: an orange eye stays in your menu bar. Click it to see what the app just noticed.

<img src="docs/menu-bar.png" width="330" alt="The menu bar view: You're back. You were gone 4 minutes. Below it, the last few things the app noticed.">

## Can I trust it?

It's a fair question for this app in particular.

- It has no network code. **Report a problem** opens a form in your browser, and you decide whether to send it.
- It saves nothing, unless you press **Save a picture**. That picture has counts only: no names, apps or files.
- It never opens a private file. It asks macOS "could I read this?" and stops there.
- It counts the commands behind your programs and keeps none of them, because commands can hold passwords.
- It never reads what you copied, only that you copied something.

`./test/test.sh` checks these against the app you built. The source is eight short files.

## What it can't see

Being fair to Apple: without permission, an app can't see your screen, hear you, know which keys you press, read window titles, or open your Documents, Desktop and Downloads folders. Apps from the Mac App Store run in a sandbox and see less than this list.

## Tested on

| Mac | macOS | Works |
|---|---|---|
| MacBook Pro, M3 Pro | 26.2 | 26 of 26 |

## Something wrong, or a different Mac?

Press **Report a problem** in the app, or [open an issue](https://github.com/megadjou/without-asking/issues/new). The button fills the form in with your Mac model, your macOS version and a yes or no for each reading. Nothing personal. Reports from other Macs are useful even when everything works.

## Thanks

The motion sensor was opened up by others first: [olvvier/apple-silicon-accelerometer](https://github.com/olvvier/apple-silicon-accelerometer) and [ds-kimi/keytremor](https://github.com/ds-kimi/keytremor), which shows how much typing it gives away.

MIT licence.
