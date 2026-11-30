# Clipboard Manager — UI Requirements

> This document defines the UI requirements for a macOS clipboard history manager.
> Functional requirements are in `docs/design-app.md`; this document covers only UI requirements.

## 1. UI Overview

- **Menu bar resident** window (no Dock icon, `LSUIElement = YES`).
- Invoked at any time by a **global hotkey**.
- Window appears at a configurable location and disappears on blur or Esc. The placement is selected in Settings:
  - **Screen center** (default): center of the screen containing the cursor.
  - **Near cursor**: position the window near the current mouse location.
- Window is utility-style: non-fullscreen, non-zoomable, always-on-top while visible. "Always-on-top" is togglable via the pin button in the header (not in Settings); when enabled the panel stays above other apps while visible and is not dismissed on blur, so users can refer to it while working in other apps.

## 2. Window Layout

Single window with three regions stacked vertically:

1. **Search bar** (top)
2. **History list** (middle, scrollable)
3. **Footer action bar** (bottom)

```
┌─────────────────────────────────────┐
│ 🔍 Search...                        │  ← Search bar
├─────────────────────────────────────┤
│ ▸ <thumbnail> <body text>           │
│ ▸ <body text>                       │  ← History list
│ ▸ <image thumbnail>                 │
│ ...                                 │
├─────────────────────────────────────┤
│ Paste | Plain Text | Edit | ⋯ │  ← Footer action bar
└─────────────────────────────────────┘
```

The window is resizable; the list pane grows/shrinks while the search bar and footer keep fixed heights.

## 3. Search Bar

- Single-line text field with a magnifying-glass icon.
- **Incremental search**: filters the list in real time as the user types.
- An image filter button shows only image history entries when active. It can be combined with incremental search.
- Search targets text content, image source app metadata, and persisted OCR text
  for images analyzed by the opt-in automatic OCR setting.
- `Esc` clears the search and closes the window.

## 4. History List

- Vertical list with a virtual **Current Clipboard** row at the top, followed by
  a **Pinned** section and then unpinned persisted history. Entries remain newest
  first within each group. The persisted entry matching Current Clipboard is not
  shown twice.
- Current Clipboard follows eligible pasteboard changes and is selected when the
  window opens. A manually selected persisted history row remains selected when
  the pasteboard changes.
- Current Clipboard cannot be deleted. It can be pinned directly; this persists
  its current normalized payload if history capture has not completed yet.
- A row can be pinned or unpinned from its pin icon or the More menu. Re-copying
  the same content retains its pinned state.
- Pinned rows are excluded from retention and maximum-count cleanup. Clear All
  History removes only unpinned persisted rows and does not clear the macOS
  pasteboard or remove Current Clipboard.
- Each row displays:
  - For text: body text (truncated with ellipsis if long), source app name, and timestamp.
  - For images: image thumbnail, source app name, and timestamp.
- The currently focused row is highlighted.
- Keyboard navigation: ↑/↓ to move focus, Enter to execute the default action (Paste).
- Hover behavior is optional; selection follows focus.

### 4.1 Preview Pane

- HTML formatting is shown only when the isolated renderer helper returns a
  validated result within one second. The result is limited to 2,000 UTF-16
  code units and 256 style runs. While rendering, after timeout, or on failure,
  the pane continues showing the safe plain-text preview.
- Formatted preview output is presentation-only. Search, Plain Text, Edit, Macro,
  deduplication, and rich paste continue using the Phase 1/2 representations.

## 5. Footer Action Bar

The footer is a single horizontal bar with the following actions. Actions operate on the currently focused list row.

### 5.1 Paste

- Default action. Pastes the selected entry as rich text (or plain text if the entry is plain text).
- After paste, brings the previous app to front so the user can press `Cmd+V`.
- Enter on the list is equivalent to pressing Paste.

### 5.2 Plain Text

- Pastes the selected entry as plain text (rich text formatting is stripped).
- After paste, brings the previous app to front so the user can press `Cmd+V`.
- Available for an HTML-only entry when the bounded HTML scanner extracted a
  usable plain-text representation. Otherwise disabled; the preview explains
  that the original HTML remains available through rich Paste and Copy.

### 5.3 Edit

- Invokes editing of the selected entry.
- Auto-dispatches by kind:
  - **Text**: Opens an inline text editor sheet. On save, a new plain text history entry is created and becomes the Current Clipboard (original preserved).
  - **Image**: Launches macOS standard Preview.app as an external process with a pre-prepared working file. When the user saves (Cmd+S) and closes the Preview window, a new image history entry is created with the edited result and it becomes the Current Clipboard (original preserved). If there are no changes, no new entry is created.
- Accessibility permission is recommended for instant detection on Preview window close. Without it, completion detection falls back to Preview app termination. A 5-minute idle timeout stops monitoring but preserves the working file for recovery.
- Edit and Macro actions are enabled for HTML-only entries with successfully
  extracted text and disabled when no usable text could be extracted.

### 5.4 More (⋯) Menu

- **Delete**: Deletes the focused entry. Asks for confirmation.
- **Clear All**: Deletes all history entries. Asks for confirmation.
- **Clipboard Inspector…**: Opens a fixed-snapshot sheet for the focused item.
  It groups overview data, captured or stored representations, text or image metrics,
  the content identity hash, and Current Clipboard's declared pasteboard types.
  Current Clipboard explains that representation sizes cover only formats captured
  by ClipboardManager; the declared-types section lists every advertised identifier.
  Individual hashes and a metadata-only diagnostic report can be copied without
  adding those diagnostic values to history. Historical entries explain that
  their original pasteboard type declarations were not stored.

### 5.5 Run Macro ▾ (Optional / Future)

- If paste-macro transform scripts are registered, a dropdown shows the list of scripts.
- Selecting a script runs it against the focused entry's content and pastes the result (still requires `Cmd+V`).
- See `docs/design-app.md §2.2.2` for the macro feature contract.

## 6. Color Theme

- Support at least two themes: **Default (light)** and **Dark**.
- Themes follow the system appearance by default; a manual override is allowed via settings.
- Colors and typography follow macOS standard semantics (label, secondaryLabel, system background, accentColor) rather than hard-coded RGB.

## 7. Settings Window

A separate standard-style window (not the menu bar popup) launched from the menu bar icon menu. A sidebar separates application preferences from Macro management so transform scripts do not share the same form hierarchy as app behavior.

A Quit ClipboardManager button appears at the bottom of the App Settings form, after Configuration, and is not shown in Macros. It uses the same normal termination path as the menu bar's Quit action and is not a persisted setting.

### 7.1 App Settings

Settings are ordered by task and use grouped form sections. Explanatory copy is
shown in section footers rather than as standalone form rows. System-provided
row separators are used; sections do not add manual dividers.

1. **General**
   - Launch at login
   - History window position (screen center / near cursor)
   - Preview text wrapping (wrap / no wrap)
2. **History**
   - Retention period (days, or Unlimited)
   - Max count
   - Max item size
3. **Keyboard Shortcuts**
   - Show ClipboardManager global hotkey
   - Optional global hotkey that opens the Macro Picker directly
   - Window-scoped Edit, Paste as Plain Text, and Macro Picker shortcuts
4. **Paste**
   - Automatic paste after selection via synthetic Cmd+V (off by default;
     requires Accessibility permission)
5. **Text Recognition**
   - Automatic OCR indexing for newly saved images (off by default)
   - Recognition language set shared by image search indexing and Paste as Plain Text
   - Explanation that recognition is on-device and does not process existing images
6. **Permissions**
   - Accessibility permission status and a button that opens System Settings
   - Explanation that the permission is used for automatic paste and Preview
     window-close detection during image editing

### 7.2 Macro Management

- A dedicated view supports Macro registration, reordering, editing, test runs, and confirmed removal.
- The Macro list shows a compact row per Macro with its name, source type and interpreter (or script file name), and shortcut. Script code appears only while the row's editor is expanded; newly added Macros start expanded, and existing Macros start collapsed.
- Each Macro has a six-dot drag handle on the left. Dragging it past another row's vertical midpoint reorders the list interactively; visible up/down buttons are not used. VoiceOver exposes Move up / Move down actions on the handle. The displayed order is used consistently by Macro pickers and is persisted as the stable order in the canonical configuration.
- While the handle is held, the dragged row has an accent-tinted background and outline, and the handle uses the accent color. The highlight clears when the gesture ends or is cancelled.
- New Macros start as editable inline-shell examples; file-backed scripts can be selected in the editor.
- The source picker also offers `JavaScript (JXA)`. Its editor exposes only
  `main(clipboardContentString)`, has no interpreter control, and explains that it runs
  with `/usr/bin/osascript`, has no Node.js APIs, uses user permissions, and accepts text only.
- When the selected input is an image, JavaScript (JXA) remains in Macro menus and pickers
  with an unavailable-for-image-input reason and cannot be selected.
- Registration and script changes require the existing trust confirmation and fingerprint capture flow.
- Each Macro stores a reusable text test case used only by Test Run, allowing scripts to be tested without changing or selecting clipboard history. The test input is saved automatically with the Macro. Test Run uses that fixed text with the same execution environment used by the main window and opens a debug console with exit status, stdout, stderr, environment variables, and a size-bounded transformed-output preview; it does not update the pasteboard or switch applications. Copy Report uses the app's monitored pasteboard boundary so the report is not re-added to history.
- Macro timeout, failure behavior, and fingerprint verification are configured in this view because they apply to script execution rather than general app behavior.
- Each expanded Macro has an **Override global timeout** toggle and a seconds stepper (1–300). Changes are saved automatically. When disabled, both normal execution and Test Run use the current global timeout; enabling it starts with the current global value and keeps that Macro's value independent of later global changes.

### 7.3 Canonical Configuration

- App Settings displays the resolved canonical configuration path and its source: E2E isolation, `CLIPBOARD_MANAGER_CONFIG_PATH`, a persistent GUI-selected custom location, `XDG_CONFIG_HOME`, or the default `~/.config` location. It provides actions to reveal the file in Finder, change and reload from another `config.json`, or reset the local custom location. It does not duplicate Finder's editor-opening behavior or provide a reload-only action.
- Change and Reload Config uses an open panel that accepts either an existing `config.json` or a folder where a new one should be created; it must not show a save-panel replacement warning. Choosing a missing file writes the current normalized configuration before persisting the local path, then presents Restart Now and Later actions. Choosing an existing file validates it and asks whether to replace the current ClipboardManager settings with the found file and restart, without overwriting either configuration file. Reset likewise confirms and restarts automatically. Choosing Later leaves the new path visibly pending until the next restart; old files are never deleted automatically.
- `CLIPBOARD_MANAGER_CONFIG_PATH` disables GUI location changes because the environment has higher precedence. The GUI-selected path itself is local bootstrap metadata and is excluded from the canonical JSON.
- Invalid explicit paths display the validation error and leave configuration synchronization disabled; the app does not silently switch to XDG or the default file.
- Settings and Macro changes update that file automatically. External file replacements, including Git checkouts, are monitored and validated before being applied.
- The configuration contains application settings, Macro settings, explicit stable Macro order, inline code, and each Macro's Test Input. Clipboard history, macOS permissions, debug results, and local Macro trust fingerprints are excluded.
- File-backed Macros include only their external script path. The script content and its dependencies are not copied.
- Invalid external changes do not alter live settings or get overwritten. External changes wait while a Macro editor contains unsaved changes.

## 8. Menu Bar Icon Menu

- Clicking the menu bar icon shows a small menu:
  - Show Clipboard History (same as hotkey)
  - Settings…
  - About
  - Quit
- Left-click on the menu bar icon invokes "Show Clipboard History" directly (most frequent action). Right-click or Option-click shows the menu above.

## 9. Keyboard Shortcuts

| Shortcut | Action |
|---|---|
| Global hotkey | Show/hide history window |
| `Esc` | Clear search / close window |
| `↑` / `↓` | Move focus in list |
| `Enter` | Paste |
| `Cmd+V` (in target app) | Paste from pasteboard |
| `Cmd+S` (with an image selected in history) | Choose a filename and location for a copy of the image |
| `Cmd+S` (in text editor) | Save text edit as a new history entry |
| `Cmd+S` (in Preview) | Save image edit (no filename dialog) |

## 10. First-Run Experience

- On first launch, request Accessibility permission via a dialog with an "Open System Settings" button.
- Explain that the permission is recommended for instant detection when closing the Preview window during image editing; without it, completion detection falls back to Preview app termination, while a 5-minute idle timeout preserves the working file and stops monitoring.
- The app remains usable without the permission, but image edit detection is delayed.

## 11. UI Requirements Not Covered Here

Detailed visual specs (exact colors, font sizes, padding, etc.) are implementation details and belong in `docs/design-implementation.md`. This document defines only the user-facing structure and behavior.
