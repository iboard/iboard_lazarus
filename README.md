# iboard-lazarus

Desktop client for an [iboard blog](https://github.com/iboard/blog), written in
Free Pascal with Lazarus (Qt6 widgetset). It lists, reads and publishes posts
and has a built-in editor with live preview. It is a port of `iboard-qt`
without the embedded web view: blog links open in the system browser, video
and audio in the system player.

## Quick start

```sh
make            # build/iboard-lazarus (lazbuild --ws=qt6)
make test       # unit tests, no window needed
make run
make install    # ~/.local/bin/iboard-lazarus, a .desktop entry and its icon
```

Needs `fpc` ≥ 3.2, `lazbuild` with the Qt6 widgetset (`lazarus-qt6`,
`qt6pas`), and `post-article` in `PATH` for writing (from the iboard_blog
repo). Without `post-article` the client still reads and publishes.

## Configuration

Same file and variables as the other iboard clients:

```sh
# ~/.config/iboard-blog/config
IBOARD_URL=https://your-blog.example
IBOARD_TOKEN=...
IBOARD_LAZARUS_FONT_SCALE=1.1   # optional, 0.5–2.0
```

Order: `-c FILE` beats the environment, the environment beats the default
file, `-u URL` beats everything for the URL. The token never goes on the
command line; `post-article` gets it through its environment.

Window settings (dark/light/system, a picked text size) live in
`~/.config/iboard-lazarus/settings.ini`. The accent color follows the Omarchy
theme, dark/light follows the desktop portal, and the UI language follows
`~/.config/omarchy/language` (German or English), all while running.

## Using it

`Esc` or `Ctrl+K` opens the command palette: type the first letters of the
words, `p n` publishes with e-mail, `li d` lists drafts. `?` shows every key.
List and reader take vim keys (`j k g G h l`, `/` search, `t` tag, `n` new,
`e` edit, `a` attach, `o` browser, `y` copy URL, `L` post language).

In the editor `Ctrl+S` sends through `post-article` (new posts ask: draft,
publish, publish and notify), `Ctrl+E` opens the text in the terminal editor
(`omarchy-launch-editor`, else `$VISUAL`/`$EDITOR` in `xdg-terminal-exec`;
saving there updates the text), `Ctrl+L` switches the preview language. A
failed send keeps the text in a temp file and shows `post-article`'s output.

Dropping a file on the window uploads it to the selected post; the
`{placeholder}` to embed it lands in the clipboard.

## How it is built

- `src/ib*.pas` without LCL (config, API, post format, Markdown, page HTML,
  appearance, translations, commands) are covered by `tests/`; the window
  units (`ibmain`, `ibdialogs`, `ibwidgets`) are not.
- Requests run in threads (`IbJobs`) and report back on the main thread;
  generation counters drop answers a newer request has overtaken.
- Reader and preview are `TIpHtmlPanel`s fed with HTML from `IbPage`. Images
  are downloaded to `~/.cache/iboard-lazarus/images` first and the page is
  rendered again, fitted to the text column. Links the window handles itself
  use `iboard-*:` schemes.
- No `.lfm` files: the UI is built in code.
- `--screenshot FILE` renders the window, saves a PNG after a few seconds and
  quits; with `QT_QPA_PLATFORM=offscreen` it needs no display (`make
  screenshot`). `IBOARD_LAZARUS_SHOT=editor` opens the first post in the
  editor before the shot.

## Known limits

- WebP, AVIF and SVG images cannot be decoded by the LCL; they show as links.
- `TIpHtmlPanel` sometimes shows a horizontal scroll bar with nothing to
  scroll (its scroll bar logic under Qt6, not the content).
- The program leaves with `_exit` after freeing the window: the fcitx5 input
  method plugin otherwise crashes Qt's exit handlers.

## License

Apache License 2.0, see `LICENSE` and `NOTICE`.
