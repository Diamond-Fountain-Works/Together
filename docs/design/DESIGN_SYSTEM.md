# Together Design Language — Shuffles Like a Dream

## Contract

Native macOS, Soft / Dreamy / Fluid / Refined. The design must help users recognize state and act; decorative quality is not an acceptance argument. One system applies to Home, Plans, Wishes, Our Finances, menu-driven Love Gifts and Settings. Our Story and Time Capsule inherit this contract when implemented; this document does not declare them implemented.

## Tokens

`apps/apple/macOS/Sources/TogetherApp/DesignSystem/TogetherTheme.swift` is the code authority. Warm Ivory detail background (light: #FBF7F0); dark warm charcoal (#1B181A). Soft Rose accent (RGB 0.77, 0.40, 0.47). Primary/secondary/tertiary text and ordinary surfaces use semantic system colors. Muted Gray is a semantic secondary tone, not a hardcoded low-contrast text color.

Spacing scale: 4, 8, 12, 16, 20, 24, 30 pt. Page inset 30 pt, form/sheet inset 26–32 pt, ordinary card inset 20 pt, ordinary card radius 16 pt, input/media preview radius 12 pt. Native controls retain native metrics. Page heading 30 pt semibold rounded, section heading system headline, body system body, status caption. Do not invent per-page fonts, shadows, radii or spacing scales.

Ordinary cards use a subtle system surface and one faint border, not glass on every surface. Materials/glass are reserved for native chrome, a limited modal/footer treatment, or the gift interaction. No full-page pink gradients; no opaque sidebar painting. Use the native flat sidebar and standard selection.

## Hierarchy and copy

One page title, relevant content, one clear primary action. Avoid duplicate brand/welcome banners and prose under ordinary page titles. Cards present real counts, actual records or an actionable empty state. Hide Home Upcoming content when there are no upcoming tasks. Do not turn an empty page into motivational copy.

Follow UI_COPY for categories, budgets, approval and audit. User text is data: display it faithfully; never shorten or rewrite it for aesthetic reasons. Long user content scrolls/wraps. Emotional copy belongs to gifts and specifically approved emotional interactions.

## Motion

Ordinary navigation/list changes favor opacity plus at most 12 pt movement. Motion tokens: Quick 180ms, Standard 280ms, Expressive 420ms; standard spring damping 0.9. Plans and Wishes use vertically stacked native sidebar rows; switching content moves at most 8pt. Task filters use a native segmented Picker and short list fades without large transitions. No permanent animation, particles, random rearrangement or large page bounces. Matched geometry, where used, must preserve recognizability and never block clicks or database commits. Task editing uses native sheets without cross-window geometry matching.

Sidebar: Home / Plans / Wishes / Our Finances, in that vertical order, with Connection / Settings anchored at the bottom. Do not add a second horizontal Tasks / Wishes switch. Plans owns one task workspace/editor and exactly two filters on Mac and Android: Pending / Completed. Pending includes all unfinished tasks, ordered by due date with undated tasks last; future availability still disables premature completion. No separate Upcoming filter. Pending exposes the primary New Task; Completed does not duplicate it. Native Command + N calls the same editor. Wishes keeps one Add Wishes action and dated ledger details. Home's dated summary opens Pending; no empty Upcoming section or duplicated workspace.

Gift Reveal may use a continuous envelope expansion and sequenced appearance of actual content. Its sealed state must not render private text, audio or photo in either pixels or accessibility. Audio never autoplay. Reduce Motion uses no movement or weaker fades; fixed-time snapshot fixtures disable nondeterministic motion without disabling real business actions.

## Desktop behavior

Pointer and keyboard first. Native menus expose Send Love Gift (Cmd+Shift+L) and History. Native file/save panels handle import/export. Controls with no possible behavior are disabled with a clear status, not clickable marketing placeholders. Sheets have a clear closing action; only incomplete Initial Setup intentionally requires completion. Long media/editor/release content must scroll with reachable actions.

## Review evidence

Run copy audit, applicable build/business/server/UI tests and screenshot capture. Capture a deterministic case matrix at 1100×760 pt, zh-Hans/zh_CN, fixed injected date, explicit light/dark, and isolated data. Separate empty, populated, disconnected and reduced-motion cases. Missing Our Story is tracked as NOT IMPLEMENTED, not replaced with a screenshot of a fake page.

New screenshots go to candidates. Only a human approval tied to the reviewed image hash may update approved baselines. Obvious layout/content drift fails comparison; smaller differences require location-specific review. Font/OS/render changes must be investigated, not blanket-approved. Record actual SDK, scale, language and fixture manifest.

## Our Finances 0.2.1

Exactly three native segmented tabs: United Reserves, Expenses and Recurring Bills. Cycles and payment-tool profiles live in a settings sheet. One context-sensitive primary create action per tab. No bank-connected, approval, debt or AA page. Use monospaced amount digits and semantic negative/pending states; values always come from the ledger. Distinguish book balance, reconciled balance and provisional shared spending; do not imply bank verification. Compact windows may put tabs below the title. Category chips wrap. The searchable currency/day wheels accept pointer, scroll and arrow keys, with native focus; changing currency clears unsettled inputs. Ordinary transitions use Standard 280ms or reduced motion. Reminders and remote-change banners do not present blocking sheets. Cards share existing TogetherCard tokens.

### Native capture scope

Window screenshots cover ordinary pages. For native sheets or popovers that extend outside a compact parent, capture that complete owned element; do not use a clipped parent image as evidence of complete controls. Record frame/scope and keep this distinct from app behavior assertions. Only a human can approve the resulting exact image hashes.

## Universal change history

Use a native menu-driven sheet with one domain filter and concise rows. Show actual actor/device origin and before/after business values; superseded changes stay labelled in history and do not create new-change banners. Gift review uses creation/deletion metadata only, preserving sealed content. Clicking View reuses the existing domain editor/detail. No extra sidebar, persistent welcome panel, approval workflow or technical hash/clock labels. New candidates require human review; legacy approved images are not automatically replaced.

Device management uses the existing native sheet/card typography, fixed identity comparison code, a scrollable body and a pinned Close footer. Grant/revoke controls are functional, with explicit confirmation; no celebratory banner or new navigation section is added. Light/dark/Reduce Motion screenshots remain candidates until actual desktop capture and human approval.

## Android Phase A

Use native Jetpack Compose Material controls with the same ivory (#FBF7F0), warm charcoal (#1B181A), soft rose, 4/8/12/16/20/24 spacing and 12/16dp shapes. One shared state/domain system serves phone drawer navigation and ≥600dp tablet rail. Keep system font scaling, scrolling editors, reachable dismiss actions and system animation scale support. No fake Wishes/Finances/Gift/Story pages. Initial candidates require human review; macOS approved images are not Android baselines.

## Android Phase B business surfaces

Phone drawer / ≥600dp rail use Home, Our Plans, Wishes, Our Finances, Connection and Settings with one state/domain layer. Finances has exactly three tabs; Gift send/history are overflow actions, not destinations or permanent Home cards. Forms scroll inside a bounded native dialog with pinned close/save actions. Original media uses independent previews; sealing hides private content and semantics until explicit opening. Use system font scaling and animation duration scale, including zero-duration transitions; ordinary task inserts use small native item movement. Android candidates require human review and never replace Apple baselines.

## Language menu

Settings places one globe at the trailing edge of its title row. Its closed state
shows the icon only; opening it reveals the two language choices and current
selection. Keep it out of navigation rows. Native menu, keyboard activation and
localized accessibility labels share the existing control metrics. Both languages
must remain usable at compact window sizes and in light/dark appearances.


## Platform availability

The same tokens and business views serve macOS11+ and iOS/iPadOS15+. Modern
controls are availability-gated: older systems use native equivalents with the
same actions, reachable sheets and semantic contrast. No absent API may be
replaced with a decorative dead button. Compact phones use a menu; regular iPads
use a split layout. UIKit file pickers and user-initiated media export preserve
original files. Permission dialogs do not suspend an active connection; only
backgrounding does. Reduce Motion and system accessibility remain independent
of the fallback. Android keeps its common phone/tablet domain implementation.

A successful generic device build is not visual approval. Old-system, phone,
tablet, dark-mode and accessibility captures remain candidates until reviewed.

## iPhone client layout

iPhone follows Android's six destinations through a native SwiftUI drawer, with
a single inline page title and context action plus overflow. Do not paint an
Android imitation system bar or add more tabs. Regular iPads use a split view;
landscape iPhones keep phone navigation. Compact forms reflow vertically, preserve
44pt targets and scroll above the keyboard; their dismiss/save actions remain
reachable. Currency/day controls use native wheels. Finances has exactly three
horizontally scrollable full-label tabs so English labels need not truncate.
System accessibility text size may replace dense segments with native menus.

Settings alone owns its globe language control. Gift content stays absent from
the sealed accessibility/pixel tree, and unread received history shows an unopened
marker until explicit reveal. Gift buttons may join the scrolling content on a
short landscape phone. Photos use a system source choice; originals are not
re-encoded by the picker. New device screenshots remain candidates; a generic
compile or source review cannot approve visual behavior.

## Shared React screens on Apple and Android

The welcome and role screens use the [bundled React entry](../../apps/web/README.md). Keep the warm ivory and rose palette. The single slide collapses to a pink heart, then reveals the role choices from its endpoint. Reduced motion skips the wave. This gesture advances setup only. It never grants trust, creates a pairing or confirms a financial action. Continue opens the React profile step. Keep the user's name while the system photo picker is open.

The main navigation uses a vertical sidebar at 720 CSS pixels and wider. Below that width keep Home, Plans, Wishes and Finances at the bottom with Connection and Settings in the top bar. At 480 CSS pixels or less on Plans, Wishes and Finances, move these two destinations into More. Keep creation beside the page title. Use a single pending entry on Home with upcoming tasks underneath. Use flat rows with separators and disclose device identifiers on demand. Pairing confirmation always exposes the verification code and fingerprint.

Use the Game Manager static field in the main workspace. Dark mode uses blue, mint and a rose heart. Light mode keeps warm ivory and rose. Reserve Afterglow for the Together wordmark. The settings globe stays in Settings. Show the gift envelope before loading private content. Keep the current page filter when opening history and require confirmation before removal.

See [platform coverage and rollback](../architecture/React迁移与回退.md). Commands use local feedback. Keep the action name visible for creation and provide a 44 CSS pixel target in compact layouts. Cancel and save remain visible as editor fields scroll. The confirmation for a destructive list command names the affected record. A canceled dialog sends no command. Keep currency digits aligned and use platform CJK glyphs alongside bundled Inter. Test at 320 × 568, 375 × 667 and short landscape widths.
