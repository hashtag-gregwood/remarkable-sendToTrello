# remarkable-sendToTrello

**A light, fast, one-tap Trello card creator: lasso a handwritten to-do on your reMarkable, tap one button, and your to-do is off to Trello——while you carry on with your notes, your meeting, your sketching, your day, whatever.**

<p align="center">
  <img src="assets/send-to-trello.jpg" width="560" alt="Handwritten 'Send this to Trello' lassoed on a reMarkable, with the pen tapping the checklist button in the selection menu">
</p>

You're in a meeting, taking notes on your Remarkable, because it helps you stay in flow.
Then you remember you need to pick up milk on the way home. Capturing it normally means
crashing your flow: lasso, convert, share, email, wait for an automation, tidy up.

By the time you're back in the room, you might as well have gone and gotten the milk.

Instead, this adds one button to the handwriting selection menu. Select, tap, carry on.
Your handwriting is converted to text and posted as a card to the Trello list you choose.
If you're offline, it waits and sends later.

| | |
|---|---|
| **Verified on** | reMarkable Paper Pure, OS **3.27.3.0**, **3.28.0.172** and **3.29.1.0** |
| **Probably works on** | other aarch64 devices on those versions (untested) |
| **Licence** | GPL-3.0-only |

---

## Contents

- [Requirements](#requirements)
- [Install](#install)
- [Everyday use](#everyday-use)
- [After a reMarkable OS update](#after-a-remarkable-os-update)
- [How it works](#how-it-works)
- [Known issues and gotchas](#known-issues-and-gotchas)
- [Uninstall](#uninstall)
- [Related projects](#related-projects)
- [Credits](#credits)
- [Licence and disclaimer](#licence-and-disclaimer)

---

## Requirements

- A reMarkable with **Developer Mode** on and **SSH** working.
  Enabling Developer Mode **factory-resets the tablet**.
  **BACK UP FIRST**.
- **[xovi](https://github.com/asivery/xovi)** installed, with both of these in
  `/home/root/xovi/extensions.d/`:
  - `qt-resource-rebuilder.so`
  - `qt-command-executor.so` (ships in `inactive-extensions/`; move it across)
- **reMarkable Connect** (or [rmfakecloud](https://github.com/ddvk/rmfakecloud)).
  Handwriting conversion is a cloud round-trip, so without it the button fires but
  nothing is produced.
- A Trello **API key**, **token**, and the **ID of the list** cards should land in.
  Get the key and token at <https://trello.com/power-ups/admin>.

---

## Install

From your computer:

```bash
git clone https://github.com/hashtag-gregwood/remarkable-sendToTrello.git
cd remarkable-sendToTrello
scp -r . root@10.11.99.1:/home/root/sendToTrello-pkg
ssh root@10.11.99.1 -t 'bash /home/root/sendToTrello-pkg/install.sh'
```

(`10.11.99.1` is the USB address. Use the tablet's Wi-Fi IP if you're not on USB.)

The installer checks your OS version and extensions, then writes to just two places:
`/home/root/trello/` and `/home/root/xovi/exthome/qt-resource-rebuilder/`. Nothing in
`/usr`, no systemd units, no firmware.

### 1. Build a hashtab for your OS version

The patch is hashed, as is the convention for xovi patches. qt-resource-rebuilder
needs a hashtab generated on **your** device to resolve it.

```bash
ssh root@10.11.99.1 -t '/home/root/xovi/rebuild_hashtable'
```

- Your screen goes blank. **Expected.** Press Enter when prompted.
- Unlock the tablet with your passcode if it asks.
- After a wall of output there's **up to a minute of silence** before
  `Hashtab saved`. Don't Ctrl+C during the quiet.
- Reboot the tablet afterwards.

### 2. Add your Trello credentials

```bash
ssh root@10.11.99.1 'vi /home/root/trello/trello.conf'
```

```
TRELLO_KEY=...
TRELLO_TOKEN=...
TRELLO_LIST=...
```

### 3. Test the pipeline, with the tablet UI out of the picture

Don't skip this: it tells you whether your credentials and network work before
the button is involved, so if something fails later you know which half to look at.

```bash
ssh root@10.11.99.1 '/home/root/trello/enqueue.sh "test card"; sleep 8; cat /home/root/trello/flush.log'
```

You want a line ending `sent: test card`, and the card in Trello.

### 4. Test the button, with logs attached

```bash
ssh root@10.11.99.1 -t '/home/root/xovi/debug'
```

Leave that terminal open. On the tablet: open a notebook, write a to-do, lasso it with
the selection tool. A **checklist** icon (ticks beside lines) appears in the menu, left of
"Convert to text" (see the photo at the top of this repo)
Tap the checklist icon. The card should reach Trello within a few seconds.

No button? The reason is in the terminal, on lines starting `[qmldiff]`. Ctrl+C to stop,
then reboot.

---

## Everyday use

xovi is **tethered** by design: it does not survive a reboot. After each reboot:

```bash
ssh root@10.11.99.1 '/home/root/xovi/start'
```

That's also your safety net. **If anything ever looks wrong, reboot.** You come back on
the stock software.

---

## After a reMarkable OS update

The hashtab is stamped with the OS version and is refused on any other version. After
an update the button simply disappears. Your files are still there.

1. `ssh root@10.11.99.1 -t '/home/root/xovi/rebuild_hashtable'`
2. Reboot.
3. `ssh root@10.11.99.1 '/home/root/xovi/start'`

If the button is **still** missing after a fresh hashtab, the update moved something the
patch depends on, and the patch needs updating for that version. Please open an issue
with the `[qmldiff]` lines from `xovi/debug`.

---

## How it works

```
 lasso handwriting ─► tap checklist button
                          │
             reMarkable's own handwriting conversion
                          │  converted text
                          ▼
        enqueue.sh "<text>"   local file write, returns instantly
                          │
                     spool/*.card
                          │
        flush.sh  (detached) ─► Trello API, retries until sent
```

Three parts:

1. **`sendToTrello.qmd`**: a [qmldiff](https://github.com/asivery/qmldiff) patch that
   adds the button, runs the tablet's own handwriting conversion on the selection, and
   hands the text to `enqueue.sh`.
2. **`enqueue.sh`**: writes the text to a local spool. No network.
3. **`flush.sh`**: runs in the background, posts each spooled card to Trello, and
   retries if it can't.

**Why the spool.** qt-command-executor's synchronous call waits for the command to
finish, with no timeout, on the UI thread. Posting to Trello directly from the button
would freeze the tablet for as long as the network hung. So the button only ever writes
a local file, using the asynchronous executor, and the network work happens elsewhere.
Side benefits: it works offline, and failed sends retry instead of vanishing.

**Injection safety.** The text is passed as a single program argument with no shell in
between, and the scripts only ever use it quoted. Quotes, semicolons, backticks or
`$(...)` in your handwriting are treated as text.

**JSON escaping.** Converted handwriting is full of `"` and `'`. Dropping it into a JSON
body unescaped gives malformed JSON and a silently lost card. `flush.sh` escapes it
properly.

---

## Known issues and gotchas

**The tablet's command-line tools are BusyBox.** `bash` is there, but `wget`, `date` and
`find` are cut-down versions:

| Doesn't work | Use instead |
|---|---|
| `wget --timeout=20 --tries=1` | `wget -T 20` (there is no `--tries`) |
| `date -Is` | `date '+%Y-%m-%dT%H:%M:%S'` |
| `find -mmin` | a timestamp file |

**BusyBox `wget` doesn't verify TLS certificates.** The connection to Trello is
encrypted, but the server isn't verified, and your token travels over it. Think twice
before capturing on untrusted Wi-Fi, and use a token you're happy to rotate.

**Extensions load under `xovi/debug` but not under `xovi/start`.** On our device,
`xovi/start` pointed xovi at `/home/root/xovi/services/xochitl.service/`, which the
standard install leaves empty. xovi then loads nothing and the tablet comes up stock,
with no visible error. The installer offers to fix this with two symlinks:

```bash
ssh root@10.11.99.1 'cd /home/root/xovi/services/xochitl.service \
  && ln -sfn /home/root/xovi/extensions.d extensions.d \
  && ln -sfn /home/root/xovi/exthome exthome'
```

**xovi-tripletap can lock you out of SSH until you reboot.** Its installer remounts
`/etc` to write a persistent service. Until the next reboot, SSH may reject your
password. Nothing is damaged; reboot and it comes back. It is also the only piece of a
typical xovi setup that survives reboots, and OS updates remove it. This project doesn't
need it. One `xovi/start` per reboot works fine.

**Possible conflict with `tocFromSelection.qmd`.** Both patches modify the same part
of the selection handling. Running both at once is untested.

---

## Uninstall

```bash
ssh root@10.11.99.1 'rm /home/root/xovi/exthome/qt-resource-rebuilder/sendToTrello.qmd; rm -rf /home/root/trello'
```

Reboot. Gone. (Revoke the Trello token too, if you won't use it elsewhere.)

---

## Related projects

- **[reTaskable](https://github.com/jdkruzr/reTaskable)** by jdkruzr: a full on-device
  task app with CalDAV sync. It also captures to-dos by lassoing handwriting. If you want
  a task list *on* the tablet, or Nextcloud or iCloud Reminders rather than Trello, look
  there.
- **[s-INK for Trello](https://github.com/alex-bardelot/s-INK-for-trello)**: the same
  lasso-to-Trello idea, as a richer plugin for Supernote tablets.

This project is deliberately smaller than both: one button, one destination, no app.
Only `flush.sh` knows about Trello, so pointing it at Todoist, Linear or a webhook is a
small change. Forks welcome.

---

## Credits

This is a small patch standing on a lot of other people's work.

**[@asivery](https://github.com/asivery)**, for essentially the whole foundation:
[xovi](https://github.com/asivery/xovi) (the extension framework),
[qmldiff](https://github.com/asivery/qmldiff) (the patch language and tooling), and
[rm-xovi-extensions](https://github.com/asivery/rm-xovi-extensions), including
qt-resource-rebuilder and qt-command-executor.

**[@rmitchellscott](https://github.com/rmitchellscott)**, for `tocFromSelection.qmd` in
[xovi-qmd-extensions](https://github.com/rmitchellscott/xovi-qmd-extensions), which first
put a button in this menu. This patch follows its structure and hook points, and is
GPL-3.0-only accordingly. Also for
[xovi-tripletap](https://github.com/rmitchellscott/xovi-tripletap).

**[@hasechris](https://github.com/hasechris)**, for the `rebuild_hashtable` script
bundled with xovi.

**[@FouzR](https://github.com/FouzR)** and **[@ingatellent](https://github.com/ingatellent)**,
for their xovi extension collections, which were useful reference.

**[Vellum](https://github.com/vellum-dev/vellum)**, the ecosystem's package manager.

Built by **Greg Wood**, with Claude (Anthropic) as engineering partner.

---

## Licence and disclaimer

**GPL-3.0-only.** See [LICENSE](LICENSE).

`sendToTrello.qmd` follows the structure and hook points of `tocFromSelection.qmd`
© Mitchell Scott, GPL-3.0. The shell scripts are original work, also GPL-3.0-only. As
elsewhere in the xovi ecosystem, the patch is distributed in its hashed form.

**Not affiliated with or endorsed by reMarkable AS or Atlassian (Trello).** reMarkable
and Trello are trademarks of their respective owners. This modifies your tablet's
interface at runtime and requires Developer Mode. Use at your own risk; no warranty.
You're responsible for how you use your own Trello API credentials.
