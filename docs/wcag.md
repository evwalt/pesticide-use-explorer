# Web Content Accessibility Guidelines 2.1 Level AA Review

The review covers the full-year explorer, filtered results, and empty results. The matrix uses the [Web Content Accessibility Guidelines (WCAG) 2.1 recommendation](https://www.w3.org/TR/WCAG21/). Conformance remains pending browser and assistive-technology acceptance.

Run `npm run audit:accessibility` with the app running. The automated review used axe-core 4.10.3 in jsdom and found no violations in any of the three returned pages. The same run checked the county table against the map data and computed contrast for the authored text and control palette. The lowest tested normal text contrast was 6.94:1, and the select outline measured 3.62:1 against white. The audit writes detailed evidence to `data/accessibility.json`. jsdom checks document semantics. Use the browser audit and manual checks for displayed layout, focus, and assistive technology.

| Criterion | Level | Implementation | Check and Status |
| --- | --- | --- | --- |
| 1.1.1 Non-text Content | A | Hide the supplemental map from assistive technology. Provide the same county quantities in a labeled table beside it. | Map and table data parity checked automatically. VoiceOver table navigation manual check pending. |
| 1.2.1 Audio-only and Video-only (Prerecorded) | A | The explorer presents text, tables, and a static map. | Source inspection. Not applicable. |
| 1.2.2 Captions (Prerecorded) | A | The explorer has no prerecorded media. | Source inspection. Not applicable. |
| 1.2.3 Audio Description or Media Alternative (Prerecorded) | A | The explorer has no prerecorded media. | Source inspection. Not applicable. |
| 1.2.4 Captions (Live) | AA | The explorer has no live media. | Source inspection. Not applicable. |
| 1.2.5 Audio Description (Prerecorded) | AA | The explorer has no prerecorded video. | Source inspection. Not applicable. |
| 1.3.1 Info and Relationships | A | Semantic headings, landmarks, table captions, scoped table headers, and explicit filter labels. | axe and markup review completed. VoiceOver table header and form associations manual check pending. |
| 1.3.2 Meaningful Sequence | A | Source order follows filters, summary, map, totals, and ingredient rankings at all widths. | Source order reviewed. VoiceOver reading order manual check pending. |
| 1.3.3 Sensory Characteristics | A | Instructions refer to named filters and the county table. | Copy inspected for references that depend on position, shape, sound, or color. |
| 1.3.4 Orientation | AA | Responsive grid has no orientation lock. | Styles reviewed. Portrait and landscape manual check pending. |
| 1.3.5 Identify Input Purpose | AA | Filters select public data categories. Personal data entry is outside the form. | Form inputs inspected. Not applicable. |
| 1.4.1 Use of Color | A | Text labels all controls and gives exact quantities. The table exposes data availability directly. | Map and table data parity checked automatically. |
| 1.4.2 Audio Control | A | The explorer has no audio. | Source inspection. Not applicable. |
| 1.4.3 Contrast (Minimum) | AA | Text, links, labels, and buttons use dark colors on light backgrounds or light text on dark backgrounds. | Authored color ratios passed. Browser state and computed contrast manual check pending. |
| 1.4.4 Resize Text | AA | Text and content layout use relative units, wrapping, and responsive columns. | Styles reviewed. Resize to 200 percent and repeat filters. Manual check pending. |
| 1.4.5 Images of Text | AA | Titles, legends, labels, and values are rendered as text. | Markup inspected. |
| 1.4.10 Reflow | AA | Filters and result panels stack on narrow screens and table content wraps. | Styles reviewed. Verify at 320 CSS pixels and at 400 percent desktop zoom. Manual check pending. |
| 1.4.11 Non-text Contrast | AA | Select borders and focus outlines have contrasting edges. County quantities are available in the table. | Authored border and focus ratios passed. Native controls and states manual check pending. |
| 1.4.12 Text Spacing | AA | Content uses fluid heights and wrapping. | Styles reviewed. Apply WCAG text-spacing overrides and inspect all values. Manual check pending. |
| 1.4.13 Content on Hover or Focus | AA | Hover and focus styling add no tooltips or popovers. | CSS and map settings inspected. |
| 2.1.1 Keyboard | A | Native selects, button, links, and a table alternative to the supplemental map. | Control markup and axe checked. Complete the filter path with keyboard only. Manual check pending. |
| 2.1.2 No Keyboard Trap | A | Native controls and links follow document order. The map accepts no keyboard input. | Focusable markup inspected. Forward and reverse tab traversal manual check pending. |
| 2.1.4 Character Key Shortcuts | A | The app defines no character shortcuts. | Script inspection. Not applicable. |
| 2.2.1 Timing Adjustable | A | The filters impose no session or interaction deadline. | Source inspection. Not applicable. |
| 2.2.2 Pause, Stop, Hide | A | Tables are static and the map renders without animation. | Script and styles inspected for automatic motion or updates. |
| 2.3.1 Three Flashes or Below Threshold | A | The layout contains no flashing effects. | Script and styles inspected. |
| 2.4.1 Bypass Blocks | A | The first link jumps to the focusable main landmark. | Target and link checked automatically. Activation and VoiceOver landmark navigation manual check pending. |
| 2.4.2 Page Titled | A | Explorer and error pages have descriptive titles. | axe checked the explorer. Error template inspected. |
| 2.4.3 Focus Order | A | Tab order follows the document. The table jump moves focus to county totals. | Markup inspected. Keyboard and VoiceOver traversal manual check pending. |
| 2.4.4 Link Purpose (In Context) | A | Links name their destination or action and appear beside the relevant heading or form. | Copy and markup reviewed. |
| 2.4.5 Multiple Ways | AA | The explorer is a single public page with filters. The error template provides a return link. | Route structure reviewed. Not applicable. |
| 2.4.6 Headings and Labels | AA | Headings name each result panel and labels identify each filter. | axe and markup review completed. VoiceOver headings rotor manual check pending. |
| 2.4.7 Focus Visible | AA | Outlines and skip-link reveal styles distinguish the focused control. | Outline palette checked. Rendered focus on every control manual check pending. |
| 2.5.1 Pointer Gestures | A | Filtering and table navigation use single actions. The supplemental map is static. | Controls and map settings inspected. |
| 2.5.2 Pointer Cancellation | A | Links and buttons use native activation. The app binds no pointer-down action. | Markup and script inspected. |
| 2.5.3 Label in Name | A | Native labels and visible button and link text supply accessible names. | axe and label associations checked. |
| 2.5.4 Motion Actuation | A | The app uses no movement or device sensors as inputs. | Script inspection. Not applicable. |
| 3.1.1 Language of Page | A | Document language is English. | axe checked the document language. |
| 3.1.2 Language of Parts | AA | Interface text is English. Dataset values are proper names or technical terms. | Template and source field review. |
| 3.2.1 On Focus | A | Focus highlights controls without submitting or navigating. | Markup and script inspected. Keyboard flow manual check pending. |
| 3.2.2 On Input | A | Changing a filter leaves the page unchanged until Apply filters is activated. | Form and script reviewed. Keyboard flow manual check pending. |
| 3.2.3 Consistent Navigation | AA | Header, skip link, and source links use a shared layout. | Layout and program routes inspected. |
| 3.2.4 Consistent Identification | AA | Repeated controls retain their labels across filter states. | Default, filtered, and empty markup reviewed. |
| 3.3.1 Error Identification | A | Native choices restrict inputs. Invalid query-string values return a text error identifying the invalid filter inputs. | Invalid month returned HTTP 400. Empty results checked automatically. |
| 3.3.2 Labels or Instructions | A | Visible labels and default options describe the filter purpose. | axe and label associations checked. |
| 3.3.3 Error Suggestion | AA | The invalid-filter response directs users to the allowed choices and the month range. | Returned error path and validation source reviewed. |
| 3.3.4 Error Prevention (Legal, Financial, Data) | AA | Filters read public data. They do not submit transactions or change stored records. | Request method and query code inspected. Not applicable. |
| 4.1.1 Parsing | A | Razor generates semantic markup and unique control identifiers. The current WCAG 2.1 errata treats this criterion as satisfied for HTML. | Document structure and element identifiers reviewed. |
| 4.1.2 Name, Role, Value | A | Native controls expose their label, role, and selected value. The supplemental map is excluded from the accessibility tree. | axe checked static semantics. VoiceOver current values and changes manual check pending. |
| 4.1.3 Status Messages | AA | Filter submission performs full-page navigation. A map loading failure updates an existing status region. | Status markup reviewed. Make Leaflet unavailable and verify the VoiceOver announcement. Manual check pending. |

## Manual Verification

1. Run `npx playwright install chromium --only-shell` and `npm run audit:accessibility -- --browser` for a browser pass.
2. In Safari with VoiceOver, start on the skip link, submit filters by keyboard, and read row and column headings, results, and the empty message. Verify the map adds no focus stops.
3. Repeat with JavaScript disabled and with the Leaflet script blocked. Confirm the table remains available in both cases and VoiceOver announces the map error when the Leaflet script is blocked.
4. At narrow width, 200 percent text size, 400 percent full-page zoom, and with WCAG text-spacing overrides, verify labels, values, and focus indicators are visible and readable.
