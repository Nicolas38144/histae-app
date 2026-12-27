# Histae design system

Check each screen with the [four interface languages](lib/core/l10n/README.md) and
[device accessibility checks](docs/device-testing.md). For server-authored text use the
[legal reader](lib/features/consents/presentation/legal_reader.dart). Translate the navigation
and error states in the app. Preserve the document text and its returned language.

## Theme and components

The app pairs night-blue surfaces with apricot and lavender accents. The theme uses Inter for controls
and body text and Source Serif 4 for headings. Start with the [app theme](lib/app/theme.dart) and
[HistaeTokens](lib/core/theme/histae_tokens.dart) when changing colors, spacing or corners. Font
attributions are in [third-party notices](THIRD_PARTY_NOTICES.md#fonts-and-sdks).

Use [HistaeButton](lib/core/widgets/histae_button.dart) for standard actions. The gradient with dark
text marks the main action. An outlined button shares the panel surface and works for secondary
actions. Toolbar, stepper and offer controls already have compact components. When setting gaps around
cards or buttons, check the padding they already include. `pagePadding` and `panelPadding` are good
starting points for the surrounding layout.

The [bottom bar](lib/app/main_navigation_bar.dart) uses a translucent gradient and a light backdrop
blur. The selected tab uses the wordmark color, a filled icon and stronger label. When a screen scrolls
behind the bar, check that its last item can scroll fully into view. Test vertical reading and sliders
alongside the horizontal gesture for switching tabs.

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

Give controls clear labels and translate their accessibility text. French UI copy addresses users
with *vous*. Check that touch targets are around 48 logical pixels, focus is visible, and the layout
works with the keyboard, system insets and 200% text scaling. Try reduced motion when editing an
animation. Use the [visual previews](docs/development.md#visual-previews) for a first pass.

## Brand assets

The Flutter header uses the [book mark](assets/branding/histae-logo.svg) alongside the wordmark.
[AppOpening](lib/app/app_opening.dart) reveals the lettering and the book on startup. Reduced motion
skips the sequence. Android launcher assets include adaptive and monochrome layers. iOS has separate
[native launch images](ios/Runner/Assets.xcassets/LaunchImage.imageset/README.md).

Normal builds use the checked-in assets. To regenerate the logos and app icons, obtain the approved
`symbole.svg`, `logo-sombre.svg` and `logo-clair.svg` and place them under
`pictures/logos/nouvelle-da/02-les-pages/`. Run `node tool/generate_brand_assets.cjs` with Sharp on
Node's module path and review the app assets it produces. Update the iOS launch images in their own
asset catalog if the launch mark changed.
