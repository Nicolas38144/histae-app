# Histae design system

[Documentation](README.md#documentation)

## Theme and components

Histae pairs an open-book mark and night-blue surfaces with apricot and lavender accents. Inter is used
for controls and body text. Source Serif 4 is used for headings. Read colors, spacing and radii from
[HistaeTokens](lib/core/theme/histae_tokens.dart) and the [app theme](lib/app/theme.dart). Font
attributions are listed in [third-party notices](THIRD_PARTY_NOTICES.md#fonts-and-sdks).

Use [HistaeButton](lib/core/widgets/histae_button.dart) for standard actions. Primary actions use the
coral-to-lavender gradient and dark text. Secondary outlined actions use the same surface as panels,
with a thin border. Use the existing compact controls for toolbars, steppers and offer selectors. Reuse
`pagePadding` and `panelPadding`, accounting for the internal space already reserved by cards and
buttons when setting gaps.

The [bottom bar](lib/app/main_navigation_bar.dart) uses a translucent gradient and a light backdrop
blur. The selected tab uses the wordmark color for its filled icon and stronger label, without a
circular indicator. Keep enough bottom inset for the last item to scroll clear of the bar. Vertical
reading and interactive sliders should remain usable when horizontal tab paging is available.

## Layout and interaction

Reuse [PreferenceField](lib/core/widgets/preference_field.dart) for preference controls and
[BirthdateField](lib/features/profile/presentation/birthdate_field.dart) where a birthdate can be
entered. Keep form errors close to the fields. Editing an existing profile presents identity as
read-only and links corrections to the privacy flow. Preserve the biography draft when it exceeds the
allowed length and disable saving until it fits.

The [reading settings sheet](lib/features/reading/presentation/reading_settings_sheet.dart) changes
profile prose while preserving system text scaling. Preview and reset keep the current profile visible.
Keep long bios readable, maintain the visibility of the reading indicator, and leave the equivalent
buttons available for like and pass.

Use clear labels and localized accessibility copy. French UI copy addresses users formally. Aim for 48
logical pixel touch targets, visible focus, and layouts that work with the keyboard, system insets and
200% text scaling. Keep reduced-motion behavior when changing animations. Verify with
[visual previews](docs/development.md#visual-previews).

## Brand assets

The Flutter header uses the [book mark](assets/branding/histae-logo.svg) alongside the wordmark.
[AppOpening](lib/app/app_opening.dart) reveals the lettering and the book on startup. Reduced motion
skips the sequence. Android launcher assets include adaptive and monochrome layers. iOS has separate
[native launch images](ios/Runner/Assets.xcassets/LaunchImage.imageset/README.md).

The checked-in assets are sufficient for normal builds. If the source art changes, place the approved
`symbole.svg`, `logo-sombre.svg` and `logo-clair.svg` under `pictures/logos/nouvelle-da/02-les-pages/`.
Run `node tool/generate_brand_assets.cjs` with Sharp available on Node's module path and review the
generated app assets. The iOS launch images have their own asset catalog.
