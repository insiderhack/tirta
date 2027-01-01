<div align="center">

<img src="docs/icon.png" width="128" alt="Tirta icon">

<h1><picture>
<source media="(prefers-color-scheme: dark)" srcset="docs/brand/wordmark-dark.svg">
<img src="docs/brand/wordmark.svg" width="240" alt="Tirta">
</picture></h1>

**See which apps are filling up your Mac, as water in a tank.**

[![Download beta](https://img.shields.io/github/v/release/insiderhack/tirta?include_prereleases&label=download&color=E76624)](https://github.com/insiderhack/tirta/releases)
[![License: MIT](https://img.shields.io/badge/license-MIT-257DE0)](LICENSE)
![macOS 14+](https://img.shields.io/badge/macOS-14%2B-12202E?logo=apple)
![Swift](https://img.shields.io/badge/SwiftUI%20%2B%20Metal-F47230?logo=swift&logoColor=white)
![No dependencies](https://img.shields.io/badge/dependencies-0-00B894)

[Bahasa Indonesia](README.md) | **English**

<img src="docs/demo.gif" width="700" alt="Tirta demo: water flows into the CPU and memory tanks while Xcode is busy, then on to the panels below and into a whirlpool">

<sub>Images on this page use sample data and show the Indonesian interface. The app is also fully available in English.</sub>

</div>

## Why it is different

Most system monitors give you numbers and leave you to find the cause. Tirta gives you the conclusion in one sentence, such as *"Your Mac is busy, mostly because of Xcode"*, and then shows the evidence.

- 🫧 **Tanks filled with apps.** Each layer of water is one app. Dozens of Safari processes become a single "Safari".
- 🚰 **Pipes from source to drain.** Water leaves the chip, fills the tanks, flows to the related panels, and ends in a whirlpool.
- ⏪ **24-hour replay.** Scrub back to see which app kept your Mac busy last night. The data stays on your Mac.
- 🚩 **Notable moments.** Tirta flags what is worth a look, such as *"Xcode used 62% of the CPU, for 12 minutes"*. Click one to jump there.
- 📅 **This week.** Seven tanks for seven days, as tall as your Mac was busy. The menu bar panel shows a small version.
- 💡 **Suggestions when they matter.** Tirta names an app that never stops working, one that uses far more memory than usual, or one you have not opened for hours that still holds a lot of memory.
- ⏺️ **Record a session.** Record a task, such as a video export, and compare its CPU, temperature and power with other recordings.
- 🪟 **Mini window.** A small water machine that stays above other windows. Choose what it shows: CPU, GPU, memory, network, temperature and power, as a box or a row.
- 🔎 **One app's history.** See the CPU, memory and disk use of one app over 24 hours. Right-click its name and choose **24-hour history**.
- 🛑 **Quit from here.** Click a heavy app and quit it from Tirta. It always asks first.
- 🌐 **Living network and disk.** Water moves with the direction and speed of your data, and the Disk panel names the app using it most.
- 📈 **Rising memory gets noticed.** Tirta tells you when one app's memory keeps climbing for hours, or when macOS is busy moving memory to disk.
- ⚡ **Understands Apple Silicon.** Background work on efficiency cores is not called "busy"; the fast cores are what count.
- ☕ **What keeps your Mac awake.** Apps that stop your Mac from sleeping are named.
- 🔔 **Few notifications.** When memory is almost full, the Mac overheats, or one app stays busy for too long. Off until you turn them on.
- 🌡️ **Temperature, fans, battery and power.** Shown only when your Mac reports them; click the battery to see its health. Tirta only reads; it never controls the fans.
- 💧 **Your choice of menu bar.** Show CPU, memory, temperature, power, or just the icon. The number can change less often to save energy.
- ⌨️ **Works without a mouse.** Every page has [its own keys](#keyboard), and VoiceOver can read it all. You can also bring up Tirta from any app with a shortcut you choose in Settings.
- ⬇️ **News of new versions.** Tirta tells you and opens the download page. It never installs anything by itself.
- 🌗 **Light and dark, Indonesian and English.** Follows your Mac, or choose in Settings.
- 👓 **Easy to read.** Small text can be made larger in Settings, and colours get stronger when **Increase contrast** is on in macOS.
- 🪶 **Stops when you are not looking.** Animation shuts down completely when the window is closed.

## How to read it

| What you see | What it means |
| --- | --- |
| Water level | How full it is, on the same 0-100% scale in every tank |
| Bubbling layer | That app is working |
| Still layer | That app is only occupying memory |
| Orange | The highlighted app |
| Water in the top pipe | Usage is rising: orange for CPU and memory, blue for GPU and storage |
| Drain pipe to the whirlpool | Memory and GPU being released, and history that has passed |
| Rack of tubes next to CPU history | The load on each thread right now |
| Slim **Swap** tank | Memory moved to disk, measured against RAM |
| Network and disk, above the middle line | Into the Mac: download, read |
| Network and disk, below the middle line | Out of the Mac: upload, write |

<table>
<tr>
<td width="74%"><img src="docs/dashboard-light.png" alt="Tirta dashboard in light mode"></td>
<td><img src="docs/menubar.png" alt="Tirta summary in the menu bar"></td>
</tr>
<tr>
<td align="center"><sub>Light mode</sub></td>
<td align="center"><sub>Menu bar summary</sub></td>
</tr>
</table>

## This week

<img src="docs/week.png" alt="Seven tanks for the last seven days, with hourly detail, causes and notable events below">

- The water level is how long your Mac was busy that day. Orange is the app that kept it busy the longest this week.
- Dashed lines show the same day last week. They appear once Tirta has recorded two weeks.
- Click a day to see its busy hours, what caused them, and its notable events. Click an event from the last 24 hours to see the whole Mac at that time.
- After seven recorded days you can save the summary as an image from the **⋯** button, with app names hidden if you like.
- Only one small note per day is kept, for 14 days, on your Mac. Turning this off in **Settings** deletes the notes right away.

## Replay

<img src="docs/replay.png" alt="Dashboard showing an earlier moment, with a 24-hour timeline above it">

<table>
<tr>
<td width="50%"><img src="docs/moments.png" alt="List of notable moments, each with its time and duration"></td>
<td><img src="docs/app-history.png" alt="CPU, memory and disk charts for Xcode over 24 hours"></td>
</tr>
<tr>
<td align="center"><sub>Notable moments</sub></td>
<td align="center"><sub>One app's history</sub></td>
</tr>
</table>

Click **24 hours**, then drag the timeline or press play. Orange means the Mac was busy; blank means Tirta was not running.

- Tirta records a 10-second average: usage, sensors, and the names of the apps using the most CPU, memory and disk.
- Records live in `~/Library/Application Support/io.github.insiderhack.Tirta/History` and take about 5-10 MB. They are never sent anywhere, and anything older than 24 hours deletes itself once Tirta has been running for an hour.
- You can turn this off in **Settings**, which erases the history right away.
- Time Machine does not back up the history or the weekly summary. It does back up session recordings, because those are meant to be kept.
- For a complete history, turn on **Open Tirta at login** in the same place.

## Keyboard

| Key | Now | 24 hours | This week |
| --- | --- | --- | --- |
| ⌘1, ⌘2, ⌘3 | Open the page | Open the page | Open the page |
| ← → | Move the chart note | Back or forward 5 minutes | Change day |
| ↓ ↑ | Choose a chart | Choose a chart | Go to the hourly detail, or back |
| Space | | Play or pause | |
| Esc | Release the note | Back to Now | Back to Now |

Clicking a chart also pins its note. While a note is pinned, ← → move it on any page, and Esc releases it first. All of these keys are listed in the **View** menu too.

## Install

> [!NOTE]
> Tirta is in **beta**. Its look and behaviour may still change.

Requires macOS 14 or later, Intel or Apple Silicon.

1. From the [releases page](https://github.com/insiderhack/tirta/releases), download the file that matches your Mac and open it. Your Mac's chip is listed in the Apple menu → **About This Mac**.
   - **Apple Silicon** (M1 or later): `Tirta-…-AppleSilicon.zip`
   - **Intel**: `Tirta-…-Intel.zip`
   - Up to 0.5.1 there is only one file, which works on both.
2. Move **Tirta** to your **Applications** folder.
3. Open Tirta. macOS will block it, because the app has not been notarized by Apple.
4. Open **System Settings → Privacy & Security**, scroll down, and click **Open Anyway** next to Tirta. You do this once for each version, so again after updating.

Or build it yourself with Xcode 16 or later. No Apple Developer account is needed.

```sh
git clone https://github.com/insiderhack/tirta.git
cd tirta
open Tirta.xcodeproj
```

Closing the window does not quit the app; its icon stays in the menu bar. Choose **Quit** there to stop it.

### Removing Tirta

1. In **Settings → Records**, click **Delete…** next to **Delete all records**. The history, weekly summary and session recordings go at once.
2. In **Settings → General**, turn off **Open Tirta at login**.
3. Choose **Quit** in the menu bar, then move Tirta from **Applications** to the Trash.

Only your choices in Settings remain. To delete those too, run this in Terminal:

```sh
defaults delete io.github.insiderhack.Tirta
```

If you have already deleted Tirta, its records are in the `io.github.insiderhack.Tirta` folder inside `~/Library/Application Support`. You can throw that folder away.

### Internet

Tirta uses the internet for one thing: once a day it asks GitHub for the list of releases. Nothing about your Mac is sent. GitHub only sees your internet (IP) address, just as when you open its website. If the check fails, it is repeated an hour later. You can turn this off in **Settings**.

## How light it is

Measured on an Intel Core i5-10500T iMac (12 threads), updating every 2 seconds:

| State | Usage |
| --- | --- |
| Dashboard open | 12-18% of **one** thread, or 1-1.5% of the whole CPU |
| Dashboard closed | 0.5-0.8% of one thread, including recording history |
| Plus the mini window | 3-3.5% while the water is calm, about 5% when it runs fast |
| Memory | 50-80 MB |

## Limitations

- **Tried on two Macs only:** an Intel iMac and an M4 MacBook Air. Reports from other Macs help a lot.
- **CPU percentages are of the whole Mac.** Activity Monitor counts per thread, so its numbers are larger.
- **Processes outside your account are grouped as "System"**, because their details need admin rights.
- **Not on the Mac App Store.** App Sandbox is off so other processes can be read, and grouping by app uses undocumented macOS functions.
- **Sensors on Apple Silicon have only been tried on an M4 MacBook Air.** Temperature, fans, power and battery appear only if the Mac reports them.

For a map of the source files, see the [Indonesian README](README.md#di-balik-layar). Issues and pull requests are welcome in either language. For security problems, follow [SECURITY.md](SECURITY.md).

## Author

Hi, I'm **Muhammad Rizki Perdana Putra** ([@insiderhack](https://github.com/insiderhack)), a developer from Indonesia who loves Indonesia. 🇮🇩

That is why Tirta has a name from our own language, and why Indonesian is its first language rather than a translation.

## License

[MIT](LICENSE) © 2026 Muhammad Rizki Perdana Putra. All data is read on your Mac and never sent anywhere.

<sub>*Tirta* means water, from Sanskrit. Made with love in Indonesia. 🇮🇩</sub>
