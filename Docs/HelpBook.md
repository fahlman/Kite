# Kite Help

Read this before you change Kite Help's pages, or how they open. Kite Help is an
Apple Help Book that Tips shows. [The plan](../PLAN.md#menu-bar-app-and-settings)
says what belongs in it.

## Where it is

- The book lives in `Kite/Kite.help`. Xcode copies it whole into the app's
  Resources, and `CFBundleHelpBookFolder` and `CFBundleHelpBookName` in
  `Config/Kite-Info.plist` name it. macOS indexes local Help Books itself, so
  there is no bundled index or build phase. Pages share `Shared/help.css`.
- Each of Kite's [languages](../REPO_AGENTS.md#languages) has a folder, such as
  `de.lproj`, with the same file names. macOS picks the folder, so the app names
  only the file. A folder's `InfoPlist.strings` gives the book its name in that
  language. English's is in the book's `Info.plist`.
- The panel, each Settings tab and the record sheet have a Help button that opens
  the matching page, through `AppHelp` in `Kite/Services/AppHelp.swift`:
  `index.html`, `cloudflare.html`, `records.html`, `updates.html` or
  `diagnostics.html`. The pages link to `privacy.html`.
- The app registers the book at launch. helpd then indexes it in the background
  (about 20 seconds in fahlman/Kite#11's runs), and until then an anchor lookup
  finds nothing. So Help buttons open pages by path with `AHGotoPage`, from
  Carbon's Help framework, rather than by anchor with SwiftUI's
  `HelpLink(anchor:)` (Codex-12-F1 on fahlman/Kite#12).

## Changing a page

Change the page in every language. Where it names a button, tab or switch, use
the app's exact words in that language. `HelpBookTests` lists the names each page
mentions and checks them against the String Catalog, so add new ones there.

When pages change, raise `CFBundleVersion` and `CFBundleShortVersionString` in
`Kite/Kite.help/Contents/Info.plist`.

helpd copies the book into Tips' cache, one copy per app ID, book ID and app
version, and Tips keeps showing that copy. Users get a fresh copy with each new
app version. That's one reason the Kite rename came with app version `0.1.1`
(build `2`): Tips made a new cache entry instead of showing the earlier Aerostat
pages under the stable book ID.

On a development Mac, edited pages won't appear under the same app version. To see
them:

1. Move `com.fahlsing.DDNS.com.fahlsing.DDNS.help*<app version>.help` out of
   `~/Library/Group Containers/group.com.apple.helpviewer.content/Library/Caches`.
2. Run `hiutil -P`. It quits Tips. Its exit 5, "Defaults not cleared", is
   expected.
3. Raise the book's version and rebuild.
4. Open the topic again after about 20 seconds. Until then Tips shows "The selected
   content is currently unavailable".
