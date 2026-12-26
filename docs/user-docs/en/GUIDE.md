# Easydict Usage Guide

Easydict is a macOS dictionary and translation app supporting typed input, text selection, screenshot OCR, text-to-speech, and a wide range of dictionary, translation, and AI services.

## Installation

Requires macOS 13.0 or later (macOS 11/12 users can use [2.7.2](https://github.com/tisfeng/Easydict/releases/tag/2.7.2)).

- **Homebrew (recommended)**: `brew install --cask easydict`
- **Manual**: download the latest release from [GitHub Releases](https://github.com/tisfeng/Easydict/releases).

## Quick start

| Action | Default shortcut | Description |
| --- | --- | --- |
| Input translation | `Option + A` | Open the input window and press Return to query |
| Mouse selection | None | Select text, then hover over or click the lookup icon |
| Selection translation | `Option + D` | Translate the currently selected text |
| Screenshot translation | `Option + S` | Capture an area, recognize text, and translate |
| Silent screenshot OCR | `Option + Shift + S` | Recognize text from an area and copy to clipboard |
| Capture and annotate | `Option + Shift + A` | Capture an area, then annotate, copy, save, or pin it |
| Show mini window | `Option + F` | Open the mini query window |

### Restore a shortcut

Use the default combinations in the table above and in [In-app shortcuts](#in-app-shortcuts) to
restore a shortcut you changed. Click its shortcut field and press the default combination.
Return to query and Shift + Return to insert a new line are built into the query input.

- **Settings → Translation** has **Type to Translate**, **Translate Selection**, and **Translate Clipboard Contents**.
  Open **More Shortcuts** on that page for the other translation shortcuts and the in-app shortcuts.
- **Settings → Screenshot** has the shortcuts for screenshot translation, silent screenshot OCR, and **Capture and Annotate**.
  Open **More Shortcuts** on that page for **Screenshot OCR**, **Clipboard OCR**, and **Show OCR Window**.

Seven global actions have no default shortcut: **Translate Clipboard Contents**, **Toggle Selection Translation**,
**Translate and Replace**, **Polish and Replace**, **Screenshot OCR**, **Clipboard OCR**, and
**Show OCR Window**. The in-app action **Replace newline with space** also has no default shortcut.

To restore any of these eight actions, click the clear button at the right end of its shortcut field.

If you upgrade from a version without **Capture and Annotate**, its shortcut is not set for you. Record
`Option + Shift + A` as described above, or use the action from the menu bar.

If another Easydict action already uses the combination you want, clear or reassign that action
first. Then record the combination for the action you are restoring.

## Permissions

Grant permissions as needed under System Settings → Privacy & Security (reinstalling the app may require re-granting):

- **Accessibility**: read selected text and perform text replacement.
- **Screen Recording**: screenshot translation, OCR, and annotation.
- **Automation**: control browsers or Shortcuts when used.

## Selection translation

By default, the lookup icon can appear for any language. To hide it for one or more languages, check them under Settings → Selection → Icon Trigger Conditions → **Excluded languages**. Choose **No exclusions** to clear the list. The language and minimum length filters apply only to the icon. The selection shortcut ignores both filters.

## OCR and text to speech

- **OCR**: uses Apple Vision OCR by default (including QR codes). In Settings → Screenshot, you can enable Youdao fallback or switch to a vision-capable OpenAI / Codex model (math formulas are kept as editable LaTeX).
- **TTS**: supports Apple, Baidu, Bing, Google, and Youdao; configure default voice and auto-play in TTS settings.

Silent Screenshot OCR uses the default source language. Changing the source language in the translation window’s language bar updates this default. If OCR misses text, switch the source language back to automatic detection there and capture the same area again.

## Annotate and pin screenshots

Press `Option + Shift + A` and select an area. The capture stays in place with a toolbar next to it.

| Key | Action |
| --- | --- |
| `1` / `2` / `3` / `4` | Rectangle / arrow / pen / text |
| `-` / `+` | Change line width and text size |
| `Command + Z` | Undo the last annotation |
| `Return` / `Command + C` | Copy the image and close |
| `S` | Save as a PNG image |
| `P` | Pin to the screen |
| `C` | Select text in the image, then press again to copy |
| `T` | Translate the screenshot |
| `Esc` / right-click | Close |

- **Annotate**: choose a color in the toolbar. Line width and text size apply to annotations you add afterwards. While typing text, press Return to finish or Esc to discard it.
- **Copy text**: press `C`, drag to select text, then press `C` again to copy it. If nothing is selected, all text is copied. If your system cannot select text in images, `C` copies all text right away.
- **Translate**: recognition uses the original image without annotations. While annotating, the shortcuts for screenshot translation and selection translation also translate the current capture.

A pinned screenshot stays above other windows:

- **Move and zoom**: drag to move it. Scroll or pinch to zoom. You can also click it, then press `Command + +`, `Command + -`, or `Command + 0` to zoom in, zoom out, or return to actual size.
- **Copy and save**: click it, then press `Command + C` to copy the image, `Command + S` to save it, or `C` to select text. These actions and translation are also in the right-click menu.
- **Close**: double-click it, or click it and press Esc. While you are selecting text, the first Esc only ends the selection.

## Service settings

Open Settings → Services to add, enable, reorder, and assign services separately for the main, floating, and mini windows. See [Services Overview](./SERVICES.md) for the full list.

Setup guides: [Apple Dictionary](./How-to-use-macOS-system-dictionary-in-Easydict.md) · [MDict](./How-to-use-MDict-in-Easydict.md) · [Apple Translate](./How-to-use-macOS-system-translation-in-Easydict.md)

[Set up CLI services](./SERVICES.md#cli)

## Results and favorites

AI results support Markdown. You can copy a result, retry a query, or collapse a result card. To save entries, turn on Favorites & History in Settings → General.

## Privacy

- **Query history** is off by default. Turning on Favorites & History also records your queries.
- **Diagnostic screenshots** are saved separately in the app log folder by default. Easydict keeps the last 10. Check for sensitive information before sharing logs. Images taken with **Capture and Annotate** are not saved there. They are written to a file only when you choose to save them.

## In-app shortcuts

Active when an Easydict window is focused:

| Shortcut | Action |
| --- | --- |
| `Return` / `Shift + Return` | Query / insert newline |
| `Command + K` / `Command + Shift + K` | Clear input / clear input and results |
| `Command + Shift + C` / `Command + Shift + J` | Copy query / copy first result |
| `Command + I` / `Command + S` / `Command + R` | Focus input / speak query / re-query |
| `Command + T` / `Command + P` / `Command + Y` | Swap languages / pin window / hide window |
| `Command + Keypad +/-` | Adjust result font size |
| `Command + Return` / `Command + Shift + Return` / `Command + Shift + D` | Look up in Google / Eudic / Apple Dictionary |

## Troubleshooting

- **The selection shortcut works but no icon appears**. Check the [language and length filters](#selection-translation). Languages you previously excluded stay excluded after an upgrade.
- **Selection or screenshot not working**: check Accessibility / Screen Recording permission and restart Easydict; use screenshot OCR when an app blocks copying.
- **The first text recognition is slow**: after you install Easydict or update macOS, the system prepares a recognition model the first time it meets each kind of script. This can take tens of seconds. Later recognition runs at normal speed.
- **Single service failing**: check that it is enabled, along with its API key, CLI login, or network.
- **Unsupported language**: language coverage varies by provider; try another service.
- **Settings not applying**: quit and reopen Easydict, and ensure only one copy is running.

## Advanced usage

### Command line tool

In **Easydict → Settings → General → Integrations**, turn on **Enable command line tool**.
macOS may ask for administrator authorization. The HTTP server can stay off. Turning the
switch off removes the command and leaves Easydict installed. Updates keep working as long
as the app location and link target stay the same.

Try these commands in Terminal. Replace `example.png` with the path to your image.

```sh
edict --version
edict translate 'Hello, world!' --to zh-Hans
edict t "hello" -s deepl -s google
edict t -i article.txt --to zh-Hans --format json -o result.json
edict polish "This sentence need better grammar."
edict ocr example.png --translate --to zh-Hans
edict speak "Hello, world!"
edict services --enabled
edict query "hello"
```

The switch creates symbolic links at `/usr/local/bin/easydict` and the short alias `/usr/local/bin/edict`. `translate` prints the translation in Terminal. `query` opens the lookup window.
Run `edict --help` or `edict help <subcommand>` for details, or see the [Command Line Tool Reference](./CLI.md) for all subcommands and options. If you see `command not found`, check that the switch is on and your `PATH` includes `/usr/local/bin`.

For manual setup, run the following command if Easydict is in Applications and you can write to `/usr/local/bin`. It leaves any existing file or link in place.

```sh
cli="/Applications/Easydict.app/Contents/MacOS/easydict-cli"
for name in easydict edict; do
  link="/usr/local/bin/$name"
  [ -x "$cli" ] && [ ! -e "$link" ] && [ ! -L "$link" ] && ln -sh "$cli" "$link"
done
```

### URL scheme and PopClip

Trigger a query from another app (`text` must be URL-encoded):

```text
easydict://query?text=hello%20world
```

[PopClip](https://www.popclip.app/) AppleScript extension:

```applescript
-- #popclip
-- name: Easydict
-- icon: iconify:ri:translate
-- language: applescript
tell application "Easydict"
  launch
  open location "easydict://query?text={popclip text}"
end tell
```
