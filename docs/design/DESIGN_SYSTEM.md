# Together Design Language — Shuffles Like a Dream

## Contract

The same React screens serve macOS, iOS and Android. Make the current action and its result easy to recognize. Use the platform for file selection, permissions, media handling and identity checks.

## Tokens

Shared colors and typography live in `apps/web/src/welcome.css` and `typography.css`. `Workspace.css` defines layout. Native media controls follow the platform theme.

Align headings, fields and rows with the page gutter. Use semantic text colors, rounded titles and tabular amounts. Long user content wraps or scrolls.

Reserve glass for interactive controls. Keep text, profiles, ledger entries and long lists on the page. Avoid overlapping glass layers and static halos.

## Hierarchy and copy

Give each screen one title and one primary action. Show real counts or a useful empty state. Hide the upcoming summary when empty.

Follow UI_COPY for categories, budgets, approval and audit. Preserve user text in full. Reserve emotional copy for gifts and approved personal interactions.

## Motion

Keep ordinary button feedback local. Restore focus when menus close. Respect reduced motion, including when WebGL2 is unavailable.

Plans has Pending and Completed filters. Pending includes all unfinished tasks ordered by due date, with undated tasks last. Keep future tasks unavailable for early completion. Command + N and New Task open the same editor. Wishes has one creation action.

Keep text, photos and audio out of the sealed letter and its accessibility tree. Audio plays only on request. Mark a received letter as opened after its own slide completes.

## Desktop behavior

Pointer and keyboard first. Native menus expose Send Love Gift (Cmd+Shift+L) and History. Native file/save panels handle import/export. Controls with no possible behavior are disabled with a clear status, not clickable marketing placeholders. Sheets have a clear closing action; only incomplete Initial Setup intentionally requires completion. Long media/editor/release content must scroll with reachable actions.

## Review evidence

Run copy audit, applicable build/business/server/UI tests and screenshot capture. Capture a deterministic case matrix at 1100×760 pt, zh-Hans/zh_CN, fixed injected date, explicit light/dark, and isolated data. Separate empty, populated, disconnected and reduced-motion cases. Missing Our Story is tracked as NOT IMPLEMENTED, not replaced with a screenshot of a fake page.

New screenshots go to candidates. Only a human approval tied to the reviewed image hash may update approved baselines. Obvious layout/content drift fails comparison; smaller differences require location-specific review. Font/OS/render changes must be investigated, not blanket-approved. Record actual SDK, scale, language and fixture manifest.

## Our Finances

Use GlassTabs for United Reserves, Expenses and Recurring Bills. Offer one create action per tab. Keep cycles and payment tools in settings. Distinguish book balance, reconciled balance and provisional shared spending. Each currency retains its own draft during editing. Currency search and date controls support keyboard and pointer input.

### Native capture scope

Window screenshots cover ordinary pages. For native sheets or popovers that extend outside a compact parent, capture that complete owned element; do not use a clipped parent image as evidence of complete controls. Record frame/scope and keep this distinct from app behavior assertions. Only a human can approve the resulting exact image hashes.

## Universal change history

Open change history in a sheet with one domain filter. Show who changed each record, where the change came from and the before and after values. Keep superseded changes in history and omit them from banners. Review only the visible page. Use creation and deletion metadata for gifts. View opens the existing editor or detail.

The shared device page shows the comparison code, fingerprint and verification controls. Require explicit authorization or revocation. Keep the list scrollable and Close within reach.

## Platform availability

Use the same business actions on macOS 11+, iOS and iPadOS 15+ and supported Android devices. Preserve originals during media selection and export. Test screen-reader labels, keyboard focus, font scaling and reduced motion on each platform.

On phones with a Home button, keep editor actions reachable above the keyboard. Account for the safe area on newer phones. Verify compact portrait and short landscape layouts. Check fallbacks with WebGL2 unavailable.

Keep Apple and Android screenshot baselines separate. Verify both languages and both appearances on narrow and wide screens. Build success alone cannot establish visual approval.

## Language menu

Use one globe button in Settings. Show both languages and the current selection when open. Provide a localized accessible name and keyboard activation.

## Shared React screens on Apple and Android

The welcome and role screens use the [bundled React entry](../../apps/web/README.md). Keep the warm ivory and rose palette. The single slide collapses to a pink heart, then reveals the role choices from its endpoint. Reduced motion skips the wave. Use this gesture only for entering setup and opening a sealed gift. Pairing and financial actions have separate confirmations. Continue opens the React profile step. Keep the user's name while the system photo picker is open.

The main navigation uses a vertical sidebar at 720 CSS pixels and wider. Below that width keep Home, Plans, Wishes and Finances at the bottom with Connection and Settings in the top bar. At 480 CSS pixels or less on Plans, Wishes and Finances, move these two destinations into More. Keep creation beside the page title. Use a single pending entry on Home with upcoming tasks underneath. Use flat rows with space between groups and disclose device identifiers on demand. Pairing confirmation always exposes the verification code and fingerprint.

The workspace uses warm ivory or charcoal. Place real avatars and names directly on the page. Keep initials flat and neutral. An unpaired person can open Connection from Home. Use a small rose heart between two profiles. Keep profile content, long forms, task rows and ledger entries on a plain surface. GlassTabBar changes destinations on phones. GlassTabs selects one of a few short alternatives. Related commands share a GlassButtonGroup, while short row menus use GlassDropdownMenu and grouped commands use GlassMenu. Offline mode takes effect immediately with a Switch. Use Checkbox for draft flags and verification. Use the same rounded title on Home and Welcome. The settings globe stays in Settings. Show the gift envelope before loading private content. Keep the current page filter when opening history and require confirmation before removal.

See [platform coverage and rollback](../architecture/React迁移与回退.md). Commands use local feedback. Keep the action name visible for creation and provide a 44 CSS pixel target in compact layouts. Cancel and save remain visible as editor fields scroll. The confirmation for a destructive list command names the affected record. A canceled dialog sends no command. Keep currency digits aligned and use platform CJK glyphs alongside bundled Inter. Test at 320 × 568, 375 × 667 and short landscape widths.
