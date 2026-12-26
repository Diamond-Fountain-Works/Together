# Together React interface

The Apple and Android clients share one offline document. See the [page inventory and migration plan](../../docs/architecture/React迁移与回退.md) for platform coverage and rollback. Returning users skip first setup.

## Build and test

From this directory, use Node 22.19 or later and npm.

```sh
npm ci
npm run dev
npm run bundle:apple
npx playwright-core install chromium
npm test
```

Set `TOGETHER_CHROMIUM` to an existing Chromium executable to reuse it. The standalone HTML in `dist` supports sliding, choosing a role and replaying via Back. Only the embedded version offers Continue. The Apple host supplies `window.togetherSetup` and Android supplies `TogetherAndroid.initial()`. The optional screen is a JSON projection of the visible data. Setup posts the chosen role. Workspace screens post page-specific commands to their native owners. Use synthetic data in tests only.

After a UI or catalog change, run `npm run bundle:apple`. Despite the historical script name, both Xcode targets and the Android assets source set use `apps/apple/macOS/Sources/TogetherApp/Web/TogetherWelcome.html`. Include this resource with its corresponding sources. No server is needed. The headless tests compare packaged bytes and exercise the bridges using local fixtures. Set `TOGETHER_PREVIEW` to an existing directory to capture sample screens.

## Interaction

The Liquid Glass sources under `src/components/liquid-glass` come from bilalgursen/liquid-glass commit `eb79ea775ff7f099145a2731c4468dc756337fbf` in the DFW skill. The slide reads the release coordinate on pointerup because WebView can coalesce the last movement under load. Keep the upstream copyright headers and LiquidGlass-LICENSE.txt. The host uses the original slide, pull and centered sweep. The success glyph is a CSS mask on the original check slot. Recheck that slot, the endpoint, the focus path and the no-WebGL path when upgrading.

Drag the thumb to the right, press End or hold Enter or Space. The original slide also accepts a fast flick past halfway. Welcome and sealed gifts use SlideToOpen. Welcome navigates to role selection and the Apple app saves the choice after Continue. For gifts, the host receives one open command for the active envelope after the ripple starts. Closing or replacing the envelope cancels the pending handoff. Reduced motion skips the sweep. Without WebGL2 the gift uses a CSS ring. Where View Transitions are missing but WebGL2 works, LegacyWave reuses the upstream wave renderer.

Use Action for labeled commands, GlassTabs for mutually exclusive page choices, and ConfirmAction for destructive row actions. Keep the primary action within reach on a 320 × 568 viewport. Check cancellation, keyboard access, focus recovery, long labels and unavailable actions.

Typography follows [Cuvii](https://cuvii.dev/notes/zh/typography/). The bundled variable Inter font covers Latin. System fonts provide CJK glyphs. Limit reading lines to 65ch or 40ic for Chinese, opt into mixed-script spacing where supported, and use tabular figures for financial amounts and counters. Preserve user text at input and submission.

## Navigation and history

The main sections share one WebView. Apple sends a shell and content object. Android attaches the shell to the current screen. WorkspaceController normalizes those shapes and the host checks the active section on every command. Lucide supplies the navigation icons. The bundle includes its license. Each sheet owns its own command handler.

On narrow screens the first four destinations stay at the bottom. Connection and Settings use the top bar. Up to 480 CSS pixels wide, Plans, Wishes and Finances put both links in More beside the create button. The search icon on Plans reveals a focused field. Escape clears the query and moves focus back. A nonempty search remains visible across filter changes. Finance filters summarize active choices when collapsed. DateField mounts a single original GlassDateReel on demand and keeps the value in its editor. Reuse the original GlassTabs for the task and finance filters. The sealed gift page receives only display labels and an ID. Load media in the platform viewer after a matching open command. Test these flows with `node --test tests/navigation.mjs`.

The static field in `src/brand` uses the DFW Game Manager SVG fallback without its animation. The wordmark uses Afterglow. Bundle both accompanying notices and the upstream Liquid Glass license for offline use. The original DFW artwork requires written permission for commercial use.

## Finance forms

FinanceEditor consumes the same page contract on both platforms. The host owns the original record, permissions, amounts, allocations and writes. Commands must include the active sheet token. Currency search filters locally. Selecting a different currency restores its own in-memory quote and amount. The native preview echoes a revision so an older response cannot replace a newer amount. The card editor has an independent save action and returns to the pending cycle settings. Disabled WebGL2 leaves a visible CSS state on the original switch and checkbox.

Run `node --test tests/finance.mjs` for compact and dark layouts. The WebKit test `financeEditorOfflineWebKitSavesOneDeposit` exercises the offline bridge against a disposable SQLite store. The Chromium suite uses one test file at a time to avoid competing software WebGL contexts.
