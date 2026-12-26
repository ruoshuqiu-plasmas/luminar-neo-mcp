# Luminar Neo MCP for macOS

[简体中文](README.zh-CN.md) · [MIT license](LICENSE) · [Sample recipes](Recipes)

Use natural language in Codex to edit a working copy in Luminar Neo. The MCP client interprets your request. This Swift server reads and adjusts Luminar's native controls, returns a preview and leaves the changes in the app's Edits stack.

> Make a copy of this landscape. Lift the shadows along the river, keep the mist above the hills and show me the before and after. Wait for me to choose a version before exporting.

This is an independent, unofficial project. You need your own installation of Luminar Neo. The server uses macOS Accessibility and ScreenCaptureKit. It does not modify the catalog database directly or call Luminar's chat assistant.

## Compatibility

- Tested with the **Mac App Store edition of Luminar Neo 1.29.1**, Simplified Chinese UI, Apple Silicon, macOS 27.3 and Swift 6.4.4 in Swift 5 language mode.
- The server looks for `/Applications/Luminar Neo.app` with bundle ID `com.skylum.luminarneomas`. Other editions, languages and versions may expose different controls. Many diagnostic messages are in Chinese.
- Live JPEG tests covered Develop, Enhance AI, Structure AI, Landscape, readback, previews, undo and original-size export. RAW processing and portrait-specific panels need separate testing.
- Keep the app visible in single-image view. This is desktop automation and requires an interactive macOS session.

## Build and connect to Codex

Install the Apple developer tools with a recent macOS SDK, Swift, Python 3 for the smoke test, and the Codex CLI. The server has no third-party runtime dependencies.

```sh
git clone https://github.com/ruoshuqiu-plasmas/luminar-neo-mcp.git
cd luminar-neo-mcp
./build.sh
codex mcp add luminar_neo -- "$PWD/build/luminar-neo-mcp"
codex mcp get luminar_neo
```

The build script compiles the executable, verifies the local signature and checks MCP discovery, input validation and recipes. The default tests do not open Luminar or use photos. Keep the checkout in place because this registration uses its absolute path. For other MCP clients, configure the built executable as a **stdio** server with no arguments.

1. Open Luminar Neo and select a photo. In macOS Privacy & Security, check Accessibility for the process hosting the server and Screen Recording for previews. The responsible process depends on how you start the client.
2. In a fresh Codex session, ask it to call `luminar_status` and report the active photo and permissions without editing. If you start the server in Terminal, its permissions may differ from those of a desktop client.
3. For a first edit, provide a photo's absolute path and ask for a separate working copy. Keep the current image selected while a tool runs.

To remove the registration, run `codex mcp remove luminar_neo`. This leaves your photos and working files in place. See the [Codex MCP guide](https://developers.openai.com/codex/mcp/) for additional client settings.

## First edit

Call `luminar_prepare_copy` with a local or mounted photo's absolute `path`. Use the exact returned `photo` filename in subsequent calls. Inspect the panel first. The example below shows the arguments to `luminar_adjust` with an illustrative filename.

```json
{
  "photo": "Neo-1234ABCD-landscape.jpg",
  "tool": "develop",
  "values": { "exposure": 0.25, "highlights": -20, "shadows": 18 }
}
```

Values are absolute. Use `existing: true` to adjust the topmost matching Edits entry. The default opens Tools and can add another entry. Call `luminar_finish` before judging the full edit. Luminar may temporarily hide later effects while an earlier one is open.

For a sequence, add `photo` to [misty landscape](Recipes/misty-landscape.json) or [blue hour](Recipes/blue-hour.json) and pass the object to `luminar_recipe`. Check which sliders the current photo supports. An image without a detected sky, for example, can have a disabled sky slider. A failed sequence can leave earlier edits applied. Inspect the stack before retrying.

## Tools

| Tool | Purpose |
| --- | --- |
| `luminar_status` | Check the running app, current filename and permissions |
| `luminar_prepare_copy` | Create a uniquely named local file and open it in Luminar |
| `luminar_virtual_copy` | Request a virtual copy and check the filmstrip count |
| `luminar_preview` | Return the visible photo region at the current zoom |
| `luminar_compare` | Return the original working file thumbnail and current preview |
| `luminar_edits` | List applied tools and values visible in the expanded entry |
| `luminar_inspect` | Discover panel keys, groups, enabled states and ranges |
| `luminar_adjust` | Set sliders within one panel and read back the values |
| `luminar_recipe` | Run up to six ordered steps on one image |
| `luminar_masking` | Open masking and list controls. Drawing and selection are manual |
| `luminar_finish` | Leave an earlier edit and review the stack |
| `luminar_undo` | Request one native undo step, then check the result |
| `luminar_export` | Export one original-size JPEG through Luminar and check the file |

## Files and privacy

- Working copies live in `~/Pictures/Luminar MCP/Inputs/`. Keep them while their catalog entries are in use. A virtual copy shares the source file and may have an identical window title. Confirm the active version in the filmstrip before editing.
- Adjustment and undo calls outside the working copies require `edit_in_place: true`. Filename checks cannot uniquely identify two same-named photos.
- For export, select **JPEG** and **Original** in Luminar and save to `~/Pictures/LuminarNeoExportStaging/`. Other settings, including quality, sharpening and color profile, come from the app. If a setting or folder differs, the tool can stop at the dialog. Check the folder before repeating a timed-out export.
- The server communicates over local stdio. Paths, metadata and image previews returned to the MCP client may enter the model's context. Use only images you intend to share with that client.

## License

[MIT](LICENSE). The repository contains the integration code, documentation and example settings. Luminar Neo and its trademarks belong to their respective owners. No Skylum application files or photos are included.
