<img src="assets/icon.svg" width="64" height="64" alt="">

# w-wap

A macOS app that turns text you write, your daily goals, or lines from a song into your wallpaper.

- **Write:** type or paste anything, with an optional credit line under it.
- **Goals:** a checklist, bullet or numbered list with an optional date and note. Tick goals off from the menu bar and the wallpaper updates. Done goals can be hidden, and everything can untick itself each morning.
- **Song lyrics:** search any song (lyrics from [LRCLIB](https://lrclib.net)), click the line to start from, and pick how many lines to use. Shift-click to end the selection. Adds a "Song — Artist" credit if you want. Punjabi and Hindi lyrics can be shown in Hinglish (romanized).
- **Placement:** drag the text anywhere on the preview, or snap it with the 3×3 position grid. Text size and width sliders. Text shrinks automatically if it wouldn't fit.
- **Backgrounds:** 13 black/dark themes plus a few color ones, custom colors and gradients, or your own photo (pick it or drop it on the preview) with darken and blur sliders and a text shadow.
- **Set as wallpaper** (⌘↩) applies it to every display. Restore original wallpaper puts back what you had.

It lives in the menu bar. Closing the editor keeps it running; reopen it from the menu bar icon.

Requires macOS 13+. Builds with just the Xcode Command Line Tools.

## Build

```sh
make app       # build/w-wap.app
make install   # copy to ~/Applications and launch
make test
```

## Notes

- macOS only sets the wallpaper on the active Space, so w-wap reapplies it when you switch Spaces.
- Wallpaper images and imported photos are stored in `~/Library/Application Support/w-wap/`.
