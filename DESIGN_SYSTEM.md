# Histae design system

[Documentation](README.md#documentation)

## Identity and shared components

Use the website's open-book logo, night-blue surfaces, lavender/apricot accents and serif headings.
Take colors and dimensions from [HistaeTokens](lib/core/theme/histae_tokens.dart) and the
[theme](lib/app/theme.dart). Screen backgrounds stay solid during tab transitions.

Inter is used for body text and controls; Source Serif 4 for headings. Respect both font licenses:
[Inter](assets/fonts/inter/OFL.txt), [Source Serif 4](assets/fonts/source_serif_4/OFL.txt).
Panels use the shared radius and a thin border. Primary actions use the coral-to-lavender
gradient and dark text. Secondary outlined actions use the same surface as cards.

Use [`HistaeButton`](lib/core/widgets/histae_button.dart) for standard actions. Keep row and wrap
gaps explicit. Toolbars, steppers and offer selectors use compact controls.

The [book SVG](assets/branding/histae-logo.svg) is the logo. The Histae wordmark is optional.
[`AppOpening`](lib/app/app_opening.dart) reveals the letters from **H.**, then the book.
Reduced motion skips the animation. Suspension finishes it without resetting app state.
Launcher icons follow platform padding, including Android adaptive and monochrome layers.
See the [iOS launch assets](ios/Runner/Assets.xcassets/LaunchImage.imageset/README.md).

To regenerate the assets with the [Node.js and Sharp script](tool/generate_brand_assets.cjs), supply the
approved `symbole.svg`, `logo-sombre.svg` and `logo-clair.svg` sources in
`pictures/logos/nouvelle-da/02-les-pages/`. The `--site <path>` option also exports website assets.

## Spacing

Reuse `pagePadding` and `panelPadding`. Reading, offer and balance panels can use page insets.
Use compact content spacing for consent and balance controls.

Count the vertical spacing already reserved by cards and standard buttons when adding gaps.
Put the spacing around standalone photos in their parent. Keep compact control geometry,
reading line height, touch targets and system insets independent of page spacing.

## Copy and screen hierarchy

Use concrete, welcoming language and address people formally in French. Describe actions in the
user's terms and show uncertainty until the server confirms the outcome. Preserve personal text.
See the [product flows](resume.md) for action availability and interactions.

- **Feed** prioritizes long profiles and keeps the reading bar visible. Require a deliberate
  upward gesture to pass at the end of a biography. Keep commercial buttons outside profile cards.
- **Matches** shows conversations before the compact credits disclosure. Place unread counts
  beneath the row arrow and give unknown balances a distinct state.
- **Chat** places receipts and pending dots below the latest sent or read message, at the right edge.
  Tapping briefly reveals the date above the bubble and preserves text selection.
- **Profile** groups introduction, answers, preview, pause and settings. Show Premium for Free,
  subscription management for paid users, with a neutral loading state. The account UUID belongs
  only here. Help follows the other settings entries.
- **Photos** lists Take a photo before Choose a photo. Photo feedback reflects availability.
- **Privacy** keeps optional switches separate from terms and privacy acknowledgements. Use
  disclosures for explanations and request history.

## Forms and navigation

Reuse [`PreferenceField`](lib/core/widgets/preference_field.dart) and sliders for registration
and saved preferences. Use full-size headings and adjacent value badges. Disable steppers at bounds.
On saved preferences, keep Save visible and enable it when values change. Onboarding keeps its
continuation available.

Use [`BirthdateField`](lib/features/profile/presentation/birthdate_field.dart) for registration
and profile creation. On an existing profile, show first name, birthdate and sex as plain label
and value text. Keep the biography editable and route identity corrections through privacy requests.
At the biography limit, use a coral outline and a glow that respects reduced motion. Keep the full
draft and disable Save until it fits the API limit.

The [main navigation bar](lib/app/main_navigation_bar.dart) uses a translucent surface and
blurs the content scrolling behind it. Keep the final item in each list clear of the bar.
Use the wordmark color for the selected icon and label. Feed is the initial center tab.
Require a deliberate horizontal drag to preserve vertical reading. Detail carousels keep their
own gestures.

Space subscription cards, reveal neighboring offers and use the action gradient for the selected
control. Provide previous and next controls with a localized position label. Adapt the height to
the selected card and text size.

The [Aa controls](lib/features/reading/presentation/reading_settings_sheet.dart) apply to profile
prose and preserve system text scaling. Preview and reset preserve the current profile, and the
sheet pauses its reading delay.

Keep touch targets at least 48 px and respect system text scaling. Preserve focus, disabled
states, semantics and scrolling on small screens, with keyboard insets and at 200% text. Follow the
[visual preview checks](docs/development.md#visual-previews).
